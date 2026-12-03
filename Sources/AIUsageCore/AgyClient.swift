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

        let result = try await ProcessRunner.run(executable: bin, arguments: ["usage", "--json"], timeoutSeconds: 20)
        return try parseAgyUsage(from: result.stdout)
    }
}
