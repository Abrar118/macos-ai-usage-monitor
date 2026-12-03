import Foundation

public actor AgentsClient {
    public init() {}

    public func fetchAgents() async throws -> [RunningAgent] {
        let psBin = ProcessRunner.resolveExecutable(candidates: ["ps"]) ?? "/bin/ps"
        let res = try await ProcessRunner.run(
            executable: psBin,
            arguments: ["-eo", "pid=,pcpu=,rss=,etimes=,stat=,comm=,args="],
            timeoutSeconds: 5
        )

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let initial = parseAgentProcesses(res.stdoutString)
        if initial.isEmpty {
            return []
        }

        var cwdMap: [Int: String] = [:]
        if let lsofBin = ProcessRunner.resolveExecutable(candidates: ["lsof"]) {
            let pids = initial.map { String($0.pid) }.joined(separator: ",")
            if let lsofRes = try? await ProcessRunner.run(
                executable: lsofBin,
                arguments: ["-a", "-p", pids, "-d", "cwd", "-Fn"],
                timeoutSeconds: 4
            ) {
                cwdMap = Self.parseLsofCwdOutput(lsofRes.stdoutString, homeDir: home)
            }
        }

        return parseAgentProcesses(res.stdoutString) { pid in
            cwdMap[pid]
        }
    }

    private static func parseLsofCwdOutput(_ stdout: String, homeDir: String) -> [Int: String] {
        var result: [Int: String] = [:]
        var currentPid: Int?

        for line in stdout.components(separatedBy: .newlines) {
            if line.hasPrefix("p"), let pid = Int(line.dropFirst()) {
                currentPid = pid
            } else if line.hasPrefix("n"), let pid = currentPid {
                let rawPath = String(line.dropFirst())
                if rawPath == homeDir {
                    result[pid] = "~"
                } else if rawPath.hasPrefix("\(homeDir)/") {
                    result[pid] = "~\(rawPath.dropFirst(homeDir.count))"
                } else if !rawPath.isEmpty {
                    result[pid] = rawPath
                }
            }
        }
        return result
    }
}
