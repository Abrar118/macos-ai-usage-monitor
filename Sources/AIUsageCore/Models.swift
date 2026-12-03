import Foundation

public enum DisplayMode: String, CaseIterable, Sendable {
    case remaining
    case used
}

public enum BarStyle: String, CaseIterable, Sendable {
    case compact
    case detailed
}

public enum PanelWindowMode: String, CaseIterable, Sendable {
    case fiveHour = "5h"
    case weekly
    case both
    case lowest

    public var agyChipLabel: String {
        switch self {
        case .fiveHour: return "Bar: 5h"
        case .weekly: return "Bar: 7d"
        case .both: return "Bar: Both"
        case .lowest: return "Bar: Min"
        }
    }

    public func next() -> PanelWindowMode {
        let all = PanelWindowMode.allCases
        guard let idx = all.firstIndex(of: self) else { return .fiveHour }
        return all[(idx + 1) % all.count]
    }
}

public enum Severity: String, Sendable {
    case ok
    case warn
    case crit
    case muted

    public static func from(remainingPct: Int) -> Severity {
        if remainingPct <= 15 { return .crit }
        if remainingPct <= 35 { return .warn }
        return .ok
    }
}

public struct AgyBucket: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let tag: String
    public let window: String
    public let remainingPct: Int
    public let usedPct: Int
    public let resetsAt: Date?
    public let totalSeconds: TimeInterval?
    public let isIdle: Bool
    public let severity: Severity
}

public struct AgyGroup: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let shortName: String
    public let modelsSubtitle: String?
    public let buckets: [AgyBucket]
}

public struct AgyPanelItem: Identifiable, Equatable, Sendable {
    public var id: String { "\(shortName):\(bucket.id)" }
    public let groupName: String
    public let shortName: String
    public let isFirstInGroup: Bool
    public let bucket: AgyBucket
}

public struct AgyUsageData: Equatable, Sendable {
    public let description: String?
    public let groups: [AgyGroup]
}

public struct ClaudeWindow: Identifiable, Equatable, Sendable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let tag: String
    public let role: String
    public let remainingPct: Int
    public let usedPct: Int
    public let resetsAt: Date?
    public let totalSeconds: TimeInterval?
    public let severity: Severity
}

public struct ClaudeExtraUsage: Equatable, Sendable {
    public let used: String?
    public let limit: String?
    public let percent: Int?
}

public struct ClaudeUsageData: Equatable, Sendable {
    public let tierLabel: String?
    public let windows: [ClaudeWindow]
    public let extraUsage: ClaudeExtraUsage?
}

public enum AgentProvider: String, Sendable {
    case claude
    case agy

    public var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .agy: return "AGY"
        }
    }
}

public struct RunningAgent: Identifiable, Equatable, Sendable {
    public var id: Int { pid }
    public let pid: Int
    public let provider: AgentProvider
    public let source: String
    public let project: String
    public let cwd: String?
    public let cpuPct: Double
    public let rssKb: Int
    public let memLabel: String
    public let uptimeSec: Int
    public let uptimeLabel: String
    public let isBusy: Bool
}

public struct TierInfo: Sendable {
    public let subscriptionType: String?
    public let rateLimitTier: String?

    public init(subscriptionType: String? = nil, rateLimitTier: String? = nil) {
        self.subscriptionType = subscriptionType
        self.rateLimitTier = rateLimitTier
    }
}

public enum ModelParserError: LocalizedError {
    case invalidJSON(String)
    case missingField(String)
    case remoteError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let msg): return "Invalid JSON: \(msg)"
        case .missingField(let msg): return msg
        case .remoteError(let msg): return msg
        }
    }
}

private let fiveHourSeconds: TimeInterval = 5 * 3600
private let sevenDaySeconds: TimeInterval = 7 * 24 * 3600

private func clampInt(_ value: Double, min minVal: Int = 0, max maxVal: Int = 100) -> Int {
    guard value.isFinite else { return minVal }
    return Swift.min(maxVal, Swift.max(minVal, Int(value.rounded())))
}

public func parseISODate(_ str: String?) -> Date? {
    guard let str, !str.isEmpty else { return nil }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = fractional.date(from: str) {
        return isPost2000(d) ? d : nil
    }
    let standard = ISO8601DateFormatter()
    standard.formatOptions = [.withInternetDateTime]
    if let d = standard.date(from: str) {
        return isPost2000(d) ? d : nil
    }
    return nil
}

private func isPost2000(_ date: Date) -> Bool {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    return cal.component(.year, from: date) >= 2000
}

private func inferWindowSeconds(_ window: String) -> TimeInterval? {
    switch window {
    case "5h", "session": return fiveHourSeconds
    case "weekly", "7d": return sevenDaySeconds
    default: return nil
    }
}

private func extractModelsSubtitle(_ description: String?) -> String? {
    guard let description else { return nil }
    let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let range = trimmed.range(of: "Models within this group:", options: .caseInsensitive) else {
        return nil
    }
    let tail = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
    return tail.isEmpty ? nil : tail
}

private func shortAgyGroupName(_ name: String) -> String {
    let lower = name.lowercased()
    if lower.contains("gemini") { return "Gemini" }
    if lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") { return "3P" }
    return name.split(separator: " ").first.map(String.init) ?? "AGY"
}

private func agyWindowTag(_ window: String, fallbackId: String) -> String {
    switch window {
    case "5h": return "5h"
    case "weekly": return "7d"
    default: return window.isEmpty ? fallbackId : window
    }
}

private func agyWindowLabel(_ window: String, fallbackName: String?) -> String {
    switch window {
    case "5h": return "5-Hour Limit"
    case "weekly": return "Weekly Limit"
    default: return fallbackName ?? "Limit"
    }
}

public func parseAgyUsage(from data: Data) throws -> AgyUsageData {
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw ModelParserError.invalidJSON("Expected JSON object")
    }
    if let status = root["status"] as? String, status != "SUCCESS" {
        let msg = (root["error"] as? String) ?? "AGY usage returned status \(status)"
        throw ModelParserError.remoteError(msg)
    }

    let command = root["command"] as? [String: Any]
    let innerData = (command?["data"] as? [String: Any]) ?? (root["data"] as? [String: Any]) ?? root
    guard let rawGroups = innerData["groups"] as? [[String: Any]] else {
        throw ModelParserError.missingField("AGY usage payload missing command.data.groups")
    }

    let groups: [AgyGroup] = rawGroups.map { group in
        let name = (group["name"] as? String) ?? "Models"
        let shortName = shortAgyGroupName(name)
        let subtitle = extractModelsSubtitle(group["description"] as? String)
        let rawBuckets = (group["buckets"] as? [[String: Any]]) ?? []

        var buckets: [AgyBucket] = rawBuckets.map { b in
            let rawFrac = (b["remaining_fraction"] as? NSNumber)?.doubleValue ?? 0
            let clampedFrac = Swift.min(1.0, Swift.max(0.0, rawFrac))
            let remainingPct = clampInt(clampedFrac * 100.0)
            let usedPct = 100 - remainingPct
            let resetsAt = parseISODate(b["reset_time"] as? String)
            let win = (b["window"] as? String) ?? ""
            let id = (b["id"] as? String) ?? "\(shortName.lowercased())-\(win.isEmpty ? "limit" : win)"

            return AgyBucket(
                id: id,
                label: agyWindowLabel(win, fallbackName: b["name"] as? String),
                tag: agyWindowTag(win, fallbackId: id),
                window: win,
                remainingPct: remainingPct,
                usedPct: usedPct,
                resetsAt: resetsAt,
                totalSeconds: inferWindowSeconds(win),
                isIdle: resetsAt == nil && remainingPct == 100,
                severity: Severity.from(remainingPct: remainingPct)
            )
        }

        buckets.sort { a, b in
            let rank: (AgyBucket) -> Int = { $0.window == "5h" ? 0 : ($0.window == "weekly" ? 1 : 2) }
            return rank(a) < rank(b)
        }

        return AgyGroup(name: name, shortName: shortName, modelsSubtitle: subtitle, buckets: buckets)
    }

    return AgyUsageData(description: innerData["description"] as? String, groups: groups)
}

public func selectAgyPanelBuckets(_ data: AgyUsageData?, mode: PanelWindowMode) -> [AgyPanelItem] {
    guard let groups = data?.groups else { return [] }
    var out: [AgyPanelItem] = []

    for group in groups {
        guard !group.buckets.isEmpty else { continue }
        let chosen: [AgyBucket]
        switch mode {
        case .fiveHour:
            chosen = [group.buckets.first(where: { $0.window == "5h" }) ?? group.buckets[0]]
        case .weekly:
            chosen = [group.buckets.first(where: { $0.window == "weekly" }) ?? group.buckets[0]]
        case .both:
            chosen = group.buckets
        case .lowest:
            let best = group.buckets.reduce(group.buckets[0]) { curBest, cur in
                if cur.remainingPct < curBest.remainingPct { return cur }
                if cur.remainingPct == curBest.remainingPct && cur.window == "5h" && curBest.window != "5h" {
                    return cur
                }
                return curBest
            }
            chosen = [best]
        }

        for (idx, bucket) in chosen.enumerated() {
            out.append(AgyPanelItem(
                groupName: group.name,
                shortName: group.shortName,
                isFirstInGroup: idx == 0,
                bucket: bucket
            ))
        }
    }

    return out
}

public func formatTierLabel(_ tierInfo: TierInfo?) -> String? {
    let sub = (tierInfo?.subscriptionType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let rate = (tierInfo?.rateLimitTier ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

    var multiplier = ""
    if let regex = try? NSRegularExpression(pattern: "(\\d+x)"),
       let match = regex.firstMatch(in: rate, range: NSRange(rate.startIndex..., in: rate)),
       let range = Range(match.range(at: 1), in: rate) {
        multiplier = " \(rate[range])"
    }

    if sub == "max" || rate.contains("max") { return "MAX\(multiplier)" }
    if sub == "pro" || rate.contains("pro") { return "PRO" }
    if sub == "team" || rate.contains("team") { return "TEAM" }
    if sub == "enterprise" || rate.contains("enterprise") { return "ENT" }
    if sub == "free" { return "FREE" }
    return sub.isEmpty ? nil : sub.uppercased()
}

private func humanizeToken(_ s: String) -> String {
    s.split(whereSeparator: { $0 == "_" || $0.isWhitespace })
        .map { word in
            let w = String(word)
            return w.prefix(1).uppercased() + w.dropFirst()
        }
        .joined(separator: " ")
}

private func buildClaudeWindow(
    key: String,
    label: String,
    tag: String,
    role: String,
    usedRaw: Double,
    resetsAt: String?,
    totalSeconds: TimeInterval?
) -> ClaudeWindow {
    let usedPct = clampInt(usedRaw)
    let remainingPct = Swift.max(0, 100 - usedPct)
    return ClaudeWindow(
        key: key,
        label: label,
        tag: tag,
        role: role,
        remainingPct: remainingPct,
        usedPct: usedPct,
        resetsAt: parseISODate(resetsAt),
        totalSeconds: totalSeconds,
        severity: Severity.from(remainingPct: remainingPct)
    )
}

private func formatMinor(_ obj: [String: Any]?) -> String? {
    guard let obj, let minor = (obj["amount_minor"] as? NSNumber)?.doubleValue else { return nil }
    let exp = (obj["exponent"] as? NSNumber)?.intValue ?? 2
    let value = minor / pow(10.0, Double(exp))
    let cur = (obj["currency"] as? String).map { "\($0) " } ?? "$"
    return String(format: "%@%.\(exp)f", cur, value)
}

private func parseClaudeSpend(_ usage: [String: Any]) -> ClaudeExtraUsage? {
    if let spend = usage["spend"] as? [String: Any], (spend["enabled"] as? Bool) == true {
        let used = formatMinor(spend["used"] as? [String: Any])
        let cap = spend["cap"] as? [String: Any]
        let limit = formatMinor(spend["limit"] as? [String: Any])
            ?? formatMinor(cap?["money"] as? [String: Any])
            ?? formatMinor(cap?["credits"] as? [String: Any])
        if used != nil || limit != nil {
            let pct = (spend["percent"] as? NSNumber).map { Int($0.doubleValue.rounded()) }
            return ClaudeExtraUsage(used: used, limit: limit, percent: pct)
        }
    }

    if let xu = usage["extra_usage"] as? [String: Any], (xu["is_enabled"] as? Bool) == true {
        let places = (xu["decimal_places"] as? NSNumber)?.intValue ?? 2
        let div = pow(10.0, Double(places))
        let cur = (xu["currency"] as? String).map { "\($0) " } ?? "$"
        let fmt: (Double?) -> String? = { val in
            guard let val, val.isFinite else { return nil }
            return String(format: "%@%.\(places)f", cur, val / div)
        }
        let used = fmt((xu["used_credits"] as? NSNumber)?.doubleValue)
        let rawLimit = (xu["monthly_limit"] as? NSNumber)?.doubleValue
        let limit = (rawLimit ?? 0) > 0 ? fmt(rawLimit) : nil
        if used != nil || limit != nil {
            let pct = (xu["utilization"] as? NSNumber).map { Int($0.doubleValue.rounded()) }
            return ClaudeExtraUsage(
                used: used ?? String(format: "%@%.\(places)f", cur, 0.0),
                limit: limit,
                percent: pct
            )
        }
    }

    return nil
}

/// Joins the text blocks of assistant messages in `claude -p ... --output-format stream-json` output.
public func claudeAssistantText(fromStreamJSON stdout: String) -> String {
    var chunks: [String] = []
    for line in stdout.components(separatedBy: .newlines) {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              obj["type"] as? String == "assistant",
              let message = obj["message"] as? [String: Any],
              let content = message["content"] as? [[String: Any]] else { continue }
        chunks.append(contentsOf: content.compactMap { $0["text"] as? String })
    }
    return chunks.joined(separator: "\n")
}

/// Parses a reset time as printed by `claude /usage`, e.g. "Dec 4 at 5:29am (Asia/Dhaka)" or "7pm (Asia/Dhaka)".
public func parseUsageResetText(_ text: String, now: Date = Date()) -> Date? {
    let pattern = "^(?:([A-Za-z]{3})[a-z]* (\\d{1,2}) at )?(\\d{1,2})(?::(\\d{2}))?\\s*([ap]m)(?:\\s*\\(([^)]+)\\))?$"
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
          let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    func group(_ i: Int) -> String? {
        Range(m.range(at: i), in: text).map { String(text[$0]) }
    }
    guard var hour = group(3).flatMap({ Int($0) }), let meridiem = group(5)?.lowercased() else { return nil }
    hour = hour % 12 + (meridiem == "pm" ? 12 : 0)
    let minute = group(4).flatMap { Int($0) } ?? 0
    let tz = group(6).flatMap { TimeZone(identifier: $0) } ?? .current
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz

    var comps = cal.dateComponents([.year, .month, .day], from: now)
    comps.hour = hour
    comps.minute = minute
    comps.second = 0
    if let monthName = group(1), let day = group(2).flatMap({ Int($0) }) {
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let idx = months.firstIndex(of: monthName.lowercased()) else { return nil }
        comps.month = idx + 1
        comps.day = day
        // A date that already passed by more than a week means next year (e.g. printed in late December).
        if let d = cal.date(from: comps), d < now.addingTimeInterval(-7 * 86_400) {
            comps.year = (comps.year ?? 0) + 1
        }
        return cal.date(from: comps)
    }
    // Time only: the next occurrence.
    guard let d = cal.date(from: comps) else { return nil }
    return d > now ? d : cal.date(byAdding: .day, value: 1, to: d)
}

/// Converts `claude -p /usage` text ("Current session: 8% used · resets ...") into the usage JSON shape
/// that `parseClaudeUsage` already understands. Returns nil when no limit line is present.
public func claudeUsagePayload(fromUsageText text: String, now: Date = Date()) -> Data? {
    let pattern = "^Current (session|week)(?: \\(([^)]*)\\))?: (\\d+(?:\\.\\d+)?)% used(?: · resets (.+?))?\\s*$"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let iso = ISO8601DateFormatter()
    var payload: [String: Any] = [:]

    for rawLine in text.components(separatedBy: .newlines) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        guard let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { continue }
        func group(_ i: Int) -> String? {
            Range(m.range(at: i), in: line).map { String(line[$0]) }
        }
        guard let kind = group(1), let pct = group(3).flatMap({ Double($0) }) else { continue }

        let key: String
        if kind == "session" {
            key = "five_hour"
        } else {
            let scope = (group(2) ?? "all models").lowercased().replacingOccurrences(of: " only", with: "")
            let slug = scope.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "_")
            key = slug == "all_models" ? "seven_day" : "seven_day_\(slug)"
        }
        var entry: [String: Any] = ["utilization": pct]
        if let reset = group(4).flatMap({ parseUsageResetText($0, now: now) }) {
            entry["resets_at"] = iso.string(from: reset)
        }
        payload[key] = entry
    }
    guard !payload.isEmpty else { return nil }
    return try? JSONSerialization.data(withJSONObject: payload)
}

public func parseClaudeUsage(from data: Data, tierInfo: TierInfo? = nil) throws -> ClaudeUsageData {
    guard let usage = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw ModelParserError.invalidJSON("Empty Claude usage response")
    }

    var windows: [ClaudeWindow] = []

    if let limits = usage["limits"] as? [[String: Any]], !limits.isEmpty {
        for entry in limits {
            guard let rawPct = (entry["percent"] as? NSNumber)?.doubleValue else { continue }
            let kind = (entry["kind"] as? String) ?? ""
            let group = (entry["group"] as? String) ?? ""
            let scope = entry["scope"] as? [String: Any]
            let modelObj = scope?["model"] as? [String: Any]
            let modelName = modelObj?["display_name"] as? String
            let surface = scope?["surface"] as? String
            let suffix = surface.map { " · \(humanizeToken($0))" } ?? ""

            let role: String
            let tag: String
            let label: String
            let totalSec: TimeInterval?

            switch kind {
            case "session":
                role = "session"
                tag = "5h"
                label = "5-Hour Limit\(suffix)"
                totalSec = fiveHourSeconds
            case "weekly_all":
                role = "weekly"
                tag = "7d"
                label = "7-Day (All Models)\(suffix)"
                totalSec = sevenDaySeconds
            case "weekly_scoped":
                role = "scoped"
                tag = modelName ?? "7d"
                label = "\(modelName.map { "7-Day \($0)" } ?? "7-Day Scoped")\(suffix)"
                totalSec = sevenDaySeconds
            default:
                let base = humanizeToken(kind.isEmpty ? (group.isEmpty ? "Usage" : group) : kind)
                role = group == "session" ? "session" : (group == "weekly" ? "weekly" : "other")
                tag = modelName ?? (group == "session" ? "5h" : (group == "weekly" ? "7d" : base))
                label = "\(base)\(modelName.map { " \($0)" } ?? "")\(suffix)"
                totalSec = group == "session" ? fiveHourSeconds : (group == "weekly" ? sevenDaySeconds : nil)
            }

            windows.append(buildClaudeWindow(
                key: "limit:\(kind):\(group):\(tag)",
                label: label,
                tag: tag,
                role: role,
                usedRaw: rawPct,
                resetsAt: entry["resets_at"] as? String,
                totalSeconds: totalSec
            ))
        }
    }

    if windows.isEmpty {
        if let fh = usage["five_hour"] as? [String: Any],
           let util = (fh["utilization"] as? NSNumber)?.doubleValue {
            windows.append(buildClaudeWindow(
                key: "legacy:five_hour",
                label: "5-Hour Limit",
                tag: "5h",
                role: "session",
                usedRaw: util,
                resetsAt: fh["resets_at"] as? String,
                totalSeconds: fiveHourSeconds
            ))
        }
        if let sd = usage["seven_day"] as? [String: Any],
           let util = (sd["utilization"] as? NSNumber)?.doubleValue {
            windows.append(buildClaudeWindow(
                key: "legacy:seven_day",
                label: "7-Day Limit",
                tag: "7d",
                role: "weekly",
                usedRaw: util,
                resetsAt: sd["resets_at"] as? String,
                totalSeconds: sevenDaySeconds
            ))
        }
        for key in usage.keys.sorted() where key.hasPrefix("seven_day_") {
            guard let win = usage[key] as? [String: Any],
                  let util = (win["utilization"] as? NSNumber)?.doubleValue else { continue }
            let rawModel = String(key.dropFirst("seven_day_".count))
            let model = humanizeToken(rawModel)
            windows.append(buildClaudeWindow(
                key: "legacy:\(key)",
                label: "7-Day \(model)",
                tag: model,
                role: "scoped",
                usedRaw: util,
                resetsAt: win["resets_at"] as? String,
                totalSeconds: sevenDaySeconds
            ))
        }
    }

    let roleRank: (String) -> Int = {
        switch $0 {
        case "session": return 0
        case "weekly": return 1
        case "scoped": return 2
        default: return 3
        }
    }
    windows.sort { roleRank($0.role) < roleRank($1.role) }

    return ClaudeUsageData(
        tierLabel: formatTierLabel(tierInfo),
        windows: windows,
        extraUsage: parseClaudeSpend(usage)
    )
}

public func selectClaudePanelWindows(_ data: ClaudeUsageData?, mode: PanelWindowMode) -> [ClaudeWindow] {
    guard let windows = data?.windows, !windows.isEmpty else { return [] }
    let sessionWin = windows.first(where: { $0.role == "session" })
    let weeklyWin = windows.first(where: { $0.role == "weekly" })

    switch mode {
    case .fiveHour:
        return [sessionWin ?? windows[0]]
    case .weekly:
        return [weeklyWin ?? windows[0]]
    case .lowest:
        let pool = [sessionWin, weeklyWin].compactMap { $0 }
        let candidates = pool.isEmpty ? windows : pool
        let picked = candidates.min { $0.remainingPct < $1.remainingPct } ?? windows[0]
        return [picked]
    case .both:
        let pair = [sessionWin, weeklyWin].compactMap { $0 }
        return pair.isEmpty ? [windows[0]] : pair
    }
}

public func shownPercent(remainingPct: Int, usedPct: Int, mode: DisplayMode) -> Int {
    mode == .used ? usedPct : remainingPct
}

public func pacePercent(resetsAt: Date?, totalSeconds: TimeInterval?, mode: DisplayMode, now: Date = Date()) -> Double? {
    guard let resetsAt, let totalSeconds, totalSeconds > 0 else { return nil }
    let remainingSec = resetsAt.timeIntervalSince(now)
    guard remainingSec > 0 else { return nil }
    let rawElapsed = (1.0 - remainingSec / totalSeconds) * 100.0
    let usedPace = Swift.min(100.0, Swift.max(0.0, rawElapsed))
    return mode == .used ? usedPace : (100.0 - usedPace)
}

public func formatCountdown(_ resetsAt: Date?, now: Date = Date()) -> String? {
    guard let resetsAt else { return nil }
    let diffSec = Int(resetsAt.timeIntervalSince(now))
    guard diffSec > 0 else { return nil }
    if diffSec < 60 { return "<1m" }

    let totalMinutes = diffSec / 60
    let days = totalMinutes / (24 * 60)
    let hours = (totalMinutes % (24 * 60)) / 60
    let minutes = totalMinutes % 60

    if days > 0 { return "\(days)d \(hours)h" }
    if hours > 0 { return String(format: "%dh %02dm", hours, minutes) }
    return "\(minutes)m"
}

public func formatRelativeTime(_ timestamp: Date?, now: Date = Date()) -> String {
    guard let timestamp else { return "never" }
    let diffSec = Swift.max(0, Int(now.timeIntervalSince(timestamp)))
    if diffSec < 15 { return "just now" }
    if diffSec < 60 { return "\(diffSec)s ago" }
    let mins = diffSec / 60
    if mins < 60 { return "\(mins)m ago" }
    let hrs = mins / 60
    return "\(hrs)h ago"
}

public func formatDurationSeconds(_ seconds: Int) -> String {
    let s = Swift.max(0, seconds)
    if s < 60 { return "<1m" }
    let totalMins = s / 60
    let days = totalMins / (24 * 60)
    let hours = (totalMins % (24 * 60)) / 60
    let mins = totalMins % 60
    if days > 0 { return "\(days)d \(hours)h" }
    if hours > 0 { return "\(hours)h \(mins)m" }
    return "\(mins)m"
}

public func formatMemoryKb(_ rssKb: Int) -> String {
    let kb = Swift.max(0, rssKb)
    let mb = Double(kb) / 1024.0
    if mb >= 1024.0 {
        return String(format: "%.1f GB", mb / 1024.0)
    }
    return "\(Int(mb.rounded())) MB"
}

private func pathBasename(_ path: String) -> String {
    let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !trimmed.isEmpty else { return "" }
    return (trimmed as NSString).lastPathComponent
}

private func detectAgentProvider(comm: String, args: String) -> AgentProvider? {
    let argv0 = args.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
    let bin = pathBasename(argv0).lowercased()
    let c = pathBasename(comm).lowercased()

    if c == "claude" || bin == "claude" {
        // Background helper for Claude-in-Chrome, not an agent session.
        if args.contains("--chrome-native-host") { return nil }
        return .claude
    }
    if c == "agy" || bin == "agy" {
        if args.range(of: "\\bagy\\s+usage\\b", options: .regularExpression) != nil
            || args.range(of: "\\bagy\\b.*(?:-p|--print|--prompt)\\s+/usage\\b", options: .regularExpression) != nil {
            return nil
        }
        return .agy
    }
    return nil
}

private func detectAgentSource(args: String) -> String {
    let lower = args.lowercased()
    if lower.contains("zed/external_agents") || lower.contains("claude-acp") {
        return "Zed"
    }
    if lower.contains("vscode") || lower.contains(".vscode") {
        return "VS Code"
    }
    return "CLI"
}

/// Accepts plain seconds (Linux `etimes`) or BSD `etime` format `[[dd-]hh:]mm:ss` (macOS has no `etimes`).
public func parseElapsedSeconds(_ raw: String) -> Int {
    if let secs = Int(raw) { return secs }
    var rest = Substring(raw)
    var days = 0
    if let dash = rest.firstIndex(of: "-") {
        days = Int(rest[..<dash]) ?? 0
        rest = rest[rest.index(after: dash)...]
    }
    let parts = rest.split(separator: ":").map { Int($0) ?? 0 }
    return parts.reduce(0) { $0 * 60 + $1 } + days * 86_400
}

public func parseAgentProcesses(_ psStdout: String, resolveCwd: (Int) -> String? = { _ in nil }) -> [RunningAgent] {
    var agents: [RunningAgent] = []
    let pattern = "^(\\d+)\\s+([\\d.]+)\\s+(\\d+)\\s+([\\d:-]+)\\s+(\\S+)\\s+(\\S+)\\s+(.+)$"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

    for rawLine in psStdout.components(separatedBy: .newlines) {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty { continue }
        let nsRange = NSRange(line.startIndex..., in: line)
        guard let m = regex.firstMatch(in: line, range: nsRange) else { continue }

        func field(_ idx: Int) -> String {
            guard let r = Range(m.range(at: idx), in: line) else { return "" }
            return String(line[r])
        }

        guard let pid = Int(field(1)) else { continue }
        let cpuPct = Double(field(2)) ?? 0.0
        let rssKb = Int(field(3)) ?? 0
        let uptimeSec = parseElapsedSeconds(field(4))
        let stat = field(5)
        let comm = field(6)
        let args = field(7)

        guard let provider = detectAgentProvider(comm: comm, args: args) else { continue }
        let cwd = resolveCwd(pid)
        let project = cwd.flatMap { let b = pathBasename($0); return b.isEmpty ? nil : b } ?? "PID \(pid)"
        let isBusy = cpuPct >= 2.5 || stat.hasPrefix("R")

        agents.append(RunningAgent(
            pid: pid,
            provider: provider,
            source: detectAgentSource(args: args),
            project: project,
            cwd: cwd,
            cpuPct: cpuPct,
            rssKb: rssKb,
            memLabel: formatMemoryKb(rssKb),
            uptimeSec: uptimeSec,
            uptimeLabel: formatDurationSeconds(uptimeSec),
            isBusy: isBusy
        ))
    }

    agents.sort { a, b in
        if a.isBusy != b.isBusy { return a.isBusy && !b.isBusy }
        if a.provider != b.provider { return a.provider.rawValue < b.provider.rawValue }
        return a.pid < b.pid
    }

    return agents
}
