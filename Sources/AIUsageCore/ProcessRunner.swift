import Foundation

public struct ProcessResult: Sendable {
    public let exitCode: Int32
    public let stdout: Data
    public let stderr: Data

    public var stdoutString: String {
        String(data: stdout, encoding: .utf8) ?? ""
    }

    public var stderrString: String {
        String(data: stderr, encoding: .utf8) ?? ""
    }
}

public enum ProcessRunnerError: LocalizedError {
    case binaryNotFound(String)
    case timedOut(String)
    case failed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound(let msg): return msg
        case .timedOut(let msg): return msg
        case .failed(let code, let msg):
            let clean = msg.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? "Process exited with status \(code)" : clean
        }
    }
}

public enum ProcessRunner {
    public static func enrichedEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.local/bin",
            "\(home)/.orbstack/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
        ]
        let existing = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        var merged: [String] = []
        for entry in extra + existing where !entry.isEmpty && !merged.contains(entry) {
            merged.append(entry)
        }
        env["PATH"] = merged.joined(separator: ":")
        return env
    }

    public static func resolveExecutable(customPath: String = "", candidates: [String]) -> String? {
        let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let fm = FileManager.default
        if !trimmed.isEmpty {
            return fm.isExecutableFile(atPath: trimmed) ? trimmed : nil
        }

        let home = fm.homeDirectoryForCurrentUser.path
        let searchDirs = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.orbstack/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin", // lsof
            "/sbin",
        ]

        for name in candidates {
            if name.hasPrefix("/") && fm.isExecutableFile(atPath: name) {
                return name
            }
            for dir in searchDirs {
                let full = "\(dir)/\(name)"
                if fm.isExecutableFile(atPath: full) {
                    return full
                }
            }
        }
        return nil
    }

    public static func run(
        executable: String,
        arguments: [String] = [],
        currentDirectory: String? = nil,
        timeoutSeconds: TimeInterval = 15
    ) async throws -> ProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = enrichedEnvironment()
                if let currentDirectory {
                    process.currentDirectoryURL = URL(fileURLWithPath: currentDirectory)
                }

                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let lock = NSLock()
                var timedOut = false

                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
                timer.schedule(deadline: .now() + timeoutSeconds)
                timer.setEventHandler {
                    lock.lock()
                    timedOut = true
                    lock.unlock()
                    if process.isRunning {
                        process.terminate()
                    }
                }
                timer.resume()

                var stdoutData = Data()
                var stderrData = Data()
                let ioGroup = DispatchGroup()

                ioGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stdoutData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    ioGroup.leave()
                }

                ioGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stderrData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    ioGroup.leave()
                }

                process.waitUntilExit()
                timer.cancel()
                ioGroup.wait()

                lock.lock()
                let didTimeout = timedOut
                lock.unlock()

                if didTimeout {
                    let cmdName = URL(fileURLWithPath: executable).lastPathComponent
                    continuation.resume(throwing: ProcessRunnerError.timedOut("\(cmdName) timed out"))
                    return
                }

                let result = ProcessResult(
                    exitCode: process.terminationStatus,
                    stdout: stdoutData,
                    stderr: stderrData
                )
                if process.terminationStatus != 0 {
                    let msg = result.stderrString.isEmpty ? result.stdoutString : result.stderrString
                    continuation.resume(throwing: ProcessRunnerError.failed(process.terminationStatus, msg))
                    return
                }
                continuation.resume(returning: result)
            }
        }
    }
}
