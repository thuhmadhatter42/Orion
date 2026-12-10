import AppKit

final class ChordPaste {
    static let vKey: CGKeyCode = 9
    static let passMark: Int64 = 0x4265_4B79

    private struct Armed {
        let chord: ClipChord
        let change: Int
        let onPaste: (ClipChord, pid_t) -> Void
    }

    private let lock = NSLock()
    private var armed: Armed?
    private var tap: CFMachPort?

    func arm(_ chord: ClipChord, change: Int, onPaste: @escaping (ClipChord, pid_t) -> Void) {
        lock.lock()
        armed = Armed(chord: chord, change: change, onPaste: onPaste)
        lock.unlock()
        listen()
    }

    static func isPaste(key: Int64, flags: CGEventFlags, mark: Int64) -> Bool {
        let held = flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        return key == Int64(vKey) && held == .maskCommand && mark != passMark
    }

    static func isCopy(key: Int64, flags: CGEventFlags) -> Bool {
        let held = flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        return (key == 8 || key == 7) && held == .maskCommand
    }

    static func passOn() {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: vKey, keyDown: down) else { continue }
            e.flags = .maskCommand
            e.setIntegerValueField(.eventSourceUserData, value: passMark)
            e.post(tap: .cghidEventTap)
        }
    }

    private func listen() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
            return
        }
        guard SystemPermissions.isGranted(.accessibility) else { return }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
                                callback: { _, type, event, info in
                                    guard let info else { return Unmanaged.passUnretained(event) }
                                    let me = Unmanaged<ChordPaste>.fromOpaque(info).takeUnretainedValue()
                                    return me.takes(type, event) ? nil : Unmanaged.passUnretained(event)
                                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { AppLog.log("chord in: paste listener could not start"); return }
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
            CFRunLoopRun()
        }
        thread.name = "beatkey.chord-paste"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func takes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyDown, ChordPaste.isCopy(key: key, flags: event.flags) {
            if frontWriterPid() != nil { disarm() }
            return false
        }
        guard type == .keyDown,
              ChordPaste.isPaste(key: key, flags: event.flags,
                                 mark: event.getIntegerValueField(.eventSourceUserData)) else { return false }
        lock.lock()
        let now = armed
        lock.unlock()
        guard let now, NSPasteboard.general.changeCount == now.change else {
            if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            return false
        }
        guard let pid = frontWriterPid() else { return false }
        now.onPaste(now.chord, pid)
        return true
    }

    private func frontWriterPid() -> pid_t? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, ClipWriters.writer(pid: pid)?.takesPaste == true else { return nil }
        return pid
    }

    private func disarm() {
        lock.lock()
        armed = nil
        lock.unlock()
    }
}
