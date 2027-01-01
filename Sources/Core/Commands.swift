import Foundation

/// 실행할 명령 한 줄. 만드는 것과 실행하는 것을 분리해서 테스트가 실제 명령을 부를 일이 없게 한다.
public struct Command: Equatable {
    public let path: String
    public let args: [String]
    public init(_ path: String, _ args: [String]) { self.path = path; self.args = args }

    public var line: String {
        ([path] + args).map { $0.contains(" ") ? "'\($0)'" : $0 }.joined(separator: " ")
    }
}

public enum Commands {
    public static let displaySleep = Command("/usr/bin/pmset", ["displaysleepnow"])

    /// pid에 묶어 두므로 앱이 죽으면 caffeinate도 같이 끝난다.
    /// 검은 창 모드에서는 화면보호기가 켜지지 않도록 -d를 더한다.
    public static func keepAwake(hours: Double, pid: Int32, blackWindow: Bool = false) -> Command {
        Command("/usr/bin/caffeinate",
                [blackWindow ? "-di" : "-i", "-t", String(Int(hours * 3600)), "-w", String(pid)])
    }
}

public enum Hours {
    public static let standard = 8.0
    public static let range = 0.5...24.0
    public static func isValid(_ h: Double) -> Bool { range.contains(h) }
}
