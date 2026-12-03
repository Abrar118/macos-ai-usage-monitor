import Foundation

public enum ClaudeClientError: LocalizedError {
    case signedOut(String)
    case httpError(Int, String)
    case invalidResponse(String)
    case rateLimited(retryAt: Date)

    public var errorDescription: String? {
        switch self {
        case .signedOut(let msg): return msg
        case .httpError(let status, let msg):
            return msg.isEmpty ? "HTTP \(status)" : "HTTP \(status): \(msg)"
        case .invalidResponse(let msg): return msg
        case .rateLimited(let retryAt):
            let mins = max(1, Int((retryAt.timeIntervalSinceNow / 60).rounded(.up)))
            return "Rate limited by Claude; retrying in \(mins)m"
        }
    }
}

private enum CredentialSource {
    case keychain
    case file(URL)
}

public actor ClaudeClient {
    private static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private static let tokenURL = URL(string: "https://platform.claude.com/v1/oauth/token")!
    private static let clientId = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
    private static let betaHeader = "oauth-2025-04-20"
    private static let apiVersion = "2023-06-01"
    private static let refreshSkewSeconds: TimeInterval = 5 * 60
    private static let keychainService = "Claude Code-credentials"

    private let session: URLSession
    private var inFlightAuth: Task<(token: String, tierInfo: TierInfo), Error>?
    private var rateLimitedUntil: Date?

    public init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 15
        self.session = URLSession(configuration: cfg)
    }

    /// Seconds to back off after a 429: the `Retry-After` header, clamped to 1–30 min (default 5 min).
    public static func retryDelay(fromHeader value: String?) -> TimeInterval {
        let secs = value.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? 300
        return min(1800, max(60, secs))
    }

    /// Prefers the local `claude` CLI (free, no API call, no token handling); falls back to the OAuth API.
    public func fetchUsage() async throws -> ClaudeUsageData {
        if let viaCLI = await fetchUsageViaCLI() { return viaCLI }
        return try await fetchUsageViaAPI()
    }

    private func fetchUsageViaCLI() async -> ClaudeUsageData? {
        guard let bin = ProcessRunner.resolveExecutable(candidates: ["claude"]),
              let res = try? await ProcessRunner.run(
                executable: bin,
                // `-p` skips the folder-trust prompt, so never run it inside an arbitrary working directory
                // and ignore project-level settings/MCP: only the user's own config applies.
                arguments: ["-p", "/usage", "--output-format", "stream-json", "--verbose", "--no-session-persistence",
                            "--setting-sources", "user", "--strict-mcp-config"],
                currentDirectory: FileManager.default.homeDirectoryForCurrentUser.path,
                timeoutSeconds: 30
              ),
              let payload = claudeUsagePayload(fromUsageText: claudeAssistantText(fromStreamJSON: res.stdoutString))
        else { return nil }

        var tier = TierInfo()
        if let oauth = await loadCredentials()?.root["claudeAiOauth"] as? [String: Any] {
            tier = TierInfo(
                subscriptionType: oauth["subscriptionType"] as? String,
                rateLimitTier: oauth["rateLimitTier"] as? String
            )
        }
        return try? parseClaudeUsage(from: payload, tierInfo: tier)
    }

    private func fetchUsageViaAPI() async throws -> ClaudeUsageData {
        if let until = rateLimitedUntil {
            if until > Date() { throw ClaudeClientError.rateLimited(retryAt: until) }
            rateLimitedUntil = nil
        }
        let auth = try await resolveAuth()
        var req = URLRequest(url: Self.usageURL)
        req.httpMethod = "GET"
        req.setValue(Self.betaHeader, forHTTPHeaderField: "anthropic-beta")
        req.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")

        let data = try await send(req)
        return try parseClaudeUsage(from: data, tierInfo: auth.tierInfo)
    }

    private func resolveAuth() async throws -> (token: String, tierInfo: TierInfo) {
        if let existing = inFlightAuth {
            return try await existing.value
        }
        let task = Task { try await self.resolveAuthInternal() }
        inFlightAuth = task
        defer { inFlightAuth = nil }
        return try await task.value
    }

    private func resolveAuthInternal() async throws -> (token: String, tierInfo: TierInfo) {
        guard let loaded = await loadCredentials() else {
            throw ClaudeClientError.signedOut("No Claude Code login found in Keychain or ~/.claude/.credentials.json")
        }

        var root = loaded.root
        guard let oauth = root["claudeAiOauth"] as? [String: Any],
              let accessToken = oauth["accessToken"] as? String,
              !accessToken.isEmpty else {
            throw ClaudeClientError.signedOut("Not signed in to Claude Code")
        }

        let tierInfo = TierInfo(
            subscriptionType: oauth["subscriptionType"] as? String,
            rateLimitTier: oauth["rateLimitTier"] as? String
        )

        let expiresAtMs = (oauth["expiresAt"] as? NSNumber)?.doubleValue ?? 0
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        if expiresAtMs == 0 || (expiresAtMs - nowMs) > Self.refreshSkewSeconds * 1000.0 {
            return (accessToken, tierInfo)
        }

        guard let refreshToken = oauth["refreshToken"] as? String, !refreshToken.isEmpty else {
            throw ClaudeClientError.signedOut("Claude session expired; run `claude` to sign in")
        }

        let refreshed = try await exchangeRefreshToken(refreshToken)
        var updatedOauth = oauth
        updatedOauth["accessToken"] = refreshed.accessToken
        if let newRefresh = refreshed.refreshToken {
            updatedOauth["refreshToken"] = newRefresh
        }
        if let expiresIn = refreshed.expiresIn {
            updatedOauth["expiresAt"] = nowMs + expiresIn * 1000.0
        }
        root["claudeAiOauth"] = updatedOauth

        if case .file(let url) = loaded.source {
            try? writeCredentialsFile(root, to: url)
        }
        return (refreshed.accessToken, tierInfo)
    }

    private func loadCredentials() async -> (root: [String: Any], source: CredentialSource)? {
        if let kcData = await readKeychainCredentials(),
           let root = try? JSONSerialization.jsonObject(with: kcData) as? [String: Any],
           let oauth = root["claudeAiOauth"] as? [String: Any],
           let tok = oauth["accessToken"] as? String, !tok.isEmpty {
            return (root, .keychain)
        }

        let fileURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/.credentials.json")
        if let data = try? Data(contentsOf: fileURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let oauth = root["claudeAiOauth"] as? [String: Any],
           let tok = oauth["accessToken"] as? String, !tok.isEmpty {
            return (root, .file(fileURL))
        }
        return nil
    }

    private func readKeychainCredentials() async -> Data? {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/security") else { return nil }
        guard let res = try? await ProcessRunner.run(
            executable: "/usr/bin/security",
            arguments: ["find-generic-password", "-s", Self.keychainService, "-w"],
            timeoutSeconds: 5
        ) else {
            return nil
        }
        let raw = res.stdoutString.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.data(using: .utf8)
    }

    private func writeCredentialsFile(_ root: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted])
        try data.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func exchangeRefreshToken(_ refreshToken: String) async throws -> (accessToken: String, refreshToken: String?, expiresIn: Double?) {
        var req = URLRequest(url: Self.tokenURL)
        req.httpMethod = "POST"
        req.setValue(Self.betaHeader, forHTTPHeaderField: "anthropic-beta")
        req.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": Self.clientId,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        do {
            data = try await send(req)
        } catch let ClaudeClientError.httpError(status, _) where status == 400 || status == 401 {
            throw ClaudeClientError.signedOut("Claude session expired; run `claude` to sign in")
        }

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = obj["access_token"] as? String, !token.isEmpty else {
            throw ClaudeClientError.invalidResponse("Claude token refresh returned no access token")
        }

        return (
            accessToken: token,
            refreshToken: obj["refresh_token"] as? String,
            expiresIn: (obj["expires_in"] as? NSNumber)?.doubleValue
        )
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ClaudeClientError.invalidResponse("Invalid HTTP response")
        }
        if http.statusCode == 429 {
            let until = Date().addingTimeInterval(Self.retryDelay(fromHeader: http.value(forHTTPHeaderField: "Retry-After")))
            rateLimitedUntil = until
            throw ClaudeClientError.rateLimited(retryAt: until)
        }
        guard (200..<300).contains(http.statusCode) else {
            var apiMsg = ""
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = obj["error"] as? [String: Any],
               let msg = err["message"] as? String {
                apiMsg = msg
            }
            throw ClaudeClientError.httpError(http.statusCode, apiMsg)
        }
        return data
    }
}
