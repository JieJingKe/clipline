import AppKit
import Carbon.HIToolbox

/// 全局热键，对应原版 `RegisterHotKey`。
///
/// 用 Carbon 的 `RegisterEventHotKey`：它是 macOS 上唯一**不需要辅助功能授权**、
/// 也不依赖本应用处于前台的全局热键通道。快捷键沿用原版：
/// ⌃⌥T 展开/收起、⌃⌥L 开关下拉绳、⌃⌥⇧Q 退出。
final class HotKeyCenter {
    static var shared: HotKeyCenter?

    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]

    private let signature: OSType = 0x434C4950 // "CLIP"

    var onToggle: (() -> Void)?
    var onToggleCord: (() -> Void)?
    var onQuit: (() -> Void)?

    func register() {
        HotKeyCenter.shared = self

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            cliplineHotKeyHandler,
            1,
            &spec,
            nil,
            &handlerRef
        )
        Log.write("hotkey handler installed status=\(installStatus)")

        add(id: 1, key: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey), label: "Ctrl+Alt+T") { [weak self] in
            self?.onToggle?()
        }
        add(id: 2, key: UInt32(kVK_ANSI_L), modifiers: UInt32(controlKey | optionKey), label: "Ctrl+Alt+L") { [weak self] in
            self?.onToggleCord?()
        }
        add(id: 3, key: UInt32(kVK_ANSI_Q), modifiers: UInt32(controlKey | optionKey | shiftKey), label: "Ctrl+Alt+Shift+Q") { [weak self] in
            self?.onQuit?()
        }
    }

    private func add(id: UInt32, key: UInt32, modifiers: UInt32, label: String, action: @escaping () -> Void) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(key, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
            actions[id] = action
            Log.write("hotkey \(label) registered")
        } else {
            Log.write("hotkey \(label) registration FAILED status=\(status)")
        }
    }

    func handle(id: UInt32) {
        guard let action = actions[id] else { return }
        Log.write("hotkey fired id=\(id)")
        action()
    }

    func unregister() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        Log.write("hotkeys unregistered")
    }

    deinit {
        unregister()
    }
}

/// Carbon 的 C 回调不能捕获上下文，只能走一个全局函数再转回主线程。
private func cliplineHotKeyHandler(
    _ callRef: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }

    DispatchQueue.main.async {
        HotKeyCenter.shared?.handle(id: hotKeyID.id)
    }
    return noErr
}
