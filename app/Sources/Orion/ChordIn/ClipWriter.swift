import AppKit

struct ClipChord: Equatable {
    let notes: [Int]
    let bars: Int
}

protocol ClipWriter {
    var daw: DAW { get }
    func editorContains(_ point: CGPoint, in app: AXNode) -> Bool
    func editorHasFocus(in app: AXNode) -> Bool
    func settleTrackDrop(in app: AXNode, pid: pid_t)
    func write(_ chord: ClipChord, at drop: CGPoint?, app: AXNode, pid: pid_t) throws
}

enum ClipWriters {
    static let all: [ClipWriter] = [LogicClipWriter.shared, LiveClipWriter.shared]

    static func writer(pid: pid_t?) -> ClipWriter? {
        guard let pid, let app = NSRunningApplication(processIdentifier: pid),
              let daw = DAW.from(bundleID: app.bundleIdentifier, name: app.localizedName) else { return nil }
        return all.first { $0.daw == daw }
    }
}
