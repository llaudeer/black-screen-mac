import Foundation

public enum DisplayMode { case sleep, black }
public enum WakeAction: Equatable { case none, checkAgain(after: Double), resleep, stayBlack }

/// 밤 한 번의 상태. UI를 모른다.
///
/// 두 가지가 따로 움직인다.
/// - 잠자기 방지(endsAt): 시간이 다 되거나 사용자가 끝낼 때까지
/// - 덮개(isCovered): 사람이 클릭 등으로 걷을 때까지. 시간이 다 돼도, 화면이 저절로 켜져도 그대로다.
public final class Night {
    public private(set) var endsAt: Date?
    public private(set) var isCovered = false
    public private(set) var mode: DisplayMode = .sleep
    /// 저절로 켜진 화면에 다시 끄기 명령을 보낸 횟수
    public private(set) var resleeps = 0
    public var isAwake: Bool { endsAt != nil }

    public var onChange: () -> Void = {}
    public var showCover: () -> Void = {}
    public var hideCover: () -> Void = {}
    public var log: (String) -> Void = { _ in }

    private let runner: Runner, pid: Int32
    private var stopAwake: (() -> Void)?
    private var generation = 0
    private var postponed = 0
    private var recent: [Date] = []
    private var sleptAt = Date.distantPast
    private var wokeAt: Date?

    public init(runner: Runner, pid: Int32 = getpid()) { self.runner = runner; self.pid = pid }

    /// 잠자기 방지 → 검은 덮개 → 화면 끄기 순서. 방지에 실패하면 화면은 건드리지 않는다.
    @discardableResult
    public func begin(hours: Double, mode: DisplayMode, now: Date = Date()) -> Bool {
        stopKeepingAwake()
        guard keepAwake(hours: hours, black: mode == .black, now: now) else { onChange(); return false }
        self.mode = mode
        resleeps = 0; recent = []; postponed = 0
        log("시작: \(hours)시간, \(mode == .sleep ? "화면 끄기" : "검은 창")")
        cover()
        if mode == .sleep { sleepDisplay(now: now) }
        onChange()
        return true
    }

    /// 사람이 화면을 다시 보려고 할 때. 잠자기 방지는 계속된다.
    public func lift(by reason: String, now: Date = Date()) {
        guard isCovered else { return }
        log("덮개 걷음: \(reason)")
        isCovered = false
        hideCover()
        // 검은 창 모드의 -d(화면 유지)는 더 필요 없다
        if mode == .black, let end = endsAt { _ = keepAwake(hours: Self.left(end, now), black: false, now: now) }
        onChange()
    }

    /// 잠자기 방지를 끝낸다.
    public func stop() {
        guard isAwake else { return }
        stopKeepingAwake()
        log("잠자기 막기 끝냄")
        onChange()
    }

    // MARK: 화면이 켜졌을 때

    /// 처음 확인까지 기다릴 시간. 아무도 안 건드렸으면 거의 바로, 건드렸으면 안내를 읽을 시간을 준다.
    /// 끈 지 10초 안에 켜졌으면 버튼을 누른 손이 마우스나 키보드에 스친 것으로 보고 바로 다시 끈다.
    public func displayWoke(idleSeconds: Double, now: Date = Date()) -> WakeAction {
        guard isCovered, mode == .sleep else { return .none }
        postponed = 0
        wokeAt = now
        log("화면 켜짐: 마지막 입력 \(Int(idleSeconds))초 전")
        return .checkAgain(after: idleSeconds > 10 || now.timeIntervalSince(sleptAt) < 10 ? 3 : 30)
    }

    /// 잠금이 풀렸을 때 사람이 암호를 넣은 것인지. macOS는 암호를 묻기 전 유예 시간(보통 5분) 안에
    /// 화면이 켜지면 스스로 잠금을 푼다(실측 0.3초). 그것을 사람으로 보면 덮개가 걷히고 다시 안 꺼진다.
    public func unlockedByPerson(now: Date = Date()) -> Bool {
        guard mode == .sleep else { return true }
        guard let wokeAt else { return false }
        return now.timeIntervalSince(wokeAt) >= 1.5
    }

    /// 덮개를 안 걷었으면 다시 끈다. 입력 중이면 5초씩, 최대 2분 미룬다.
    /// 10분 안에 5번 되풀이되면 깜빡이지 않게 켜 둔 채 검은 창으로 버틴다.
    /// 잠금 화면은 덮개로 가릴 수 없으므로 잠겨 있으면 계속 끈다.
    public func check(idleSeconds: Double, locked: Bool, now: Date = Date()) -> WakeAction {
        guard isCovered, mode == .sleep else { return .none }
        if idleSeconds < 5 && postponed < 24 { postponed += 1; return .checkAgain(after: 5) }
        recent = recent.filter { now.timeIntervalSince($0) < 600 }
        if recent.count >= 5 && !locked {
            log("화면이 자꾸 켜져 검은 창으로 바꿈")
            switchToBlack(now: now)
            return .stayBlack
        }
        recent.append(now)
        resleeps += 1
        log("다시 끄기 \(resleeps)번째")
        sleepDisplay(now: now)
        onChange()
        return .resleep
    }

    /// 화면 끄기가 안 먹는 환경: 검은 창으로 버틴다.
    public func displayDidNotSleep(now: Date = Date()) {
        guard isCovered, mode == .sleep else { return }
        log("화면이 안 꺼져 검은 창으로 바꿈")
        switchToBlack(now: now)
    }

    // MARK: 내부

    private static func left(_ end: Date, _ now: Date) -> Double { max(end.timeIntervalSince(now), 1) / 3600 }

    private func cover() { if !isCovered { isCovered = true; showCover() } }

    private func switchToBlack(now: Date) {
        mode = .black
        if let end = endsAt { _ = keepAwake(hours: Self.left(end, now), black: true, now: now) }
        onChange()
    }

    private func sleepDisplay(now: Date = Date()) {
        sleptAt = now; wokeAt = nil
        if runner.run(Commands.displaySleep) != 0 { displayDidNotSleep(now: now) }
    }

    private func stopKeepingAwake() {
        generation += 1
        stopAwake?(); stopAwake = nil
        endsAt = nil
    }

    /// 새 것을 띄운 뒤 옛 것을 끝낸다. 그 사이에 맥이 잠들 틈이 없다.
    private func keepAwake(hours: Double, black: Bool, now: Date) -> Bool {
        let mine = generation + 1
        let old = stopAwake
        guard let stop = runner.start(Commands.keepAwake(hours: hours, pid: pid, blackWindow: black), onExit: { [weak self] in
            guard let self, self.generation == mine else { return }
            self.stopAwake = nil; self.endsAt = nil
            self.log("잠자기 막기 시간이 다 됨")
            self.onChange()
        }) else {
            log("caffeinate 실행 실패")
            return false
        }
        generation = mine
        stopAwake = stop
        endsAt = now.addingTimeInterval(hours * 3600)
        old?()
        return true
    }
}
