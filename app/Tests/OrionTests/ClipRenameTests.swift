import XCTest
@testable import Orion

final class FakePTSL {
    struct Request: Equatable { let command: Int; let body: String }
    private(set) var requests: [Request] = []
    private let lock = NSLock()
    private let listener: Int32
    private let handler: (Int, String) -> (status: Int, body: String, error: String)

    init(port: UInt16, handler: @escaping (Int, String) -> (status: Int, body: String, error: String)) {
        self.handler = handler
        listener = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        var yes: Int32 = 1
        setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var a = UDP.loopback(port)
        _ = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(listener, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        listen(listener, 4)
        Thread.detachNewThread { [self] in serve() }
    }

    var seen: [Request] { lock.lock(); defer { lock.unlock() }; return requests }
    func stop() { close(listener) }

    private func serve() {
        while true {
            let fd = accept(listener, nil, nil)
            if fd < 0 { return }
            connection(fd)
            close(fd)
        }
    }

    private func connection(_ fd: Int32) {
        var buf = Data()
        func fill() -> Bool {
            var c = [UInt8](repeating: 0, count: 4096)
            let n = recv(fd, &c, c.count, 0)
            if n <= 0 { return false }
            buf += c[0..<n]; return true
        }
        func put(_ d: Data) { _ = d.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) } }
        while buf.count < 24 { guard fill() else { return } }
        buf.removeFirst(24)
        put(H2.frame(4, Data()))
        var body = Data()
        while true {
            guard let (f, used) = H2.parse(buf) else { guard fill() else { return }; continue }
            buf.removeFirst(used)
            guard f.type == 0 else { continue }
            body += f.payload
            guard f.flags & H2.endStream != 0 else { continue }
            let msg = H2.unwrapGRPC(body)!; body = Data()
            var command = 0, json = ""
            for (n, v) in PTSLProto.fields(msg)! {
                if n == 1, case .bytes(let h) = v { for (hn, hv) in PTSLProto.fields(h)! { if hn == 2, case .varint(let c) = hv { command = Int(c) } } }
                if n == 2, case .bytes(let b) = v { json = String(decoding: b, as: UTF8.self) }
            }
            lock.lock(); requests.append(Request(command: command, body: json)); lock.unlock()
            let r = handler(command, json)
            var resp = PTSLProto.bytesField(1, PTSLProto.varintField(3, UInt64(r.status)))
            if !r.body.isEmpty { resp += PTSLProto.bytesField(2, Data(r.body.utf8)) }
            if !r.error.isEmpty { resp += PTSLProto.bytesField(3, Data(r.error.utf8)) }
            put(H2.frame(1, flags: H2.endHeaders, stream: f.stream, Data(H2.literal(":status", "200"))))
            put(H2.frame(0, stream: f.stream, H2.grpcMessage(resp)))
            put(H2.frame(1, flags: H2.endHeaders | H2.endStream, stream: f.stream, Data(H2.literal("grpc-status", "0"))))
        }
    }
}

final class ClipRenameTests: XCTestCase {
    private func item(_ bpm: String = "142.0", _ keys: [String] = ["Cm", "Eb", "Gm"]) -> RenameItem {
        RenameItem(file: URL(fileURLWithPath: "/tmp/x.wav"), bpm: bpm, keys: keys)
    }

    private func reading(_ file: URL, bpm: String? = "142.0", keys: [(String, Int)] = [("Cm", 80), ("Eb", 10), ("Gm", 5)], readError: String? = nil) -> FileReading {
        .reading(Result(file: file, name: file.lastPathComponent, bpm: bpm, keys: keys, readError: readError))
    }

    func testUntaggedStripsBeatKeysOwnTagOnly() {
        XCTAssertEqual(FileTag.untagged("Beat (142.0 BPM Cm Eb Gm)"), "Beat")
        XCTAssertEqual(FileTag.untagged("Beat"), "Beat")
        XCTAssertEqual(FileTag.untagged("Beat 140 BPM Cm"), "Beat 140 BPM Cm")
        XCTAssertEqual(FileTag.untagged("(142.0 BPM Cm)"), "")
    }

    func testNameUsesTheFileTagFormatter() {
        XCTAssertEqual(ClipRename.newName(clip: "Beat", item: item()), .success("Beat (142.0 BPM Cm Eb Gm)"))
    }

    func testRunningAgainReplacesTheOldTagInsteadOfStacking() {
        XCTAssertEqual(ClipRename.newName(clip: "Beat (140.0 BPM Am C Em)", item: item()), .success("Beat (142.0 BPM Cm Eb Gm)"))
    }

    func testClipNamedOnlyATagIsRefused() {
        guard case .failure(let r) = ClipRename.newName(clip: "(142.0 BPM Cm)", item: item()) else { return XCTFail() }
        XCTAssertTrue(r.message.contains("only"))
    }

    func testTooLongNameIsRefused() {
        guard case .failure(let r) = ClipRename.newName(clip: String(repeating: "a", count: 250), item: item()) else { return XCTFail() }
        XCTAssertTrue(r.message.contains("255"))
    }

    func testRetagReadingAcceptsAnAlreadyTaggedFile() {
        let r = Result(file: URL(fileURLWithPath: "/tmp/B (140.0 BPM Am).wav"), name: "B (140.0 BPM Am).wav", bpm: "142.0", keys: [("Cm", 80)], tagged: true)
        XCTAssertNil(RenameItem.make(r, choice: nil))
        XCTAssertEqual(RenameItem.make(r, choice: nil, retag: true)?.bpm, "142.0")
    }

    func testRenameBodyBytesNeverRenameTheFile() throws {
        let json = try PTSLClient.json(ProToolsDriver.renameBody(clip: "Beat", to: "Beat (142.0 BPM Cm)"))
        XCTAssertEqual(json, #"{"clip_name":"Beat","new_name":"Beat (142.0 BPM Cm)","rename_file":false}"#)
        XCTAssertEqual(PTSLClient.Command.renameTargetClip.rawValue, 63)
    }

    func testRenameRequestBytesMatchTheOfficialEncoder() throws {
        let json = try PTSLClient.json(ProToolsDriver.renameBody(clip: "A", to: "B"))
        let expected = PTSLProto.bytesField(1, PTSLProto.varintField(2, 63) + PTSLProto.varintField(3, 2026) + PTSLProto.bytesField(4, Data("S-1".utf8)) + PTSLProto.varintField(5, 4))
            + PTSLProto.bytesField(2, Data(#"{"clip_name":"A","new_name":"B","rename_file":false}"#.utf8))
        XCTAssertEqual(PTSLProto.request(command: 63, sessionID: "S-1", bodyJSON: json), expected)
    }

    func testExportBodyForNamingReplacesSameNamedFiles() {
        XCTAssertEqual(ProToolsDriver.exportBody(URL(fileURLWithPath: "/tmp/x"), duplicates: "RDNBy_ReplacingWithNewFiles")["duplicate_names"] as? String, "RDNBy_ReplacingWithNewFiles")
        XCTAssertEqual(ProToolsDriver.exportBody(URL(fileURLWithPath: "/tmp/x"))["duplicate_names"] as? String, "RDNBy_AutoRenaming")
    }

    func testVersionRefusalNamesTheMinimum() {
        XCTAssertNil(ProToolsDriver.versionRefusal(major: 2023, minor: 3))
        XCTAssertNil(ProToolsDriver.versionRefusal(major: 2026, minor: 4))
        XCTAssertTrue(ProToolsDriver.versionRefusal(major: 2022, minor: 12)!.contains("2023.3"))
    }

    func testRunRenamesConfidentClipsLeavesTheRestAndReportsFailures() {
        let files = ["A", "B", "C", "D", "E"].map { URL(fileURLWithPath: "/tmp/\($0).wav") }
        var calls: [(String, String)] = []
        let report = ClipRename.run(files: files, read: { f in
            switch f.deletingPathExtension().lastPathComponent {
            case "B": return self.reading(f, bpm: nil, keys: [])
            case "C": return self.reading(f, readError: "permission")
            case "D": return self.reading(f, keys: [])
            default: return self.reading(f)
            }
        }, rename: { clip, new in
            if clip == "E" { throw DAWError("Pro Tools has no clip named E") }
            calls.append((clip, new))
        })
        XCTAssertEqual(calls.map(\.0), ["A"])
        XCTAssertEqual(calls.first?.1, "A (142.0 BPM Cm Eb Gm)")
        XCTAssertEqual(report.renamed.count, 1)
        XCTAssertEqual(report.left.map(\.clip), ["B", "C", "D"])
        XCTAssertEqual(report.failed.map(\.clip), ["E"])
        XCTAssertTrue(report.line.contains("Named 1 of 5"))
        XCTAssertTrue(report.line.contains("B") && report.line.contains("no tempo"))
        XCTAssertTrue(report.line.contains("E") && report.line.contains("no clip named E"))
    }

    func testClipAlreadyCarryingTheSameTagIsNotRenamedAgain() {
        let f = URL(fileURLWithPath: "/tmp/A (142.0 BPM Cm Eb Gm).wav")
        var calls = 0
        let report = ClipRename.run(files: [f], read: { self.reading($0) }, rename: { _, _ in calls += 1 })
        XCTAssertEqual(calls, 0)
        XCTAssertEqual(report.unchanged, ["A (142.0 BPM Cm Eb Gm)"])
        XCTAssertTrue(report.line.contains("Already had this name"))
    }

    func testIncompleteInstallStopsTheWholeJob() {
        let f = URL(fileURLWithPath: "/tmp/A.wav")
        let report = ClipRename.run(files: [f, f], read: { _ in .incomplete("Reinstall Beat Key.") }, rename: { _, _ in XCTFail() })
        XCTAssertEqual(report.line, "Reinstall Beat Key.")
    }

    func testEndToEndAgainstFakePTSL() throws {
        let port: UInt16 = 47_431
        let fake = FakePTSL(port: port) { command, body in
            switch command {
            case 70: return (3, #"{"session_id":"S-1"}"#, "")
            case 55: return (3, #"{"version":2026,"version_minor":4,"version_revision":0}"#, "")
            case 10:
                let dir = (try! JSONSerialization.jsonObject(with: Data(body.utf8)) as! [String: Any])["file_path"] as! String
                for n in ["Kick Loop", "Pad"] { FileManager.default.createFile(atPath: dir + n + ".wav", contents: Data()) }
                return (3, "", "")
            case 63:
                if body.contains(#""clip_name":"Pad""#) { return (4, "", #"{"errors":[{"command_error_type":"PT_ClipNotFound","command_error_message":"No such clip"}]}"#) }
                return (3, "", "")
            default: return (4, "", "")
            }
        }
        defer { fake.stop() }
        let report = try ProToolsDriver(port: port).nameClips(read: { f in
            f.lastPathComponent == "Pad.wav" ? self.reading(f, bpm: "90.0", keys: [("Am", 70)]) : self.reading(f, bpm: "142.0", keys: [("Cm", 80)])
        })
        XCTAssertEqual(fake.seen.map(\.command), [70, 55, 10, 125, 63, 63])
        let renames = fake.seen.filter { $0.command == 63 }.map(\.body)
        XCTAssertEqual(renames[0], #"{"clip_name":"Kick Loop","new_name":"Kick Loop (142.0 BPM Cm)","rename_file":false}"#)
        XCTAssertEqual(report.renamed.map(\.new), ["Kick Loop (142.0 BPM Cm)"])
        XCTAssertEqual(report.failed.map(\.clip), ["Pad"])
        XCTAssertTrue(report.failed[0].reason.contains("No such clip"))
    }

    func testOldProToolsIsRefusedBeforeAnyExport() {
        let port: UInt16 = 47_432
        let fake = FakePTSL(port: port) { command, _ in
            command == 70 ? (3, #"{"session_id":"S-1"}"#, "") : (3, #"{"version":2022,"version_minor":12,"version_revision":0}"#, "")
        }
        defer { fake.stop() }
        XCTAssertThrowsError(try ProToolsDriver(port: port).nameClips(read: { _ in XCTFail(); return .incomplete("") })) { e in
            XCTAssertTrue("\(e)".contains("2023.3"))
        }
        XCTAssertEqual(fake.seen.map(\.command), [70, 55])
    }

    func testNothingSelectedSaysSo() {
        let port: UInt16 = 47_433
        let fake = FakePTSL(port: port) { command, _ in
            switch command {
            case 70: return (3, #"{"session_id":"S-1"}"#, "")
            case 55: return (3, #"{"version":2026,"version_minor":4,"version_revision":0}"#, "")
            default: return (4, "", #"{"errors":[{"command_error_type":"PT_NoSelection","command_error_message":"No selection"}]}"#)
            }
        }
        defer { fake.stop() }
        XCTAssertThrowsError(try ProToolsDriver(port: port).nameClips(read: { _ in .incomplete("") })) { e in
            XCTAssertTrue("\(e)".contains("Select"))
        }
    }

    func testAClipNameWithPunctuationIsFoundFromItsFileName() {
        let clips = ["Kick/Snare: B", "Loop A"]
        XCTAssertEqual(try ClipRename.clipName(file: "Kick_Snare_ B", clips: clips).get(), "Kick/Snare: B")
        XCTAssertEqual(try ClipRename.clipName(file: "Loop A", clips: clips).get(), "Loop A")
        XCTAssertEqual(try ClipRename.clipName(file: "Old Pro Tools", clips: []).get(), "Old Pro Tools")
        XCTAssertThrowsError(try ClipRename.clipName(file: "A_B", clips: ["A/B", "A:B"]).get())
    }
}
