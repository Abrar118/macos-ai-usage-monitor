import XCTest
@testable import AIUsageCore

final class ModelTests: XCTestCase {
    private let sampleAgyJSON = """
    {
      "status": "SUCCESS",
      "command": {
        "name": "usage",
        "data": {
          "description": "Within each group, models share a weekly limit and a 5-hour limit.",
          "groups": [
            {
              "name": "Gemini Models",
              "description": "Models within this group: Gemini 4 Neon, Gemini 4 Carbon",
              "buckets": [
                {
                  "id": "gemini-weekly",
                  "name": "Weekly Limit Remaining",
                  "window": "weekly",
                  "remaining_fraction": 0.6246,
                  "reset_time": "2026-12-08T06:16:42Z"
                },
                {
                  "id": "gemini-5h",
                  "name": "Five Hour Limit Remaining",
                  "window": "5h",
                  "remaining_fraction": 0.9237,
                  "reset_time": "2026-12-03T09:22:16Z"
                }
              ]
            },
            {
              "name": "Claude and GPT models",
              "description": "Models within this group: Claude Opus 5.5, Claude Sonnet 5.5",
              "buckets": [
                {
                  "id": "3p-weekly",
                  "name": "Weekly Limit Remaining",
                  "window": "weekly",
                  "remaining_fraction": 0.7716,
                  "reset_time": "2026-12-07T07:03:06Z"
                },
                {
                  "id": "3p-5h",
                  "name": "Five Hour Limit Remaining",
                  "window": "5h",
                  "remaining_fraction": 1,
                  "reset_time": "1970-01-01T00:00:00Z"
                }
              ]
            }
          ]
        }
      }
    }
    """

    func testParseAgyUsageAndSelectors() throws {
        let parsed = try parseAgyUsage(from: Data(sampleAgyJSON.utf8))
        XCTAssertEqual(parsed.groups.count, 2)

        let gemini = parsed.groups[0]
        XCTAssertEqual(gemini.shortName, "Gemini")
        XCTAssertEqual(gemini.modelsSubtitle, "Gemini 4 Neon, Gemini 4 Carbon")
        XCTAssertEqual(gemini.buckets[0].window, "5h")
        XCTAssertEqual(gemini.buckets[0].remainingPct, 92)
        XCTAssertEqual(gemini.buckets[1].window, "weekly")
        XCTAssertEqual(gemini.buckets[1].remainingPct, 62)

        let thirdParty = parsed.groups[1]
        XCTAssertEqual(thirdParty.shortName, "3P")
        XCTAssertTrue(thirdParty.buckets[0].isIdle)
        XCTAssertNil(thirdParty.buckets[0].resetsAt)
        XCTAssertEqual(thirdParty.buckets[1].remainingPct, 77)

        XCTAssertEqual(selectAgyPanelBuckets(parsed, mode: .fiveHour).map { $0.bucket.remainingPct }, [92, 100])
        XCTAssertEqual(selectAgyPanelBuckets(parsed, mode: .weekly).map { $0.bucket.remainingPct }, [62, 77])
        XCTAssertEqual(selectAgyPanelBuckets(parsed, mode: .both).count, 4)
        XCTAssertEqual(selectAgyPanelBuckets(parsed, mode: .lowest).map { $0.bucket.remainingPct }, [62, 77])
    }

    func testParseClaudeUsageLimitsAndLegacy() throws {
        let limitsJSON = """
        {
          "limits": [
            {"kind": "session", "group": "session", "percent": 15, "resets_at": "2026-12-03T11:05:00Z"},
            {"kind": "weekly_all", "group": "weekly", "percent": 45, "resets_at": "2026-12-06T13:00:00Z"}
          ]
        }
        """
        let parsed = try parseClaudeUsage(
            from: Data(limitsJSON.utf8),
            tierInfo: TierInfo(subscriptionType: "pro")
        )
        XCTAssertEqual(parsed.tierLabel, "PRO")
        XCTAssertEqual(parsed.windows.count, 2)
        XCTAssertEqual(parsed.windows[0].remainingPct, 85)
        XCTAssertEqual(parsed.windows[1].remainingPct, 55)
        XCTAssertEqual(selectClaudePanelWindows(parsed, mode: .both).map(\.tag), ["5h", "7d"])
        XCTAssertEqual(selectClaudePanelWindows(parsed, mode: .fiveHour).map(\.tag), ["5h"])
        XCTAssertEqual(selectClaudePanelWindows(parsed, mode: .weekly).map(\.tag), ["7d"])
        XCTAssertEqual(selectClaudePanelWindows(parsed, mode: .lowest).map(\.tag), ["7d"])

        let legacyJSON = """
        {
          "five_hour": {"utilization": 20, "resets_at": "2026-12-03T12:00:00Z"},
          "seven_day": {"utilization": 68, "resets_at": "2026-12-08T00:00:00Z"}
        }
        """
        let legacy = try parseClaudeUsage(
            from: Data(legacyJSON.utf8),
            tierInfo: TierInfo(subscriptionType: "max", rateLimitTier: "default_claude_max_20x")
        )
        XCTAssertEqual(legacy.tierLabel, "MAX 20x")
        XCTAssertEqual(legacy.windows[1].severity, .warn)
    }

    func testAgentProcessParsingAndFormatting() {
        XCTAssertEqual(formatDurationSeconds(45), "<1m")
        XCTAssertEqual(formatDurationSeconds(2700), "45m")
        XCTAssertEqual(formatDurationSeconds(5400), "1h 30m")
        XCTAssertEqual(formatMemoryKb(359552), "351 MB")
        XCTAssertEqual(formatMemoryKb(1572864), "1.5 GB")

        let psSample = """
        19020 1.8 359552 2700 Sl claude /Users/demo/.local/share/zed/external_agents/registry/claude-acp/v1/claude --output-format stream-json
        21000 12.4 1048576 125 Rl agy /Users/demo/.local/bin/agy --model neon
        21001 0.1 50000 1 S+ agy /Users/demo/.local/bin/agy usage --json
        21002 0.1 50000 1 S+ agy /Users/demo/.local/bin/agy -p /usage --output-format json
        21003 0.0 44080 6110 S claude /Users/demo/.local/bin/claude --chrome-native-host
        22000 0.5 20000 600 S+ rg rg claude
        """

        let cwds = [
            19020: "~/development/demo-api-service",
            21000: "~/development/macos-ai-usage-monitor",
        ]

        let agents = parseAgentProcesses(psSample) { cwds[$0] }
        XCTAssertEqual(agents.count, 2)
        XCTAssertEqual(agents[0].pid, 21000)
        XCTAssertEqual(agents[0].provider, .agy)
        XCTAssertTrue(agents[0].isBusy)
        XCTAssertEqual(agents[1].pid, 19020)
        XCTAssertEqual(agents[1].provider, .claude)
        XCTAssertEqual(agents[1].source, "Zed")
        XCTAssertEqual(agents[1].project, "demo-api-service")
    }

    func testParseAgentProcessesAcceptsMacOSEtime() {
        // macOS `ps` has no `etimes`; it reports `[[dd-]hh:]mm:ss` via `etime`.
        XCTAssertEqual(parseElapsedSeconds("15:14"), 914)
        XCTAssertEqual(parseElapsedSeconds("01:41:50"), 6110)
        XCTAssertEqual(parseElapsedSeconds("02-06:32:23"), 2 * 86_400 + 6 * 3600 + 32 * 60 + 23)
        XCTAssertEqual(parseElapsedSeconds("3600"), 3600)

        let ps = """
        83012  27.2 664352       15:14 S+   claude           claude
        96486   1.9 449408 02-06:32:23 S+   /Users/orion-abr /Users/orion-abrar/.local/bin/claude --resume abc
        """
        let agents = parseAgentProcesses(ps)
        XCTAssertEqual(agents.map(\.pid), [83012, 96486])
        XCTAssertEqual(agents[0].uptimeSec, 914)
        XCTAssertTrue(agents[0].isBusy)
    }

    func testClaudeRateLimitBackoffDelay() {
        XCTAssertEqual(ClaudeClient.retryDelay(fromHeader: "120"), 120)
        XCTAssertEqual(ClaudeClient.retryDelay(fromHeader: nil), 300)
        XCTAssertEqual(ClaudeClient.retryDelay(fromHeader: "1"), 60)
        XCTAssertEqual(ClaudeClient.retryDelay(fromHeader: "99999"), 1800)
        XCTAssertEqual(ClaudeClient.retryDelay(fromHeader: "soon"), 300)
    }

    func testClaudeUsageTextToUsageData() throws {
        let text = """
        You are currently using your subscription to power your Claude Code usage

        Current session: 8% used · resets Dec 4 at 5:29am (Asia/Dhaka)
        Current week (all models): 57% used · resets Dec 6 at 7:59pm (Asia/Dhaka)
        Current week (Sonnet only): 12% used · resets Dec 6 at 8pm (Asia/Dhaka)

        What's contributing to your usage?
        """
        let now = ISO8601DateFormatter().date(from: "2026-12-03T18:52:00Z")!
        let payload = try XCTUnwrap(claudeUsagePayload(fromUsageText: text, now: now))
        let data = try parseClaudeUsage(from: payload, tierInfo: TierInfo(subscriptionType: "max"))

        let five = try XCTUnwrap(data.windows.first { $0.tag == "5h" })
        XCTAssertEqual(five.usedPct, 8)
        XCTAssertEqual(five.resetsAt, ISO8601DateFormatter().date(from: "2026-12-03T23:29:00Z")) // 5:29am +06
        let week = try XCTUnwrap(data.windows.first { $0.tag == "7d" })
        XCTAssertEqual(week.usedPct, 57)
        XCTAssertEqual(week.resetsAt, ISO8601DateFormatter().date(from: "2026-12-06T13:59:00Z")) // 7:59pm +06
        XCTAssertEqual(data.windows.count, 3)

        XCTAssertNil(claudeUsagePayload(fromUsageText: "Unknown command", now: now))
        let stream = #"{"type":"system"}"# + "\n" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Current session: 1% used"}]}}"#
        XCTAssertEqual(claudeAssistantText(fromStreamJSON: stream), "Current session: 1% used")
    }

    func testNotchLayoutCalculatorCoexistenceAndFrames() {
        XCTAssertEqual(
            NotchLayoutCalculator.resolveEffectivePlacement(preference: .auto, peerRunning: false, defaultPairedSide: .left),
            .full
        )
        XCTAssertEqual(
            NotchLayoutCalculator.resolveEffectivePlacement(preference: .auto, peerRunning: true, defaultPairedSide: .left),
            .left
        )
        XCTAssertEqual(
            NotchLayoutCalculator.resolveEffectivePlacement(preference: .right, peerRunning: true, defaultPairedSide: .left),
            .right
        )

        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            notchRect: CGRect(x: 790, y: 1131, width: 220, height: 38)
        )

        let leftFrame = NotchLayoutCalculator.islandFrame(
            geometry: geometry,
            placement: .left,
            leftWidth: 120,
            rightWidth: 0
        )
        XCTAssertEqual(leftFrame, CGRect(x: 670, y: 1131, width: 230, height: 38))
        XCTAssertEqual(leftFrame.maxY, geometry.screenFrame.maxY) // flush with top, never below notch
        XCTAssertEqual(leftFrame.height, geometry.notchRect.height)

        let rightFrame = NotchLayoutCalculator.islandFrame(
            geometry: geometry,
            placement: .right,
            leftWidth: 0,
            rightWidth: 80
        )
        XCTAssertEqual(rightFrame, CGRect(x: 900, y: 1131, width: 190, height: 38))
        XCTAssertEqual(leftFrame.maxX, rightFrame.minX) // exact half-notch split, no overlap

        let fullFrame = NotchLayoutCalculator.islandFrame(
            geometry: geometry,
            placement: .full,
            leftWidth: 70,
            rightWidth: 90
        )
        XCTAssertEqual(fullFrame, CGRect(x: 720, y: 1131, width: 380, height: 38))

        let expanded = NotchLayoutCalculator.expandedFrame(
            geometry: geometry,
            contentWidth: 400,
            contentHeight: 360
        )
        XCTAssertEqual(expanded, CGRect(x: 684, y: 755, width: 432, height: 414))
        XCTAssertEqual(expanded.maxY, 1169)
    }
}
