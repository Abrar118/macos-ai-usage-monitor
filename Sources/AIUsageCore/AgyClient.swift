import Foundation

public actor AgyClient {
    private var customBinaryPath: String

    public init(customBinaryPath: String = "") {
        self.customBinaryPath = customBinaryPath
    }

    public func setCustomBinaryPath(_ path: String) {
        self.customBinaryPath = path
    }

    public func fetchUsage() async throws -> AgyUsageData {
        guard let bin = ProcessRunner.resolveExecutable(customPath: customBinaryPath, candidates: ["agy"]) else {
            if !customBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw ProcessRunnerError.binaryNotFound("Configured agy binary not executable: \(customBinaryPath)")
            }
            throw ProcessRunnerError.binaryNotFound("agy CLI not found in ~/.local/bin, /opt/homebrew/bin, or /usr/local/bin")
        }

        do {
            let result = try await ProcessRunner.run(
                executable: bin,
                arguments: ["-p", "/usage", "--output-format", "json"],
                timeoutSeconds: 20
            )
            return try parseAgyUsage(from: result.stdout)
        } catch let ProcessRunnerError.failed(_, message) where Self.isArgumentMismatch(message) {
            let fallback = try await ProcessRunner.run(
                executable: bin,
                arguments: ["usage", "--json"],
                timeoutSeconds: 20
            )
            return try parseAgyUsage(from: fallback.stdout)
        }
    }

    private static func isArgumentMismatch(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("unknown flag")
            || lower.contains("unexpected argument")
            || lower.contains("flag provided but not defined")
            || lower.contains("unknown shorthand flag")
    }
}
