import AppKit
import SwiftUI
import Core

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, ObservableObject {
    static let runNotice = Notification.Name("local.blackscreen.run")
    static var savedHours: Double {
        let h = UserDefaults.standard.double(forKey: "hours")
        return Hours.isValid(h) ? h : Hours.standard
    }

    @Published var hours: Double { didSet { if !options.dryRun { UserDefaults.standard.set(hours, forKey: "hours") } } }
    @Published var countdown: Int?
    @Published private(set) var countdownTotal = 5
    @Published var endsAt: Date?
    @Published var resleeps = 0
    @Published var scheduleOn: Bool
    @Published var scheduleTime: ClockTime
    private var pendingSchedule: DispatchWorkItem?
    @Published var message: String?
    @Published private(set) var pendingMode = DisplayMode.sleep

    let options: Options
    private let schedule: Schedule
    private let night: Night
    private var timer: Timer?
    private var checkTimer: Timer?
    private var window: NSWindow?
    private var covers: [CoverWindow] = []
    private var statusItem: NSStatusItem?
    private var displaySlept = false
    private var cursorHidden = false
    private var previousApp: NSRunningApplication?

    init(options: Options, runner: Runner, schedule: Schedule) {
        self.options = options
        self.schedule = schedule
        night = Night(runner: runner)
        hours = options.hours ?? Self.savedHours
        let t = schedule.current
        scheduleOn = t != nil
        scheduleTime = t ?? ClockTime(hour: 1, minute: 0)!
        super.init()
    }

    // MARK: 시작

    func applicationDidFinishLaunching(_ n: Notification) {
        if options.scheduled && !startedOnTime() { NSApp.terminate(nil); return }

        night.onChange = { [weak self] in self?.nightChanged() }
        night.showCover = { [weak self] in self?.showCovers() }
        night.hideCover = { [weak self] in self?.hideCovers() }
        if !options.dryRun { night.log = NightLog.write }

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(self, selector: #selector(scheduledRun), name: Self.runNotice, object: nil)
        dn.addObserver(self, selector: #selector(unlocked), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)

        // 앱을 옮겼으면 예약이 옛 위치를 가리키므로 고쳐 준다
        if !options.dryRun, let t = schedule.current, schedule.pointsElsewhere { schedule.enable(at: t) }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "검은화면")
        let menu = NSMenu()
        for (title, action) in [("화면 끄기", #selector(menuStart)), ("검은 창으로 덮기", #selector(menuBlack)),
                                ("창 열기", #selector(showWindow))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "앱 종료 (잠자기 막기도 끝남)", action: #selector(quit), keyEquivalent: "").target = self
        item.menu = menu
        statusItem = item

        if options.scheduled { startCountdown(.sleep, seconds: 60) }
        else if options.black { startCountdown(.black, seconds: 5) }
        else if options.now { startCountdown(.sleep, seconds: 5) }
        else { showWindow() } // 직접 열었을 때는 늘 메뉴부터. 버튼을 눌러야 센다.
    }

    /// 예약으로 떴을 때: 늦게 실행된 예약은 무시하고, 이미 떠 있는 앱이 있으면 그쪽에 맡긴다.
    private func startedOnTime() -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        guard let at = schedule.current, let now = ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0),
              Schedule.isOnTime(now: now, scheduled: at) else { return false }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != getpid() }
        guard others.isEmpty else {
            DistributedNotificationCenter.default().postNotificationName(Self.runNotice, object: nil, userInfo: nil, deliverImmediately: true)
            return false
        }
        return true
    }

    /// 이미 떠 있을 때 아이콘을 다시 더블클릭한 경우
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !night.isCovered { showWindow() }
        return false
    }

    func applicationWillTerminate(_ n: Notification) { if pendingSchedule != nil { applySchedule() }; night.onChange = {}; night.stop() }

    @objc private func scheduledRun() { if !night.isCovered { startCountdown(.sleep, seconds: 60) } }
    @objc private func menuStart() { startCountdown(.sleep, seconds: 5) }
    @objc private func menuBlack() { startCountdown(.black, seconds: 5) }
    @objc func quit() { NSApp.terminate(nil) }

    // MARK: 카운트다운

    func startCountdown(_ mode: DisplayMode, seconds: Int) {
        timer?.invalidate()
        message = nil
        pendingMode = mode
        countdownTotal = seconds
        countdown = seconds
        showWindow()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let c = self.countdown else { return }
            if c > 1 { self.countdown = c - 1 } else { self.fire() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func cancelCountdown() { timer?.invalidate(); timer = nil; countdown = nil }

    private func fire() {
        cancelCountdown()
        checkTimer?.invalidate()
        displaySlept = false
        guard night.begin(hours: hours, mode: pendingMode) else {
            message = "잠자기 막기를 시작하지 못해 화면을 끄지 않았습니다."
            return
        }
        if night.mode == .sleep && !options.dryRun { expectSleep() }
    }

    /// 끄기 명령을 보냈는데 10초가 지나도 켜져 있으면 검은 창으로 버틴다
    private func expectSleep() {
        displaySlept = false
        after(10) { [weak self] in
            guard let self, !self.displaySlept, Displays.anyLit(Displays.online) else { return }
            self.night.displayDidNotSleep()
        }
    }

    private func after(_ s: Double, _ f: @escaping () -> Void) {
        checkTimer?.invalidate()
        let t = Timer(timeInterval: s, repeats: false) { _ in f() }
        RunLoop.main.add(t, forMode: .common)
        checkTimer = t
    }

    func stop() { night.stop() }

    private func nightChanged() { endsAt = night.endsAt; resleeps = night.resleeps }

    // MARK: 화면 상태

    private var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
    private var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    @objc private func screensSlept() { displaySlept = true; checkTimer?.invalidate() }

    @objc private func screensWoke() {
        let idle = idleSeconds
        if night.isCovered && idle < 10 { focusCover() } // 사람이 깨웠을 때만. 아니면 작업 중인 앱의 포커스를 뺏지 않는다
        follow(night.displayWoke(idleSeconds: idle))
    }

    private func follow(_ action: WakeAction) {
        switch action {
        case .none, .stayBlack: break
        case .resleep: if night.mode == .sleep { expectSleep() }
        case .checkAgain(let s):
            after(s) { [weak self] in
                guard let self else { return }
                self.follow(self.night.check(idleSeconds: self.idleSeconds, locked: self.isLocked))
            }
        }
    }

    /// 암호를 넣었다면 사람이다
    @objc private func unlocked() { if night.unlockedByPerson() { lift("잠금 해제") } }

    private func lift(_ reason: String) {
        guard night.isCovered else { return }
        checkTimer?.invalidate()
        night.lift(by: reason)
        showWindow()
    }

    // MARK: 덮개

    private func showCovers() {
        guard !options.dryRun else { print("[dry-run] 검은 덮개 표시 (실제 모니터만)"); fflush(stdout); return }
        window?.orderOut(nil)
        layoutCovers()
        if !cursorHidden { NSCursor.hide(); cursorHidden = true }
        // 밤새 돌아가는 앱의 키 입력이 덮개로 오지 않게 포커스를 돌려준다. 사람이 건드리면 다시 가져온다.
        if let p = previousApp, !p.isTerminated { p.activate() } else { focusCover() }
    }

    private func layoutCovers() {
        covers.forEach { $0.orderOut(nil) }
        let screens = NSScreen.screens.compactMap { s -> (UInt32, NSScreen)? in
            (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { ($0.uint32Value, s) }
        }
        let ids = Displays.toCover(screens.map(\.0))
        covers = screens.filter { ids.contains($0.0) }.map { _, s in
            let w = CoverWindow(frame: s.frame, hint: "클릭하면 화면이 돌아옵니다\n그대로 두면 다시 깜깜해집니다")
            w.onLift = { [weak self] in self?.lift($0) }
            w.onHint = { [weak self] in self?.focusCover() }
            w.orderFrontRegardless()
            return w
        }
    }

    private func focusCover() {
        NSApp.activate(ignoringOtherApps: true)
        covers.first?.makeKeyAndOrderFront(nil)
    }

    private func hideCovers() {
        covers.forEach { $0.orderOut(nil) }
        covers = []
        if cursorHidden { NSCursor.unhide(); cursorHidden = false }
    }

    @objc private func screensChanged() { if night.isCovered && !options.dryRun { layoutCovers() } }

    // MARK: 예약

    /// 시각 버튼은 연달아 누르므로 손을 멈춘 뒤 마지막 값만 등록한다.
    func setScheduleTime(_ t: ClockTime) {
        scheduleTime = t
        pendingSchedule?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.applySchedule() }
        pendingSchedule = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    func applySchedule() {
        pendingSchedule?.cancel(); pendingSchedule = nil
        let t = scheduleTime
        // 실패해서 토글을 되돌릴 때도 여기로 다시 들어온다. 이미 그 상태면 할 일이 없다.
        if schedule.current == (scheduleOn ? t : nil) { return }
        let ok = scheduleOn ? schedule.enable(at: t) : schedule.disable()
        message = ok ? nil : "자동 실행 설정을 바꾸지 못했습니다."
        if !ok { scheduleOn = schedule.current != nil }
    }

    // MARK: 창

    @objc func showWindow() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: PanelView(app: self)))
            w.title = options.dryRun ? "검은화면 (dry-run)" : "검은화면"
            w.styleMask = [.titled, .closable]
            w.appearance = NSAppearance(named: .darkAqua)
            w.titlebarAppearsTransparent = true
            w.backgroundColor = NSColor(Look.back)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        if let f = NSWorkspace.shared.frontmostApplication, f != .current { previousApp = f }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// 창을 닫으면 카운트다운은 취소. 잠자기를 막고 있지 않으면 앱도 끝낸다.
    func windowWillClose(_ n: Notification) {
        if pendingSchedule != nil { applySchedule() }
        cancelCountdown()
        if !night.isAwake { DispatchQueue.main.async { NSApp.terminate(nil) } }
    }
}

/// 밤사이 있었던 일. 다음 날 무슨 일이 있었는지 사실로 확인하기 위한 기록.
enum NightLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/검은화면.log")
    static func write(_ s: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = Data("\(f.string(from: Date())) \(s)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }
}
