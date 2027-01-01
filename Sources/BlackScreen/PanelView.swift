import SwiftUI
import Core

/// 밤에 보는 창이라 시스템 설정과 상관없이 늘 어둡게. 강조색은 달빛 하나만 쓴다.
enum Look {
    static let back = Color(red: 0.067, green: 0.071, blue: 0.086)
    static let card = Color.white.opacity(0.055)
    static let line = Color.white.opacity(0.09)
    static let text = Color.white.opacity(0.92)
    static let soft = Color.white.opacity(0.62)
    static let moon = Color(red: 0.96, green: 0.84, blue: 0.60)
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.04)
}

struct PanelView: View {
    @ObservedObject var app: App

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let c = app.countdown { counting(c) }
            else if let end = app.endsAt { running(until: end) }
            else { idle }
            if let m = app.message {
                Label(m, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 22)
        .frame(width: 420)
        .fixedSize()
        .foregroundStyle(Look.text)
        .background(Look.back)
        .environment(\.colorScheme, .dark)
    }

    // MARK: 대기

    private var idle: some View {
        Group {
            heading("모니터만 끄고,\n컴퓨터는 계속 돌립니다",
                    "누르기 전에는 꺼지지 않습니다.")
            VStack(spacing: 10) {
                Choice(icon: "moon.fill", title: "화면 끄기",
                       detail: "5초 뒤 모니터를 끕니다. 잘 때는 이걸 누르세요.") {
                    app.startCountdown(.sleep, seconds: 5)
                }.keyboardShortcut(.defaultAction)
                Choice(icon: "display", title: "검은 창으로 덮기",
                       detail: "모니터는 켜 둔 채 까맣게만 가립니다.\n화면 끄기가 안 될 때 쓰세요.") {
                    app.startCountdown(.black, seconds: 5)
                }
            }
            settings
            wakeHelp
        }
    }

    private var settings: some View {
        VStack(spacing: 10) {
            Row(title: "컴퓨터를 깨워 둘 시간", detail: "이 시간 동안 잠들지 않아\n하던 일이 계속됩니다.") {
                HStack(spacing: 8) {
                    round("minus", "30분 줄이기", app.hours > Hours.range.lowerBound) { app.hours -= 0.5 }
                    Text("\(app.hours.formatted())시간").font(.body.weight(.semibold)).monospacedDigit().frame(width: 58)
                    round("plus", "30분 늘리기", app.hours < Hours.range.upperBound) { app.hours += 0.5 }
                }
            } below: {}
            Row(title: "매일 자동으로 끄기", detail: "정한 시각에 창이 뜨고, 1분 안에\n취소하지 않으면 꺼집니다.") {
                Toggle("매일 자동으로 끄기", isOn: $app.scheduleOn)
                    .labelsHidden().toggleStyle(.switch)
                    .onChange(of: app.scheduleOn) { _ in app.applySchedule() }
            } below: {
                if app.scheduleOn { TimePick(time: app.scheduleTime, set: app.setScheduleTime) }
            }
        }
    }

    // MARK: 카운트다운

    private func counting(_ c: Int) -> some View {
        VStack(spacing: 20) {
            ZStack {
                Circle().stroke(Look.line, lineWidth: 6)
                Circle().trim(from: 0, to: CGFloat(c) / CGFloat(max(app.countdownTotal, 1)))
                    .stroke(Look.moon, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(c)").font(.system(size: 52, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 132, height: 132)
            VStack(spacing: 6) {
                Text(app.pendingMode == .sleep ? "곧 화면이 꺼집니다" : "곧 검은 창으로 덮습니다").font(.title2.bold())
                Text("컴퓨터는 \(app.hours.formatted())시간 동안 계속 돌아갑니다").foregroundStyle(Look.soft)
            }
            wakeHelp
            Button { app.cancelCountdown() } label: {
                Text("취소").font(.body.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Look.card, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Look.line))
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press()).keyboardShortcut(.cancelAction)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
    }

    // MARK: 깨워 두는 중

    private func running(until end: Date) -> some View {
        Group {
            heading("\(end.formatted(date: .omitted, time: .shortened))까지\n컴퓨터를 깨워 둡니다",
                    app.resleeps > 0 ? "저절로 켜진 화면에 끄기 명령을 \(app.resleeps)번 다시 보냈습니다." : "지금 하던 일은 그대로 돌아가고 있습니다.")
            VStack(spacing: 10) {
                Choice(icon: "moon.fill", title: "화면 다시 끄기",
                       detail: "지금부터 \(app.hours.formatted())시간을 새로 셉니다.") {
                    app.startCountdown(.sleep, seconds: 5)
                }.keyboardShortcut(.defaultAction)
                Choice(icon: "stop.fill", title: "잠자기 막기 끝내기",
                       detail: "컴퓨터가 평소 설정대로 잠들 수 있습니다.\n밤새 돌리던 일이 끝났을 때 누르세요.") { app.stop() }
            }
            wakeHelp
        }
    }

    // MARK: 조각

    private func heading(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 26, weight: .bold)).lineSpacing(2)
            if let detail { Text(detail).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var wakeHelp: some View {
        HStack(spacing: 6) {
            Text("다시 켤 때는 마우스를 움직이고")
            Text("esc").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Look.text)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Look.card, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.2)))
        }
        .font(.callout).foregroundStyle(Look.soft)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

}

private func round(_ icon: String, _ label: String, _ enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: icon).font(.system(size: 11, weight: .bold)).frame(width: 28, height: 28)
            .background(.primary.opacity(0.12), in: Circle()).contentShape(Circle())
    }
    .buttonStyle(Press()).disabled(!enabled).opacity(enabled ? 1 : 0.35).accessibilityLabel(label)
}

/// 오전·오후는 알약 모양으로 고르고, 시와 분은 −/＋로 맞춘다. 분은 5분 단위.
private struct TimePick: View {
    let time: ClockTime, set: (ClockTime) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) { half("오전", false); half("오후", true) }
                .padding(3).background(.primary.opacity(0.12), in: Capsule())
            Spacer(minLength: 6)
            stepper("\(time.hour12)시", "한 시간", { set(time.addingHours(-1)) }, { set(time.addingHours(1)) })
            Spacer(minLength: 6)
            stepper(String(format: "%02d분", time.minute), "5분",
                    { set(time.steppingMinutes(up: false)) }, { set(time.steppingMinutes(up: true)) })
        }
    }

    private func half(_ name: String, _ pm: Bool) -> some View {
        let on = time.isPM == pm, yellow = scheme == .light
        return Button { if !on { set(time.addingHours(12)) } } label: {
            Text(name).font(.callout.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 5)
                .foregroundStyle(on ? (yellow ? Look.moon : Look.ink) : (yellow ? Look.ink : Look.text))
                .background(on ? (yellow ? Look.ink : Look.moon) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stepper(_ value: String, _ unit: String, _ down: @escaping () -> Void, _ up: @escaping () -> Void) -> some View {
        HStack(spacing: 2) {
            round("minus", "\(unit) 줄이기", true, down)
            Text(value).font(.body.weight(.semibold)).monospacedDigit().frame(width: 42)
            round("plus", "\(unit) 늘리기", true, up)
        }
    }
}

/// 이름과 설명이 함께 있는 큰 버튼. 평소엔 모두 어둡고, 마우스를 올린 칸만 달빛 색이 된다.
private struct Choice: View {
    let icon: String, title: String, detail: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 16, weight: .semibold))
                    Text(detail).font(.callout).opacity(hover ? 0.78 : 0.68)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .foregroundStyle(hover ? Look.ink : Look.text)
            .background(hover ? Look.moon : Look.card, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(Press())
        .onHover { hover = $0 }
    }
}

private struct Row<Control: View, Below: View>: View {
    let title: String, detail: String
    @ViewBuilder let control: Control
    @ViewBuilder let below: Below
    @State private var hover = false

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(.medium))
                    Text(detail).font(.callout).opacity(hover ? 0.78 : 0.68).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                control
            }
            below
        }
        .tint(hover ? Look.ink : Look.moon)
        .padding(16)
        .foregroundStyle(hover ? Look.ink : Look.text)
        .background(hover ? Look.moon : Look.card, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .environment(\.colorScheme, hover ? .light : .dark) // 노란 바탕 위에서도 스위치와 버튼이 보이게
        .onHover { hover = $0 }
    }
}

private struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}
