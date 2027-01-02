import XCTest
import AppKit
@testable import Core

/// 실제 명령은 절대 실행하지 않는다. 기록만 하고, 정해 둔 종료 코드를 돌려준다.
final class FakeRunner: Runner {
    var log: [Command] = [], codes: [String: Int32] = [:], canStart = true, stopped = 0
    var exits: [() -> Void] = []
    func run(_ c: Command) -> Int32 { log.append(c); return codes[c.args.first ?? ""] ?? 0 }
    func start(_ c: Command, onExit: @escaping () -> Void) -> (() -> Void)? {
        log.append(c); exits.append(onExit)
        return canStart ? { self.stopped += 1 } : nil
    }
    var names: [String] { log.map { ($0.path as NSString).lastPathComponent } }
}

final class CommandTests: XCTestCase {
    func testDefaultIsEightHours() {
        XCTAssertEqual(Commands.keepAwake(hours: Hours.standard, pid: 7).line, "/usr/bin/caffeinate -i -t 28800 -w 7")
    }
    func testBlackWindowAlsoBlocksScreenSaver() {
        XCTAssertEqual(Commands.keepAwake(hours: 0.5, pid: 7, blackWindow: true).args, ["-di", "-t", "1800", "-w", "7"])
    }
    func testDisplaySleepCommand() { XCTAssertEqual(Commands.displaySleep.line, "/usr/bin/pmset displaysleepnow") }
    func testToolsExist() {
        for p in ["/usr/bin/pmset", "/usr/bin/caffeinate", "/usr/bin/open", "/bin/launchctl"] {
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: p), p)
        }
    }
    func testDryRunnerOnlyPrints() {
        var out: [String] = []
        let r = DryRunner { out.append($0) }
        XCTAssertEqual(r.run(Command("/usr/bin/false", [])), 0) // 실제로 실행했다면 1
        XCTAssertNotNil(r.start(Command("/no/such", []), onExit: {}))
        XCTAssertEqual(out, ["[dry-run] /usr/bin/false", "[dry-run] /no/such"])
    }
    func testRealRunnerReportsExitCodes() {
        let r = RealRunner()
        XCTAssertEqual(r.run(Command("/usr/bin/true", [])), 0)
        XCTAssertEqual(r.run(Command("/usr/bin/false", [])), 1)
        XCTAssertEqual(r.run(Command("/no/such", [])), 127)
    }
    func testRealRunnerStopTerminatesChild() {
        let done = expectation(description: "exit")
        let stop = RealRunner().start(Command("/bin/sleep", ["60"])) { done.fulfill() }
        stop?()
        wait(for: [done], timeout: 5)
    }
}

final class OptionTests: XCTestCase {
    func testEmpty() throws { XCTAssertEqual(try Options.parse([]), Options()) }
    func testAll() throws {
        let o = try Options.parse(["--dry-run", "--ui", "--black", "--hours", "6.5"])
        XCTAssertTrue(o.dryRun && o.ui && o.black); XCTAssertEqual(o.hours, 6.5)
    }
    func testCountdownNeedsExplicitFlag() throws {
        let plain = try Options.parse([])
        XCTAssertFalse(plain.now || plain.black || plain.scheduled) // 그냥 열면 메뉴만
        XCTAssertTrue(try Options.parse(["--now"]).now)
    }
    func testEnvForcesDryRun() throws {
        XCTAssertTrue(try Options.parse([], env: ["BLACKSCREEN_DRY_RUN": "1"]).dryRun)
    }
    func testBadHours() {
        for v in ["0", "25", "-1", "abc", "nan", "inf"] { XCTAssertThrowsError(try Options.parse(["--hours", v]), v) }
        XCTAssertThrowsError(try Options.parse(["--hours"]))
    }
    func testTypoIsRejected() { XCTAssertThrowsError(try Options.parse(["--dryrun"])) } // 오타로 화면이 꺼지면 안 된다
    func testSchedule() throws {
        XCTAssertEqual(try Options.parse(["--schedule", "01:30"]).schedule, .on(ClockTime(hour: 1, minute: 30)!))
        XCTAssertEqual(try Options.parse(["--schedule", "off"]).schedule, .off)
        XCTAssertThrowsError(try Options.parse(["--schedule", "25:00"]))
    }
}

final class ScheduleTests: XCTestCase {
    var dir: URL!, fake: FakeRunner!
    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        fake = FakeRunner()
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }
    func make(_ app: String = "/A/검은화면.app", dry: Bool = false) -> Schedule {
        Schedule(dir: dir, appPath: app, uid: 501, runner: fake, dryRun: dry)
    }

    func testClockTime() {
        XCTAssertEqual(ClockTime("1:05")?.text, "01:05")
        for s in ["24:00", "1:60", "0130", "1:5", "", ":", "+1:05", "01:00:00"] { XCTAssertNil(ClockTime(s), s) }
    }
    func testOffByDefault() { XCTAssertNil(make().current) }
    func testEnableWritesValidPlist() throws {
        let s = make()
        XCTAssertTrue(s.enable(at: ClockTime("01:30")!))
        XCTAssertEqual(s.current?.text, "01:30")
        XCTAssertEqual(fake.log.map { $0.args[0] }, ["bootout", "bootstrap"])
        XCTAssertEqual(RealRunner().run(Command("/usr/bin/plutil", ["-lint", s.plistURL.path])), 0)
        let p = s.plist(at: ClockTime("01:30")!)
        XCTAssertEqual(p["ProgramArguments"] as? [String], ["/usr/bin/open", "-n", "/A/검은화면.app", "--args", "--scheduled"])
        XCTAssertNil(p["RunAtLoad"]) // 켜는 순간 실행되면 안 된다
    }
    func testDisableRemovesPlist() {
        let s = make(); s.enable(at: ClockTime("01:30")!)
        XCTAssertTrue(s.disable()); XCTAssertNil(s.current)
        XCTAssertTrue(s.disable())
    }
    func testFailedBootstrapLeavesItOff() {
        fake.codes["bootstrap"] = 5
        let s = make()
        XCTAssertFalse(s.enable(at: ClockTime("01:30")!)); XCTAssertNil(s.current)
    }
    func testDryRunWritesNothing() {
        XCTAssertTrue(make(dry: true).enable(at: ClockTime("01:30")!))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }
    func testDetectsMovedApp() {
        make().enable(at: ClockTime("01:30")!)
        XCTAssertFalse(make().pointsElsewhere); XCTAssertTrue(make("/B/검은화면.app").pointsElsewhere)
    }
    func testLateRunIsSkipped() {
        func ok(_ now: String, _ at: String) -> Bool { Schedule.isOnTime(now: ClockTime(now)!, scheduled: ClockTime(at)!) }
        XCTAssertTrue(ok("01:00", "01:00")); XCTAssertTrue(ok("01:30", "01:00"))
        XCTAssertFalse(ok("01:31", "01:00")); XCTAssertFalse(ok("09:00", "01:00"))
        XCTAssertTrue(ok("00:10", "23:55")); XCTAssertFalse(ok("00:59", "01:00"))
    }
}

final class NightTests: XCTestCase {
    let fake = FakeRunner(), t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var shown = 0, hidden = 0, logs: [String] = []
    lazy var night: Night = {
        let n = Night(runner: fake, pid: 7)
        n.showCover = { self.shown += 1 }; n.hideCover = { self.hidden += 1 }; n.log = { self.logs.append($0) }
        return n
    }()
    var pmsetCount: Int { fake.names.filter { $0 == "pmset" }.count }

    func testKeepsAwakeThenCoversThenSleeps() {
        XCTAssertTrue(night.begin(hours: 8, mode: .sleep, now: t0))
        XCTAssertEqual(fake.names, ["caffeinate", "pmset"])
        XCTAssertEqual(night.endsAt, t0.addingTimeInterval(28800)); XCTAssertEqual(shown, 1)
    }
    func testScreenUntouchedIfKeepAwakeFails() {
        fake.canStart = false
        XCTAssertFalse(night.begin(hours: 8, mode: .sleep))
        XCTAssertEqual(pmsetCount, 0); XCTAssertEqual(shown, 0); XCTAssertFalse(night.isAwake)
    }
    func testBlackModeNeverCallsPmset() {
        night.begin(hours: 8, mode: .black)
        XCTAssertEqual(pmsetCount, 0); XCTAssertEqual(shown, 1); XCTAssertEqual(fake.log[0].args[0], "-di")
    }
    func testPmsetFailureStaysBlack() {
        fake.codes["displaysleepnow"] = 1
        night.begin(hours: 8, mode: .sleep)
        XCTAssertEqual(night.mode, .black); XCTAssertTrue(night.isCovered); XCTAssertEqual(shown, 1)
        XCTAssertEqual(fake.log.last?.args[0], "-di"); XCTAssertEqual(fake.stopped, 1)
        fake.exits[0](); XCTAssertTrue(night.isAwake) // 교체된 옛 caffeinate의 종료는 무시
    }

    // 비판 1: Esc는 덮개만 걷는다
    func testEscKeepsMacAwake() {
        for mode in [DisplayMode.sleep, .black] {
            night.begin(hours: 8, mode: mode, now: t0)
            night.lift(by: "Esc", now: t0.addingTimeInterval(3600))
            XCTAssertFalse(night.isCovered); XCTAssertTrue(night.isAwake)
            XCTAssertEqual(night.endsAt, t0.addingTimeInterval(28800))
        }
        XCTAssertEqual(fake.log.last?.args.prefix(3), ["-i", "-t", "25200"]) // 화면 유지(-d)는 풀림
    }
    // 비판 4: 시간이 다 돼도 덮개는 그대로
    func testCoverStaysWhenTimeIsUp() {
        for mode in [DisplayMode.sleep, .black] {
            night.begin(hours: 8, mode: mode); fake.exits.last?()
            XCTAssertFalse(night.isAwake); XCTAssertTrue(night.isCovered)
        }
        XCTAssertEqual(hidden, 0)
    }
    func testStillResleepsAfterTimeIsUp() {
        night.begin(hours: 8, mode: .sleep); fake.exits[0]()
        XCTAssertEqual(night.check(idleSeconds: 40000, locked: false), .resleep)
    }
    func testRestartReplacesOldSession() {
        night.begin(hours: 8, mode: .sleep); night.begin(hours: 4, mode: .sleep)
        XCTAssertEqual(fake.stopped, 1)
        fake.exits[0](); XCTAssertTrue(night.isAwake)
    }
    func testStopEndsKeepAwake() {
        night.begin(hours: 8, mode: .sleep); night.lift(by: "Esc"); night.stop()
        XCTAssertFalse(night.isAwake); XCTAssertEqual(fake.stopped, 1)
    }

    // 비판 2: 저절로 켜지면 3초 뒤 다시 끈다
    func testSelfWakeIsTurnedOffQuickly() {
        night.begin(hours: 8, mode: .sleep)
        XCTAssertEqual(night.displayWoke(idleSeconds: 5000), .checkAgain(after: 3))
        XCTAssertEqual(night.check(idleSeconds: 5003, locked: false), .resleep)
        XCTAssertEqual(pmsetCount, 2); XCTAssertEqual(night.resleeps, 1)
    }
    func testBumpGivesTimeToReadThenSleeps() {
        night.begin(hours: 8, mode: .sleep, now: t0)
        XCTAssertEqual(night.displayWoke(idleSeconds: 0.1, now: t0 + 60), .checkAgain(after: 30))
        XCTAssertEqual(night.check(idleSeconds: 30, locked: false), .resleep)
    }
    // 1월 2일 기록: 끄자마자 손이 스쳐 켜졌고, 유예 시간 안이라 macOS가 0.3초 만에 잠금을 풀었다
    func testTouchRightAfterSleepIsTurnedOffQuickly() {
        night.begin(hours: 8, mode: .sleep, now: t0)
        XCTAssertEqual(night.displayWoke(idleSeconds: 5, now: t0 + 2), .checkAgain(after: 3))
        XCTAssertFalse(night.unlockedByPerson(now: t0 + 2.3))
        XCTAssertEqual(night.check(idleSeconds: 8, locked: false, now: t0 + 5), .resleep)
        XCTAssertTrue(night.isCovered); XCTAssertEqual(pmsetCount, 2)
    }
    func testPasswordMeansPerson() {
        night.begin(hours: 8, mode: .sleep, now: t0)
        XCTAssertFalse(night.unlockedByPerson(now: t0 + 1)) // 켜졌다는 알림보다 잠금 해제가 먼저 온 경우
        _ = night.displayWoke(idleSeconds: 0, now: t0 + 30000)
        XCTAssertFalse(night.unlockedByPerson(now: t0 + 30000.3))
        XCTAssertTrue(night.unlockedByPerson(now: t0 + 30005))
    }
    func testUnlockInBlackModeIsAlwaysPerson() {
        night.begin(hours: 8, mode: .black, now: t0)
        XCTAssertTrue(night.unlockedByPerson(now: t0 + 1))
    }
    func testPostponesWhileTypingButNotForever() {
        night.begin(hours: 8, mode: .sleep); _ = night.displayWoke(idleSeconds: 0)
        for _ in 0..<24 { XCTAssertEqual(night.check(idleSeconds: 1, locked: true), .checkAgain(after: 5)) }
        XCTAssertEqual(night.check(idleSeconds: 1, locked: true), .resleep)
    }
    func testNothingHappensOnceLifted() {
        night.begin(hours: 8, mode: .sleep); night.lift(by: "Esc")
        XCTAssertEqual(night.displayWoke(idleSeconds: 5000), .none)
        XCTAssertEqual(night.check(idleSeconds: 5000, locked: false), .none); XCTAssertEqual(pmsetCount, 1)
    }

    // 비판 3: 깜빡임 막기
    func testStopsFlickeringAfterFiveInTenMinutes() {
        night.begin(hours: 8, mode: .sleep, now: t0)
        for i in 1...5 { XCTAssertEqual(night.check(idleSeconds: 99, locked: false, now: t0 + Double(i) * 60), .resleep) }
        XCTAssertEqual(night.check(idleSeconds: 99, locked: false, now: t0 + 360), .stayBlack)
        XCTAssertEqual(pmsetCount, 6); XCTAssertEqual(night.mode, .black); XCTAssertTrue(night.isCovered)
        XCTAssertEqual(fake.log.last?.args[0], "-di")
    }
    func testRareWakesNeverSwitchMode() {
        night.begin(hours: 8, mode: .sleep, now: t0)
        for i in 1...20 { XCTAssertEqual(night.check(idleSeconds: 99, locked: false, now: t0 + Double(i) * 1200), .resleep) }
    }
    func testLockedScreenIsAlwaysTurnedOff() { // 잠금 화면은 덮개로 못 가린다
        night.begin(hours: 8, mode: .sleep, now: t0)
        for i in 1...8 { XCTAssertEqual(night.check(idleSeconds: 99, locked: true, now: t0 + Double(i) * 10), .resleep) }
    }
    func testDisplayThatNeverSlept() {
        night.begin(hours: 8, mode: .sleep); night.displayDidNotSleep()
        XCTAssertEqual(night.mode, .black); XCTAssertTrue(night.isCovered)
    }
    func testLogsWhatHappened() { // 비판 15
        night.begin(hours: 8, mode: .sleep); _ = night.displayWoke(idleSeconds: 50)
        _ = night.check(idleSeconds: 53, locked: false); night.lift(by: "Esc")
        XCTAssertEqual(logs, ["시작: 8.0시간, 화면 끄기", "화면 켜짐: 마지막 입력 50초 전", "다시 끄기 1번째", "덮개 걷음: Esc"])
    }
}

/// 창을 화면에 띄우지 않고 메모리에만 그려서 확인한다.
final class CoverTests: XCTestCase {
    func make() -> CoverWindow { CoverWindow(frame: NSRect(x: 0, y: 0, width: 600, height: 300), hint: "안내") }
    func key(_ code: UInt16) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }
    /// 검은 바탕 위에 내용을 그려 가장 밝은 값(0~1)을 잰다
    func brightest(_ w: CoverWindow) throws -> CGFloat {
        let v = try XCTUnwrap(w.contentView)
        let r = try XCTUnwrap(v.bitmapImageRepForCachingDisplay(in: v.bounds))
        v.cacheDisplay(in: v.bounds, to: r)
        var m: CGFloat = 0
        for y in 0..<r.pixelsHigh { for x in 0..<r.pixelsWide {
            let c = try XCTUnwrap(r.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            m = max(m, max(c.redComponent, c.greenComponent, c.blueComponent) * c.alphaComponent)
        } }
        return m
    }
    func testPureBlackUntilTouched() throws {
        let w = make(), c = try XCTUnwrap(w.backgroundColor.usingColorSpace(.sRGB))
        XCTAssertEqual([c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent], [0, 0, 0, 1])
        XCTAssertTrue(w.isOpaque); XCTAssertFalse(w.isVisible)
        XCTAssertEqual(try brightest(w), 0)
    }
    func testHintIsVisibleButDim() throws { // 비판 7
        let w = make(); var focused = 0
        w.onHint = { focused += 1 }
        w.keyDown(with: try key(49)); w.keyDown(with: try key(49))
        XCTAssertEqual(focused, 1)
        let m = try brightest(w)
        XCTAssertGreaterThan(m, 0.2); XCTAssertLessThan(m, 0.45)
        w.hideHint(); XCTAssertEqual(try brightest(w), 0)
    }
    func testOnlyEscOrSecondClickLifts() throws {
        let w = make(); var lifted: [String] = []
        w.onLift = { lifted.append($0) }
        w.keyDown(with: try key(49)); w.keyDown(with: try key(36)); XCTAssertEqual(lifted, [])
        w.hideHint(); w.clicked(); XCTAssertEqual(lifted, [])
        w.clicked(); XCTAssertEqual(lifted, ["클릭"])
        w.keyDown(with: try key(53)); XCTAssertEqual(lifted, ["클릭", "Esc"])
    }
    func testCoversMenuBarAndTakesKeys() {
        let f = NSRect(x: 0, y: 0, width: 1920, height: 1080), w = CoverWindow(frame: f, hint: "")
        XCTAssertEqual(w.frame, f); XCTAssertEqual(w.constrainFrameRect(f, to: nil), f)
        XCTAssertGreaterThan(w.level.rawValue, NSWindow.Level.mainMenu.rawValue); XCTAssertTrue(w.canBecomeKey)
    }
    func testDisconnectedMonitorCountsAsOff() {
        let virtual: (UInt32) -> Bool = { $0 >= 300 }
        XCTAssertTrue(Displays.anyLit([2, 310], isVirtual: virtual, isAsleep: { _ in false }))
        XCTAssertFalse(Displays.anyLit([2, 310], isVirtual: virtual, isAsleep: { $0 == 2 }))
        XCTAssertFalse(Displays.anyLit([311], isVirtual: virtual, isAsleep: { _ in false })) // 실측한 상황
    }
    func testPickingTime() throws {
        let t = try XCTUnwrap(ClockTime("23:58"))
        XCTAssertTrue(t.isPM); XCTAssertEqual(t.hour12, 11)
        XCTAssertEqual(t.addingHours(1).text, "00:58"); XCTAssertEqual(t.addingHours(12).text, "11:58")
        XCTAssertEqual(ClockTime("00:00")?.addingHours(-1).text, "23:00"); XCTAssertEqual(ClockTime("00:00")?.hour12, 12)
        XCTAssertEqual(t.steppingMinutes(up: true).text, "23:00"); XCTAssertEqual(t.steppingMinutes(up: false).text, "23:55")
        XCTAssertEqual(ClockTime("01:00")?.steppingMinutes(up: false).text, "01:55"); XCTAssertEqual(ClockTime("01:00")?.steppingMinutes(up: true).text, "01:05")
    }
    func testVirtualDisplaysAreLeftAlone() { // 비판 5
        XCTAssertEqual(Displays.toCover([2, 310], isVirtual: { $0 == 310 }), [2])
        XCTAssertEqual(Displays.toCover([310], isVirtual: { _ in true }), [])
        XCTAssertFalse(Displays.isVirtual(0xFFFF_FFFE)) // 모르는 화면은 실제 모니터로 본다
    }
}
