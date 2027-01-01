import Foundation

public struct ClockTime: Equatable {
    public let hour: Int, minute: Int
    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour; self.minute = minute
    }
    public init?(_ s: String) {
        let p = s.split(separator: ":", omittingEmptySubsequences: false)
        guard p.count == 2, (1...2).contains(p[0].count), p[1].count == 2,
              s.allSatisfy({ $0 == ":" || ("0"..."9").contains($0) }),
              let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        self.init(hour: h, minute: m)
    }
    public var text: String { String(format: "%02d:%02d", hour, minute) }
    var minutes: Int { hour * 60 + minute }

    // 창에서 시각을 고를 때
    public var isPM: Bool { hour >= 12 }
    public var hour12: Int { hour % 12 == 0 ? 12 : hour % 12 }
    public func addingHours(_ n: Int) -> ClockTime { ClockTime(hour: ((hour + n) % 24 + 24) % 24, minute: minute)! }
    /// 5분 단위로 맞춰 올리거나 내린다. 시는 바꾸지 않는다.
    public func steppingMinutes(up: Bool) -> ClockTime {
        let m = up ? (minute / 5 + 1) * 5 : (minute + 4) / 5 * 5 - 5
        return ClockTime(hour: hour, minute: (m + 60) % 60)!
    }
}

/// launchd LaunchAgent로 매일 한 번 앱을 띄운다. plist 파일이 있으면 켜짐, 없으면 꺼짐.
public final class Schedule {
    public static let label = "local.blackscreen.nightly"
    let dir: URL, appPath: String, uid: uid_t, runner: Runner, dryRun: Bool

    public init(dir: URL = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/LaunchAgents"),
                appPath: String, uid: uid_t = getuid(), runner: Runner, dryRun: Bool) {
        self.dir = dir; self.appPath = appPath; self.uid = uid
        self.runner = runner; self.dryRun = dryRun
    }

    public var plistURL: URL { dir.appendingPathComponent(Self.label + ".plist") }

    /// 앱을 직접 띄우지 않고 open을 거친다. 직접 띄우면 앱이 launchd 작업 자체가 되어
    /// 예약을 끄거나 바꾸는 순간(bootout) 앱까지 종료된다.
    public func plist(at t: ClockTime) -> [String: Any] {
        ["Label": Self.label,
         "ProgramArguments": ["/usr/bin/open", "-n", appPath, "--args", "--scheduled"],
         "StartCalendarInterval": ["Hour": t.hour, "Minute": t.minute]]
    }

    private var saved: [String: Any]? {
        guard let d = try? Data(contentsOf: plistURL) else { return nil }
        return try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any]
    }

    /// 켜져 있으면 예약 시각, 꺼져 있으면 nil
    public var current: ClockTime? {
        guard let c = saved?["StartCalendarInterval"] as? [String: Int],
              let h = c["Hour"], let m = c["Minute"] else { return nil }
        return ClockTime(hour: h, minute: m)
    }

    /// 앱을 다른 폴더로 옮긴 뒤인지
    public var pointsElsewhere: Bool {
        guard let a = saved?["ProgramArguments"] as? [String], a.count > 2 else { return false }
        return a[2] != appPath
    }

    @discardableResult
    public func enable(at t: ClockTime) -> Bool {
        if !dryRun {
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try PropertyListSerialization.data(fromPropertyList: plist(at: t), format: .xml, options: 0)
                    .write(to: plistURL, options: .atomic)
            } catch { return false }
        }
        _ = runner.run(Command("/bin/launchctl", ["bootout", "gui/\(uid)/\(Self.label)"])) // 없으면 실패해도 정상
        let ok = runner.run(Command("/bin/launchctl", ["bootstrap", "gui/\(uid)", plistURL.path])) == 0
        if !ok && !dryRun { try? FileManager.default.removeItem(at: plistURL) }
        return ok
    }

    @discardableResult
    public func disable() -> Bool {
        _ = runner.run(Command("/bin/launchctl", ["bootout", "gui/\(uid)/\(Self.label)"]))
        if !dryRun, FileManager.default.fileExists(atPath: plistURL.path) {
            do { try FileManager.default.removeItem(at: plistURL) } catch { return false }
        }
        return true
    }

    /// launchd는 맥이 자느라 놓친 예약을 깨어난 직후 실행한다.
    /// 아침에 갑자기 화면이 꺼지지 않게, 예약 시각에서 30분 넘게 지났으면 건너뛴다.
    public static func isOnTime(now: ClockTime, scheduled: ClockTime, grace: Int = 30) -> Bool {
        let late = (now.minutes - scheduled.minutes + 1440) % 1440
        return late <= grace
    }
}
