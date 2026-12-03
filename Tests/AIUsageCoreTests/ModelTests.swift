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

    func testNotchLayoutCalculatorCoexistenceAndFrames() {
        XCTAssertEqual(
            NotchLayoutCalculator.resolveEffectivePlacement(preference: .auto, peerRunning: false, defaultPairedSide: .left),
            .wrap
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

        let leftFrame = NotchLayoutCalculator.collapsedFrame(
            geometry: geometry,
            placement: .left,
            leftWidth: 120,
            rightWidth: 0
        )
        XCTAssertEqual(leftFrame, CGRect(x: 662, y: 1131, width: 142, height: 38))
        XCTAssertEqual(leftFrame.maxX, 804) // 790 + 14 seam overlap

        let rightFrame = NotchLayoutCalculator.collapsedFrame(
            geometry: geometry,
            placement: .right,
            leftWidth: 0,
            rightWidth: 80
        )
        XCTAssertEqual(rightFrame, CGRect(x: 996, y: 1131, width: 102, height: 38))
        XCTAssertEqual(rightFrame.minX, 996) // 1010 - 14 seam overlap
        XCTAssertLessThan(leftFrame.maxX, rightFrame.minX) // Zero overlap between paired apps

        let wrapFrame = NotchLayoutCalculator.collapsedFrame(
            geometry: geometry,
            placement: .wrap,
            leftWidth: 70,
            rightWidth: 90
        )
        XCTAssertEqual(wrapFrame, CGRect(x: 712, y: 1131, width: 396, height: 38))

        let hoveredLeft = NotchLayoutCalculator.collapsedFrame(
            geometry: geometry,
            placement: .left,
            leftWidth: 120,
            rightWidth: 0,
            extraHeight: 5,
            extraOuterWidth: 6
        )
        XCTAssertEqual(hoveredLeft, CGRect(x: 656, y: 1126, width: 148, height: 43))
        XCTAssertEqual(hoveredLeft.maxY, 1169)
        XCTAssertEqual(hoveredLeft.maxX, 804)

        let expanded = NotchLayoutCalculator.expandedFrame(
            geometry: geometry,
            contentWidth: 400,
            contentHeight: 360
        )
        XCTAssertEqual(expanded, CGRect(x: 684, y: 755, width: 432, height: 414))
        XCTAssertEqual(expanded.maxY, 1169)
    }
}
