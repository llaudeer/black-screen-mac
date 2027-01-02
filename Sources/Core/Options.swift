import Foundation

public enum ScheduleAction: Equatable { case on(ClockTime), off, status }

public struct Options: Equatable {
    public var dryRun = false
    public var ui = false          // --dry-run과 같이 쓰면 창은 띄우되 명령은 출력만
    public var black = false
    public var now = false         // 메뉴를 건너뛰고 바로 카운트다운
    public var scheduled = false
    public var help = false
    public var hours: Double?
    public var schedule: ScheduleAction?
    public init() {}

    public struct Failure: Error, Equatable { public let message: String }

    public static let usage = """
    사용법: BlackScreen [옵션]
      (옵션 없음)            메인 메뉴를 엽니다. 누르기 전에는 꺼지지 않습니다
      --hours N              잠자기를 막을 시간 (0.5~24, 기본 8)
      --black                바로 5초를 센 뒤 검은 창으로 덮기 (클릭으로 걷기)
      --now                  메뉴를 건너뛰고 바로 5초를 센 뒤 화면 끄기
      --schedule HH:MM       매일 그 시각에 자동 실행
      --schedule off|status  자동 실행 끄기 / 상태 보기
      --dry-run              실행할 명령만 출력
      --dry-run --ui         창을 띄우되 명령은 출력만
    """

    public static func parse(_ args: [String], env: [String: String] = [:]) throws -> Options {
        var o = Options()
        if env["BLACKSCREEN_DRY_RUN"] == "1" { o.dryRun = true }
        var i = 0
        func value(_ flag: String) throws -> String {
            i += 1
            guard i < args.count else { throw Failure(message: "\(flag) 뒤에 값이 필요합니다") }
            return args[i]
        }
        while i < args.count {
            switch args[i] {
            case "--dry-run": o.dryRun = true
            case "--ui": o.ui = true
            case "--black": o.black = true
            case "--now": o.now = true
            case "--scheduled": o.scheduled = true
            case "-h", "--help": o.help = true
            case "--hours":
                let v = try value("--hours")
                guard let h = Double(v), Hours.isValid(h) else {
                    throw Failure(message: "--hours는 0.5~24 사이여야 합니다: \(v)")
                }
                o.hours = h
            case "--schedule":
                let v = try value("--schedule")
                if v == "off" { o.schedule = .off }
                else if v == "status" { o.schedule = .status }
                else if let t = ClockTime(v) { o.schedule = .on(t) }
                else { throw Failure(message: "--schedule은 HH:MM, off, status 중 하나여야 합니다: \(v)") }
            default:
                throw Failure(message: "모르는 옵션입니다: \(args[i])")
            }
            i += 1
        }
        return o
    }
}
