import Foundation

enum ClipRename {
    static let maxNameLength = 255

    struct Renamed: Equatable { let old: String; let new: String }
    struct Skipped: Equatable { let clip: String; let reason: String }

    struct Report: Equatable {
        var total = 0
        var renamed: [Renamed] = []
        var unchanged: [String] = []
        var left: [Skipped] = []
        var failed: [Skipped] = []
        var stop: String? = nil

        var line: String {
            if let stop { return stop }
            var parts = ["Named \(renamed.count) of \(total) clip\(total == 1 ? "" : "s")."]
            if !unchanged.isEmpty { parts.append("Already had this name: \(unchanged.joined(separator: ", ")).") }
            if !left.isEmpty { parts.append("Left alone, no confident reading: " + left.map { "\($0.clip) (\($0.reason))" }.joined(separator: ", ") + ".") }
            if !failed.isEmpty { parts.append("Pro Tools did not rename: " + failed.map { "\($0.clip) (\($0.reason))" }.joined(separator: ", ") + ".") }
            return parts.joined(separator: " ")
        }
    }

    static func newName(clip: String, item: RenameItem) -> Swift.Result<String, ClipRefusal> {
        let stem = FileTag.untagged(clip)
        guard !stem.trimmingCharacters(in: .whitespaces).isEmpty else { return .failure(ClipRefusal("the clip name is only a tag")) }
        let name = FileTag.name(stem: stem, ext: "", bpm: item.bpm, keys: item.keys)
        guard name.count <= maxNameLength else { return .failure(ClipRefusal("the new name would be longer than \(maxNameLength) characters")) }
        return .success(name)
    }

    static func fileName(_ clip: String) -> String {
        String(clip.map { "/\\:*?\"<>|".contains($0) ? "_" : $0 })
    }

    static func clipName(file: String, clips: [String]) -> Swift.Result<String, ClipRefusal> {
        let matches = Set(clips.filter { fileName($0) == file })
        if matches.count > 1 { return .failure(ClipRefusal("two clips in this session have names that differ only by punctuation")) }
        return .success(matches.first ?? file)
    }

    static func run(files: [URL], clips: [String] = [], read: (URL) -> FileReading, rename: (String, String) throws -> Void) -> Report {
        var report = Report(total: files.count)
        for file in files {
            let clip: String
            switch clipName(file: file.deletingPathExtension().lastPathComponent, clips: clips) {
            case .success(let name): clip = name
            case .failure(let why):
                report.failed.append(Skipped(clip: file.deletingPathExtension().lastPathComponent, reason: why.message))
                continue
            }
            switch read(file) {
            case .incomplete(let why):
                AppLog.log("name clips: stopped, the analyzer is not installed properly")
                return Report(total: files.count, stop: why)
            case .reading(let r):
                guard let item = RenameItem.make(r, choice: nil, retag: true) else {
                    report.left.append(Skipped(clip: clip, reason: whyUnread(r)))
                    continue
                }
                switch newName(clip: clip, item: item) {
                case .failure(let why):
                    report.failed.append(Skipped(clip: clip, reason: why.message))
                case .success(let new) where new == clip:
                    report.unchanged.append(clip)
                case .success(let new):
                    do {
                        try rename(clip, new)
                        report.renamed.append(Renamed(old: clip, new: new))
                    } catch {
                        report.failed.append(Skipped(clip: clip, reason: "\(error)"))
                    }
                }
            }
        }
        AppLog.log("name clips: \(report.renamed.count) renamed, \(report.unchanged.count) already named, \(report.left.count) left alone, \(report.failed.count) failed of \(report.total)")
        for f in report.failed { AppLog.log("ERROR name clips: a clip was not renamed: \(f.reason)") }
        return report
    }

    private static func whyUnread(_ r: Result) -> String {
        if r.readError == "permission" { return "macOS would not let Beat Key read it" }
        if r.readError != nil { return "could not be read" }
        if r.bpm == nil { return "no tempo found, the clip may be too short" }
        return "no key found"
    }
}

struct ClipRefusal: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}
