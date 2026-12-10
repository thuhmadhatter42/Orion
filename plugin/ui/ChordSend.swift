import AppKit

enum ChordSend {
    static func post(_ message: PluginChord.Message, token: UInt64, env: AppHandoff.Env = .live) {
        guard !env.sandboxed(), env.appRunning() else {
            FaceLog.line(token, "chord \(message.move.rawValue): \(env.sandboxed() ? "sandboxed host" : "the Beat Key app is not open"), so MIDI only")
            return
        }
        env.post(PluginChord.name, message.userInfo)
    }

    static func windowUnderMouse() -> [Double] {
        let at = NSEvent.mouseLocation
        guard let w = NSApp.window(withWindowNumber: NSWindow.windowNumber(at: at, belowWindowWithWindowNumber: 0)),
              let top = NSScreen.screens.first?.frame.maxY else { return [] }
        return [w.frame.minX, top - w.frame.maxY, w.frame.width, w.frame.height].map(Double.init)
    }
}
