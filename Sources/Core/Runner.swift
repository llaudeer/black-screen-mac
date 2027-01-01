import Foundation

public protocol Runner: AnyObject {
    /// 끝날 때까지 기다리고 종료 코드를 돌려준다.
    func run(_ c: Command) -> Int32
    /// 띄워 두고 바로 돌아온다. 반환된 클로저를 부르면 종료한다.
    func start(_ c: Command, onExit: @escaping () -> Void) -> (() -> Void)?
}

public final class RealRunner: Runner {
    public init() {}

    private func process(_ c: Command) -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: c.path)
        p.arguments = c.args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return p
    }

    public func run(_ c: Command) -> Int32 {
        let p = process(c)
        do { try p.run() } catch { return 127 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    public func start(_ c: Command, onExit: @escaping () -> Void) -> (() -> Void)? {
        let p = process(c)
        p.terminationHandler = { _ in DispatchQueue.main.async(execute: onExit) }
        do { try p.run() } catch { return nil }
        return { if p.isRunning { p.terminate() } }
    }
}

/// 아무것도 실행하지 않고 출력만 한다.
public final class DryRunner: Runner {
    public private(set) var log: [Command] = []
    private let output: (String) -> Void
    public init(output: @escaping (String) -> Void = { print($0); fflush(stdout) }) { self.output = output }

    public func run(_ c: Command) -> Int32 {
        log.append(c); output("[dry-run] \(c.line)"); return 0
    }
    public func start(_ c: Command, onExit: @escaping () -> Void) -> (() -> Void)? {
        log.append(c); output("[dry-run] \(c.line)"); return {}
    }
}
