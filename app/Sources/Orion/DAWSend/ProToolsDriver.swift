import Foundation

struct ProToolsDriver: DAWDriver {
    let daw = DAW.proTools
    var port: UInt16 = PTSLClient.port

    func send(_ p: SendPayload) throws -> String {
        try AXDAWDriver.sendAX(.proTools, p, readBack: { try? sessionTempo() })
    }

    static let clipRenameMinimum = (major: 2023, minor: 3)

    func selectionAudio() throws -> [URL] {
        let c = try connect()
        return try exportSelection(c, to: try ProToolsDriver.makeExportFolder(), duplicates: "RDNBy_AutoRenaming")
    }

    func nameClips(read: (URL) -> FileReading) throws -> ClipRename.Report {
        let c = try connect()
        try requireClipRename(c)
        let dir = try ProToolsDriver.makeExportFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = try exportSelection(c, to: dir, duplicates: "RDNBy_ReplacingWithNewFiles")
        let clips = clipNames(c)
        return ClipRename.run(files: files, clips: clips, read: read) { clip, new in
            do { try c.call(.renameTargetClip, ProToolsDriver.renameBody(clip: clip, to: new)) }
            catch let PTSLClient.Failure.failed(_, e) { throw DAWError(PTSLClient.errorText(e)) }
        }
    }

    private func clipNames(_ c: PTSLClient) -> [String] {
        var names: [String] = []
        while true {
            guard let page = try? c.call(.getClipList, ["pagination_request": ["limit": 500, "offset": names.count]]),
                  let list = page["clip_list"] as? [[String: Any]], !list.isEmpty else { return names }
            names += list.map { $0["clip_root_name"] as? String ?? "" }
            let total = (page["pagination_response"] as? [String: Any])?["total"] as? Int ?? 0
            if names.count >= total { return names }
        }
    }

    static func renameBody(clip: String, to new: String) -> [String: Any] {
        ["clip_name": clip, "new_name": new, "rename_file": false]
    }

    static func versionRefusal(major: Int, minor: Int) -> String? {
        let need = clipRenameMinimum
        guard (major, minor) < (need.major, need.minor) else { return nil }
        return "Name Clips needs Pro Tools \(need.major).\(need.minor) or newer. This Pro Tools speaks PTSL \(major).\(minor)."
    }

    private func requireClipRename(_ c: PTSLClient) throws {
        let v: [String: Any]
        do { v = try c.call(.getPTSLVersion) }
        catch PTSLClient.Failure.failed {
            let need = ProToolsDriver.clipRenameMinimum
            throw DAWError("Name Clips needs Pro Tools \(need.major).\(need.minor) or newer. This Pro Tools did not answer the version question.")
        }
        guard let major = v["version"] as? Int, let minor = v["version_minor"] as? Int else {
            throw DAWError("Pro Tools did not say which PTSL version it speaks.")
        }
        if let why = ProToolsDriver.versionRefusal(major: major, minor: minor) { throw DAWError(why) }
    }

    private static func makeExportFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BeatKey-PT-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func exportSelection(_ c: PTSLClient, to dir: URL, duplicates: String) throws -> [URL] {
        do {
            try c.call(.exportClipsAsFiles, ProToolsDriver.exportBody(dir, duplicates: duplicates))
        } catch let PTSLClient.Failure.failed(_, e) {
            throw DAWError("Select a clip in the Pro Tools Edit window first (\(PTSLClient.errorText(e))).")
        }
        let files = ProToolsDriver.audioFiles(in: dir)
        guard !files.isEmpty else { throw DAWError("Pro Tools exported nothing. Select an audio clip (not MIDI) and try again.") }
        return files
    }

    static func exportBody(_ dir: URL, duplicates: String = "RDNBy_AutoRenaming") -> [String: Any] {
        ["file_path": dir.path.hasSuffix("/") ? dir.path : dir.path + "/",
         "format": "EFormat_Interleaved", "file_type": "EFType_WAV", "bit_depth": "BDepth_24",
         "duplicate_names": duplicates, "enforce_avid_compatibility": false]
    }

    static func audioFiles(in dir: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return items.filter { ["wav", "aif", "aiff"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The tempo at the session start: the length of beat 1 in samples (GetTimeAsType) against
    /// the sample rate. Assumes a quarter-note beat, as the MIDI tempo does.
    func sessionTempo() throws -> Double {
        let c = try connect()
        func samples(_ bb: String) throws -> Double {
            let r = try c.call(.getTimeAsType, ["location": ["location": bb, "time_type": "TLType_BarsBeats"], "time_type": "TLType_Samples"])
            guard let loc = (r["converted_location"] as? [String: Any])?["location"] as? String, let v = Double(loc) else {
                throw DAWError("Pro Tools gave no time for \(bb).")
            }
            return v
        }
        let beat = try samples("1|2|000") - samples("1|1|000")
        let sr = try sampleRate(c)
        guard beat > 0 else { throw DAWError("Pro Tools gave a zero-length beat.") }
        return ProToolsDriver.bpm(beatSamples: beat, sampleRate: sr)
    }

    static func bpm(beatSamples: Double, sampleRate: Double) -> Double { 60 * sampleRate / beatSamples }

    private func sampleRate(_ c: PTSLClient) throws -> Double {
        let r = try c.call(.getSessionSampleRate)
        guard let s = r["sample_rate"] as? String, let v = ProToolsDriver.parseRate(s) else { throw DAWError("Pro Tools gave no sample rate.") }
        return v
    }

    /// "SR_48000" -> 48000.
    static func parseRate(_ s: String) -> Double? { Double(s.replacingOccurrences(of: "SR_", with: "")) }

    private func connect() throws -> PTSLClient {
        let c = try PTSLClient(port: port)
        try c.register()
        return c
    }
}
