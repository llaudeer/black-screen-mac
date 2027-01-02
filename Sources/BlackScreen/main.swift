import AppKit
import Core

func fail(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(2) }

let options: Options
do {
    options = try Options.parse(Array(CommandLine.arguments.dropFirst()), env: ProcessInfo.processInfo.environment)
} catch let e as Options.Failure {
    fail(e.message + "\n\n" + Options.usage)
}
if options.help { print(Options.usage); exit(0) }

let runner: Runner = options.dryRun ? DryRunner() : RealRunner()
let schedule = Schedule(appPath: Bundle.main.bundlePath, runner: runner, dryRun: options.dryRun)

if let action = options.schedule {
    switch action {
    case .status:
        print(schedule.current.map { "자동 실행: 켜짐 (매일 \($0.text))" } ?? "자동 실행: 꺼짐")
    case .on(let t):
        guard Bundle.main.bundlePath.hasSuffix(".app") else { fail("예약은 검은화면.app 안의 실행 파일로만 켤 수 있습니다") }
        guard schedule.enable(at: t) else { fail("자동 실행을 켜지 못했습니다") }
        print(options.dryRun ? "[dry-run] 매일 \(t.text) 예약 (실제로 등록하지 않음)" : "자동 실행: 켜짐 (매일 \(t.text))")
    case .off:
        guard schedule.disable() else { fail("자동 실행을 끄지 못했습니다") }
        print(options.dryRun ? "[dry-run] 예약 해제 (실제로 바꾸지 않음)" : "자동 실행: 꺼짐")
    }
    exit(0)
}

if options.dryRun && !options.ui {
    let night = Night(runner: runner)
    night.showCover = { print("[dry-run] 검은 덮개 표시 (#000, 커서 숨김, 클릭으로 걷기, 실제 모니터만)") }
    night.begin(hours: options.hours ?? App.savedHours, mode: options.black ? .black : .sleep)
    print("[dry-run] 끝. 위 명령은 하나도 실행하지 않았습니다.")
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = App(options: options, runner: runner, schedule: schedule)
app.delegate = delegate
app.run()
