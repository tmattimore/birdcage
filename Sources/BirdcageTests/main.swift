import BirdcageCore
import Foundation

var failures = 0
var passed = 0

func expect(_ condition: Bool, _ message: String, file: String = #fileID, line: Int = #line) {
    if condition {
        passed += 1
    } else {
        failures += 1
        fputs("FAIL [\(file):\(line)]: \(message)\n", stderr)
    }
}

// 1. URLMatcher
do {
    let blocked = [
        "https://x.com",
        "https://x.com/home",
        "https://www.x.com/mrnugget/status/12345",
        "http://mobile.x.com/notifications",
        "https://TWITTER.COM/home",
        "https://pro.x.com:443/i/decks",
    ]
    for url in blocked {
        expect(URLMatcher.isBlockedURL(url), "Expected blocked: \(url)")
    }

    let allowed = [
        "https://api.x.com/2/tweets",
        "https://api.twitter.com/2/tweets",
        "https://myx.com",
        "https://nottwitter.com",
        "https://example.com/?ref=https://x.com",
        "https://ampcode.com/threads/123",
        "http://127.0.0.1:48912/blocked",
        "file:///Users/mrnugget/x.com",
        "",
        "not a url",
    ]
    for url in allowed {
        expect(!URLMatcher.isBlockedURL(url), "Expected allowed: \(url)")
    }
}

// 2. HostsFileEditor
do {
    let original = """
    ##
    # Host Database
    ##
    127.0.0.1\tlocalhost
    ::1             localhost
    """

    expect(!HostsFileEditor.isBlocked(content: original), "Original hosts should not be blocked")

    let blockedOnce = HostsFileEditor.applyingBlock(to: original)
    expect(HostsFileEditor.isBlocked(content: blockedOnce), "Blocked hosts should report blocked")
    expect(blockedOnce.contains("127.0.0.1 x.com"), "Should block x.com over IPv4")
    expect(blockedOnce.contains("::1 x.com"), "Should block x.com over IPv6")
    expect(blockedOnce.contains("twitter.com"), "Should block twitter.com")
    expect(!blockedOnce.contains("api.x.com"), "Should keep api.x.com unblocked for CLI/API clients")
    expect(!blockedOnce.contains("api.twitter.com"), "Should keep api.twitter.com unblocked for CLI/API clients")
    expect(blockedOnce.contains("127.0.0.1\tlocalhost"), "Should preserve existing localhost entry")

    let blockedTwice = HostsFileEditor.applyingBlock(to: blockedOnce)
    expect(blockedTwice == blockedOnce, "applyingBlock should be idempotent")

    let restored = HostsFileEditor.removingBlock(from: blockedOnce)
    expect(!HostsFileEditor.isBlocked(content: restored), "Restored hosts should not be blocked")
    expect(restored == original + "\n", "Restored hosts should match original verbatim")

    // Verify helper shell script and generated admin commands pass /bin/sh -n
    func checkShellSyntax(_ script: String, label: String) {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("birdcage-sh-\(UUID().uuidString).sh")
        try! script.write(to: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-n", tmp.path]
        try! proc.run()
        proc.waitUntilExit()
        expect(proc.terminationStatus == 0, "\(label) should pass sh -n syntax check")
    }
    checkShellSyntax(HostsBlocker.helperScriptSource(), label: "Helper script")
    let installCmd = HostsBlocker.installHelperShellCommand(username: "mrnugget")
    expect(!installCmd.contains("; ;"), "Install command must not contain empty '; ;' statements")
    checkShellSyntax(installCmd, label: "Install helper command")
    checkShellSyntax(HostsBlocker.directActionShellCommand(action: "block"), label: "Direct block command")
    checkShellSyntax(HostsBlocker.directActionShellCommand(action: "unblock"), label: "Direct unblock command")

    // Verify generated sudoers line parses with visudo -cf
    let tmpSudoers = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("birdcage-sudoers-\(UUID().uuidString)")
    try! HostsBlocker.sudoersLine(username: "mrnugget").write(to: tmpSudoers, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: tmpSudoers) }
    let visudo = Process()
    visudo.executableURL = URL(fileURLWithPath: "/usr/sbin/visudo")
    visudo.arguments = ["-cf", tmpSudoers.path]
    visudo.standardOutput = Pipe()
    visudo.standardError = Pipe()
    try! visudo.run()
    visudo.waitUntilExit()
    expect(visudo.terminationStatus == 0, "Generated sudoers line should pass visudo -cf")
}

// 3. MathChallenge
do {
    struct SeededRNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1
            return state
        }
    }
    var rng = SeededRNG(state: 42)
    for _ in 0..<25 {
        let challenge = MathChallenge.generate(using: &rng)
        expect(challenge.isCorrect("\(challenge.answer)"), "Exact answer should pass for \(challenge.prompt)")
        expect(challenge.isCorrect("  \(challenge.answer) \n"), "Whitespace-padded answer should pass")
        expect(!challenge.isCorrect("\(challenge.answer + 1)"), "Off-by-one should fail")
        expect(!challenge.isCorrect("abc"), "Non-numeric input should fail")
    }
}

// 4. StateStore persistence & stats
do {
    let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("birdcage-test-\(UUID().uuidString)")
    let stateFile = tmpDir.appendingPathComponent("state.json")
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let store = StateStore(fileURL: stateFile)
    store.addGoal("   ")
    expect(store.state.goals.isEmpty, "Whitespace-only goal should be ignored")

    store.addGoal("Ship Birdcage")
    store.addGoal("Review PRs")
    expect(store.state.goals.count == 2, "Should store 2 goals")

    let firstID = store.state.goals[0].id
    store.toggleGoal(id: firstID)
    expect(store.state.goals[0].done == true, "First goal should be done")
    expect(store.unfinishedGoals.count == 1, "Should have 1 unfinished goal")

    let t0 = Date(timeIntervalSince1970: 1_764_500_000)
    store.recordBlockStarted(at: t0)
    store.recordPeekBlocked(count: 3, at: t0)
    store.recordUnblockAttemptStarted(at: t0)
    store.recordUnblockAttemptAbandoned(at: t0)
    store.recordUnblockCompleted(relockAfter: 900, at: t0.addingTimeInterval(600))

    // Reload from disk
    let reloaded = StateStore(fileURL: stateFile)
    expect(reloaded.state.goals.count == 2, "Goals should persist across reloads")
    expect(reloaded.state.goals[0].done == true, "Done state should persist")
    expect(reloaded.state.relockAt == t0.addingTimeInterval(1500), "Relock timer should persist")
    let stats = reloaded.state.dailyStats[reloaded.todayKey(for: t0)]
    expect(stats?.peeksBlocked == 3, "Peeks count should persist")
    expect(stats?.unblockAttemptsAbandoned == 1, "Abandoned count should persist")
    expect(stats?.unblocksCompleted == 1, "Completed unblock count should persist")
    expect(Int(stats?.totalBlockedSeconds ?? 0) == 600, "Total blocked seconds should accumulate")
}

// 5. BlockedPageServer HTTP & HTML escaping
do {
    final class ToggleBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _value: UUID?
        var value: UUID? {
            get { lock.lock(); defer { lock.unlock() }; return _value }
            set { lock.lock(); defer { lock.unlock() }; _value = newValue }
        }
    }
    let goalID = UUID()
    let toggled = ToggleBox()

    let server = BlockedPageServer(
        snapshotProvider: {
            StateSnapshot(
                goals: [DailyGoal(id: goalID, text: "Fix <script>alert(1)</script> & ship", done: false)],
                stats: DailyStats(peeksBlocked: 7, unblockAttemptsAbandoned: 2),
                blockedSince: Date().addingTimeInterval(-125),
                isBlocked: true
            )
        },
        onToggleGoal: { id in
            toggled.value = id
        }
    )

    try! server.start(preferredPort: 0)
    defer { server.stop() }
    expect(server.port > 0, "Server should bind an ephemeral port")

    let getSem = DispatchSemaphore(value: 0)
    var htmlBody = ""
    var getStatus = 0
    URLSession.shared.dataTask(with: server.blockedURL) { data, resp, _ in
        getStatus = (resp as? HTTPURLResponse)?.statusCode ?? 0
        htmlBody = String(data: data ?? Data(), encoding: .utf8) ?? ""
        getSem.signal()
    }.resume()
    _ = getSem.wait(timeout: .now() + 3)

    expect(getStatus == 200, "GET /blocked should return 200 (got \(getStatus))")
    expect(htmlBody.contains("Fix &lt;script&gt;alert(1)&lt;/script&gt; &amp; ship"), "Goal HTML should be escaped")
    expect(!htmlBody.contains("<script>alert(1)</script>"), "Raw script tag must not appear in HTML")
    expect(htmlBody.contains("Peeks caught"), "Should render stats")

    let postSem = DispatchSemaphore(value: 0)
    var postReq = URLRequest(url: URL(string: "http://127.0.0.1:\(server.port)/toggle-goal?id=\(goalID.uuidString)")!)
    postReq.httpMethod = "POST"
    var postStatus = 0
    URLSession.shared.dataTask(with: postReq) { _, resp, _ in
        postStatus = (resp as? HTTPURLResponse)?.statusCode ?? 0
        postSem.signal()
    }.resume()
    _ = postSem.wait(timeout: .now() + 3)

    expect(postStatus == 200, "POST /toggle-goal should return 200")
    expect(toggled.value == goalID, "POST /toggle-goal should invoke callback with goal UUID")
}

if failures > 0 {
    fputs("\(failures) test(s) failed (\(passed) passed)\n", stderr)
    exit(1)
}
print("All \(passed) Birdcage tests passed!")
