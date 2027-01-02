import AppKit

/// 순수 #000 전체화면 덮개. 평소에는 아무것도 그리지 않는다.
/// 마우스를 움직이거나 다른 키를 누르면 어두운 안내가 8초 보인다.
/// 안내가 보이는 동안 클릭하면 걷는다. Esc도 되지만 안내하지 않는다.
/// 잠금 화면에서 Esc는 "화면 다시 끄기"라서, Esc를 누르라고 하면 켜지던 화면이 도로 꺼진다.
public final class CoverWindow: NSWindow {
    public var onLift: (String) -> Void = { _ in }
    /// 안내가 새로 뜰 때. 바로 이어질 클릭이나 Esc를 받도록 포커스를 가져오는 데 쓴다.
    public var onHint: () -> Void = {}
    public let hint = NSTextField(labelWithString: "")

    public init(frame: NSRect, hint text: String) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        backgroundColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        isOpaque = true
        hasShadow = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let v = CoverView(frame: NSRect(origin: .zero, size: frame.size))
        contentView = v
        hint.stringValue = text
        hint.font = .systemFont(ofSize: 17)
        hint.textColor = NSColor(white: 0.36, alpha: 1)
        hint.alignment = .center
        hint.maximumNumberOfLines = 0
        hint.isHidden = true
        hint.sizeToFit()
        hint.setFrameOrigin(NSPoint(x: (frame.width - hint.frame.width) / 2, y: (frame.height - hint.frame.height) / 2))
        v.addSubview(hint)
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }
    public override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r } // 메뉴바 위까지 덮는다
    public override func keyDown(with e: NSEvent) { e.keyCode == 53 ? onLift("Esc") : showHint() }
    public override func cancelOperation(_ sender: Any?) { onLift("Esc") }

    func clicked() { hint.isHidden ? showHint() : onLift("클릭") }

    func showHint() {
        if hint.isHidden { hint.isHidden = false; onHint() }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideHint), object: nil)
        perform(#selector(hideHint), with: nil, afterDelay: 8)
    }
    @objc func hideHint() { hint.isHidden = true }
}

final class CoverView: NSView {
    private static let noCursor = NSCursor(image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)
    private var cover: CoverWindow? { window as? CoverWindow }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? { self }
    override func resetCursorRects() { addCursorRect(bounds, cursor: Self.noCursor) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { cover?.showHint() }
    override func mouseDown(with e: NSEvent) { cover?.clicked() }
}

public enum Displays {
    private static let info: (@convention(c) (UInt32) -> Unmanaged<CFDictionary>?)? = {
        guard let h = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW),
              let s = dlsym(h, "CoreDisplay_DisplayCreateInfoDictionary") else { return nil }
        return unsafeBitCast(s, to: (@convention(c) (UInt32) -> Unmanaged<CFDictionary>?).self)
    }()

    /// 원격 작업용 가상 화면인지. 공개 API가 없어 CoreDisplay에 묻고, 답을 못 얻으면 실제 모니터로 본다.
    public static func isVirtual(_ id: UInt32) -> Bool {
        let d = info?(id)?.takeRetainedValue() as? [String: Any]
        return (d?["kCGDisplayIsVirtualDevice"] as? NSNumber)?.boolValue ?? false
    }

    /// 덮을 화면. 빛이 나는 실제 모니터만 덮고 가상 화면은 그대로 둔다.
    public static func toCover(_ ids: [UInt32], isVirtual: (UInt32) -> Bool = Displays.isVirtual) -> [UInt32] {
        ids.filter { !isVirtual($0) }
    }

    /// 아직 켜져 있는 실제 모니터가 있는지. 꺼질 때 연결까지 끊기는 모니터는 macOS가
    /// 임시 가상 화면으로 바꿔 놓으므로, 주 화면만 보면 "안 꺼졌다"고 오해한다.
    public static func anyLit(_ ids: [UInt32], isVirtual: (UInt32) -> Bool = Displays.isVirtual,
                              isAsleep: (UInt32) -> Bool = { CGDisplayIsAsleep($0) != 0 }) -> Bool {
        toCover(ids, isVirtual: isVirtual).contains { !isAsleep($0) }
    }

    public static var online: [UInt32] {
        var ids = [UInt32](repeating: 0, count: 16), n: UInt32 = 0
        return CGGetOnlineDisplayList(16, &ids, &n) == .success ? Array(ids.prefix(Int(n))) : []
    }
}
