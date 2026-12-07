import AppKit
import SwiftUI
import XCTest
@testable import Orion

final class FaceplateTests: XCTestCase {
    // design pass 2026-11-09 (F1, F2, F4, F5): a small set of intentional tokens
    func testDesignTokensStayASmallReadableSet() {
        XCTAssertLessThanOrEqual(Theme.T.all.count, 7)
        XCTAssertEqual(Set(Theme.T.all).count, Theme.T.all.count)
        XCTAssertGreaterThanOrEqual(Theme.T.all.min()!, 10)            // nothing under the macOS floor
        XCTAssertEqual(Theme.T.all, Theme.T.all.sorted(by: >))
        XCTAssertEqual(Theme.A.alphas.count, 5)
        XCTAssertGreaterThanOrEqual(Theme.A.alphas[2], 0.6)            // A3, the floor for any text
        XCTAssertEqual(Theme.A.alphas, Theme.A.alphas.sorted(by: >))
        XCTAssertEqual([Theme.H.lg, Theme.H.md, Theme.H.sm, Theme.H.xs], [Theme.H.lg, Theme.H.md, Theme.H.sm, Theme.H.xs].sorted(by: >))
        XCTAssertEqual([Theme.R.plate, Theme.R.well, Theme.R.cap], [Theme.R.plate, Theme.R.well, Theme.R.cap].sorted(by: >))
        for s in [Theme.S.xs, Theme.S.s, Theme.S.m, Theme.S.l, Theme.S.xl, Theme.S.xxl] {
            XCTAssertEqual(s.truncatingRemainder(dividingBy: 4), 0)    // the 4/8 grid
        }
        // the send row lines up with the cap column above it
        XCTAssertEqual(FaceplateFace.sendWidth * 2 + FaceplateFace.gridGap * 2 + FaceplateFace.capWidth,
                       FaceplateFace.moduleWidth)
    }

    // J 2026-11-09: the narrower left column stays on the grid and its legends fit at full size
    func testNarrowModuleStaysOnTheGridAndFits() {
        for v in [FaceplateFace.moduleWidth, FaceplateFace.plateWidth(advanced: false),
                  FaceplateFace.size.width, FaceplateFace.size.height, FaceplateFace.keyboardHeight,
                  FaceplateFace.sendWidth, FaceplateFace.capWidth, ResultReadout.bpmWidth] {
            XCTAssertEqual(v.truncatingRemainder(dividingBy: 4), 0, "\(v) is off the 4/8 grid")
        }
        let label = NSFont(name: "HelveticaNeue-Bold", size: Theme.T.labelSize)!
        func width(_ s: String) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: label, .kern: Theme.T.labelTracking]).width
        }
        for s in ["SEND TO PRO TOOLS", "SEND TO AUTO-TUNE", "SEND TO LOGIC PRO"] {
            XCTAssertLessThanOrEqual(width(s), FaceplateFace.sendWidth - FaceplateFace.sendPadding * 2, s)
        }
        XCTAssertLessThanOrEqual(width("PASTE + DOWNLOAD"), FaceplateFace.capWidth - SSLCapStyle.sidePadding * 2)
        // the keyboard: taller for its width than the 456 x 84 it was
        let keys = FaceplateFace.moduleWidth - Theme.S.lcd * 2
        XCTAssertLessThan(keys / FaceplateFace.keyboardHeight, 456.0 / 84.0)
    }

    // J 2026-11-09: "put that line in the middle of the tuning in the center" (of the panel)
    // J 2026-11-09 03:42: "the certainty percent ... is closer to the next key than to the key it's
    // talking about". Each percent sits nearer its own name than the next group, with room to spare.
    func testTopKeysPercentSitsWithItsOwnKey() {
        let window = ResultReadout.innerWidth
        let pocket = Pocket.width - Theme.S.l * 4                    // plate padding + glass padding
        let readings: [[(String, Int)]] = [[("Ab", 85), ("Db", 9), ("Fm", 2)],
                                           [("C#m", 64), ("G#m", 18), ("Ebm", 9)],
                                           [("Ebm", 100), ("Gb", 100), ("Bbm", 100)]]
        for w in [window, pocket] {
            for r in readings {
                let g = TopKeys.gaps(width: w, keys: r)
                XCTAssertEqual(g.count, 3)
                for (i, x) in g.enumerated() {
                    XCTAssertEqual(x.own, TopKeys.percentGap)
                    if i < 2 {
                        let next = try! XCTUnwrap(x.next)
                        // the next group is at least twice as far as its own name (proximity)
                        XCTAssertGreaterThanOrEqual(next, x.own * 2, "\(r[i].0) at width \(w)")
                    } else {
                        XCTAssertNil(x.next)
                    }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(TopKeys.groupGap, (TopKeys.rankGap + TopKeys.percentGap) * 2)
    }

    // J 2026-11-09 14:23: the BPM and the dial bigger, the BPM on the glass's left text edge, the
    // pair centred between the glass's top edge and the hairline
    func testReadoutGroupIsBiggerAndCentredInItsBand() {
        XCTAssertGreaterThan(ResultReadout.dialSide, 128)            // 0.1.52's dial
        XCTAssertGreaterThan(ResultReadout.dialSide, Dial.side)      // the pocket keeps its own
        XCTAssertGreaterThan(ResultReadout.bpmSize, Theme.T.heroSize)
        XCTAssertGreaterThan(ResultReadout.dialKeySize, Theme.T.keySize)
        // the BPM column starts on the text edge and the dial ends on the other one
        XCTAssertEqual(ResultReadout.bpmWidth + ResultReadout.groupGap + ResultReadout.dialSide, ResultReadout.innerWidth)
        // the dial centred in the band: the same room above and below, and some of it
        let gap = (LCD.bandHeight - ResultReadout.dialSide) / 2
        XCTAssertGreaterThanOrEqual(gap, Theme.S.m)
        // the tallest BPM column (label, number, the file's two lines) fits beside the dial
        let column = Theme.H.sm + Theme.S.s + ResultReadout.bpmSize * 0.9 + Theme.S.m + Theme.H.xs * 2 + Theme.S.xs
        XCTAssertLessThanOrEqual(column, ResultReadout.dialSide)
        // "188.88" at the bigger size and the Advanced chips fit the column
        let whole = NSFont(name: "HelveticaNeue-Bold", size: ResultReadout.bpmSize)!
        let frac = NSFont(name: "HelveticaNeue-Bold", size: Theme.T.keySize)!
        let w = ("188" as NSString).size(withAttributes: [.font: whole, .kern: ResultReadout.bpmSize * 0.02]).width
            + (".88" as NSString).size(withAttributes: [.font: frac]).width
        XCTAssertLessThan(w, ResultReadout.bpmWidth)
        for v in [ResultReadout.dialSide, ResultReadout.groupGap, ResultReadout.bpmSize, ResultReadout.dialKeySize,
                  LCD.topHeight] {
            XCTAssertEqual(v.truncatingRemainder(dividingBy: 4), 0, "\(v) is off the 4/8 grid")
        }
    }

    // J 2026-11-09 14:23: every footer action one chip. Option C (J 2026-11-22): the pocket's row is
    // SETTINGS · HELP · OPEN BEAT KEY ›, measured to fit its 344 pt
    func testFooterChipsFitThePocket() {
        XCTAssertEqual(PocketFooter.chipTitles, ["SETTINGS", "HELP", "OPEN BEAT KEY ›"])
        XCTAssertEqual(PocketFooter.usable, 344)
        XCTAssertTrue(PocketFooter.fits)
        XCTAssertLessThanOrEqual(PocketFooter.width, PocketFooter.usable)
        // the row is SETTINGS, HELP, Spacer(min gap), OPEN: three HStack spacings plus the spacer's minimum
        let chips = PocketFooter.chipTitles.map { FooterChip.width($0) }.reduce(0, +)
        XCTAssertEqual(PocketFooter.width, chips + PocketFooter.gap * 4)
        for t in PocketFooter.chipTitles {
            XCTAssertEqual(FooterChip.width(t), FooterChip.textWidth(t) + FooterChip.padding * 2, t)
        }
        // the window's row: every chip (REPORT too) and ADVANCED, inside the plate's text edges
        let window = FooterMetrics.items(settings: true).map { $0.width }.reduce(0, +)
            + FooterMetrics.spacing * CGFloat(FooterMetrics.items(settings: true).count - 1)
        XCTAssertLessThanOrEqual(window, FaceplateFace.plateWidth(advanced: false) - PlateGeometry.padding * 2 - FooterMetrics.inset * 2)
    }

    /// The footer row (window and plug-in, default and Advanced) must keep every item off the plate's
    /// bottom corner screws and inside the same inset on both sides. 0.1.82 added REPORT without
    /// re-measuring: the row grew 495 pt into 432 and RECENT and ADVANCED sat on the screws.
    @MainActor
    func testFooterItemsClearTheScrews() {
        let pad = PlateGeometry.padding, inset = FooterMetrics.inset, h = Theme.H.xs
        for advanced in [false, true] {
            for settings in [true, false] {
                let tag = "advanced \(advanced), settings \(settings)"
                let plateW = FaceplateFace.plateWidth(advanced: advanced)
                let plateH = FaceplateFace.plateHeight
                let items = FooterMetrics.items(settings: settings)
                let left = pad + inset, right = plateW - pad - inset
                let y = plateH - pad - h
                // the real view's natural width agrees with the measures, and fits
                let host = NSHostingView(rootView: FaceplateFooter(state: {
                    var st = PocketState(); st.advanced = advanced
                    st.surface = settings ? .app : .plugin
                    return st
                }()))
                let natural = host.fittingSize.width
                let measured = items.map { $0.width }.reduce(0, +) + FooterMetrics.spacing * CGFloat(items.count) + inset * 2
                XCTAssertEqual(natural, measured, accuracy: 1.5, "measures differ from the view, \(tag)")
                XCTAssertLessThanOrEqual(natural, plateW - pad * 2 + 0.5, "footer wider than the plate's content, \(tag)")
                // every item: inside the inset, clear of every screw (and its halo)
                var x = left
                var frames: [(String, CGRect)] = []
                for it in items.dropLast() {
                    frames.append((it.title, CGRect(x: x, y: y, width: it.width, height: h)))
                    x += it.width + FooterMetrics.spacing
                }
                let adv = items[items.count - 1]
                frames.append((adv.title, CGRect(x: right - adv.width, y: y, width: adv.width, height: h)))
                XCTAssertLessThanOrEqual(x - FooterMetrics.spacing, right - adv.width - FooterMetrics.spacing + 0.5,
                                         "items run into ADVANCED, \(tag)")
                for (t, f) in frames {
                    XCTAssertGreaterThanOrEqual(f.minX, left - 0.01, "\(t) left of the inset, \(tag)")
                    XCTAssertLessThanOrEqual(f.maxX, right + 0.01, "\(t) right of the inset, \(tag)")
                    for s in PlateGeometry.screwRects(width: plateW, height: plateH) {
                        XCTAssertFalse(f.intersects(s), "\(t) \(f) sits on a screw \(s), \(tag)")
                    }
                }
            }
        }
    }

    func testTuningTrackCentreIsThePanelCentre() {
        let strip = FaceplateFace.moduleWidth - Theme.S.lcd * 2       // the window's LCD inside its padding
        let l = TuningMeterRow.layout(width: strip)
        // the glass pads both sides alike, so the strip's centre is the panel's centre
        XCTAssertEqual(Theme.S.lcd + l.trackCentre, FaceplateFace.moduleWidth / 2)
        XCTAssertEqual(l.trackCentre, strip / 2)
        XCTAssertGreaterThan(l.trackWidth, 160)
        for w: CGFloat in [strip, 312, 344, 401] {                     // the pocket's strip too
            let m = TuningMeterRow.layout(width: w)
            XCTAssertEqual(m.trackCentre, w / 2, "width \(w)")
            XCTAssertGreaterThanOrEqual(m.labelRight, TuningMeterRow.labelWidth)   // TUNING fits on the left
            XCTAssertLessThanOrEqual(m.textX + TuningMeterRow.textWidth, w)       // the reading on the right
            XCTAssertEqual(m.trackX - m.labelRight, TuningMeterRow.gap)
            XCTAssertEqual(m.textX - (m.trackX + m.trackWidth), TuningMeterRow.gap)
        }
        // the reserved widths hold the widest reading and the label
        let caption = NSFont(name: "HelveticaNeue-Medium", size: Theme.T.captionSize)!
        let reading = TuningMeter(cents: -49.96, reference: 445).text
        XCTAssertLessThanOrEqual((reading as NSString).size(withAttributes: [.font: caption]).width,
                                 TuningMeterRow.textWidth, reading)
        XCTAssertLessThanOrEqual(("TUNING" as NSString).size(withAttributes: [.font: caption, .kern: Theme.T.captionTracking]).width,
                                 TuningMeterRow.labelWidth)
    }

    func testLitNeedsALinkAndIdle() {
        XCTAssertFalse(Faceplate.isLit("", busy: false))
        XCTAssertFalse(Faceplate.isLit("youtube.com/watch?v=x", busy: false))
        XCTAssertTrue(Faceplate.isLit("https://youtu.be/x", busy: false))
        XCTAssertTrue(Faceplate.isLit("  HTTP://youtu.be/x\n", busy: false))
        XCTAssertFalse(Faceplate.isLit("https://youtu.be/x", busy: true))
    }

    func testTempoPeriod() {
        XCTAssertEqual(Faceplate.tempoPeriod("120.0")!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(Faceplate.tempoPeriod("142.0")!, 60 / 142.0, accuracy: 1e-9)
        XCTAssertNil(Faceplate.tempoPeriod(nil))
        XCTAssertNil(Faceplate.tempoPeriod("0"))
        XCTAssertNil(Faceplate.tempoPeriod("-5"))
        XCTAssertNil(Faceplate.tempoPeriod("abc"))
    }

    func testPagerOpensOnLastAndClamps() {
        var p = Pager()
        XCTAssertNil(p.caption)
        p.reset(count: 1)
        XCTAssertNil(p.caption)          // one file: no "1 of N"
        p.reset(count: 3)
        XCTAssertEqual(p.index, 2)
        XCTAssertEqual(p.caption, "3 OF 3")
        p.next()
        XCTAssertEqual(p.index, 2)
        p.previous(); p.previous(); p.previous()
        XCTAssertEqual(p.index, 0)
        XCTAssertEqual(p.caption, "1 OF 3")
        p.reset(count: 0)
        XCTAssertEqual(p.index, 0)
    }

    func testStepsFollowTheStage() {
        let s = Faceplate.steps("analyzing").map { $0.1 }
        XCTAssertEqual(s, [.done, .on, .off])
        XCTAssertEqual(Faceplate.steps("downloading").map { $0.1 }, [.on, .off, .off])
        XCTAssertEqual(Faceplate.steps("renaming").map { $0.1 }, [.done, .done, .on])
    }

    func testErrorAndFileLine() {
        XCTAssertEqual(Faceplate.errorText("That video is private or was removed."),
                       "THAT VIDEO IS PRIVATE OR WAS REMOVED")
        let r = Result(file: URL(fileURLWithPath: "/Users/x/Downloads/a (90.0 BPM Am).mp3"),
                       name: "a (90.0 BPM Am).mp3", bpm: "90.0", keys: [])
        // your file in its own case (design pass F6), not a tracked caps label
        XCTAssertEqual(Faceplate.fileLine(r), "a (90.0 BPM Am).mp3 · Downloads")
        XCTAssertEqual(Faceplate.fileParts(r).name, "a (90.0 BPM Am).mp3")
        XCTAssertEqual(Faceplate.fileParts(r).folder, "Downloads")
    }

    func testDropKeepsOnlyAudioFiles() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("orion-drop-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let names = ["a.wav", "b.pdf", "c.MP3", "d.aiff", "e.txt", "f.opus"]
        for n in names { fm.createFile(atPath: dir.appendingPathComponent(n).path, contents: Data([0])) }
        let folder = dir.appendingPathComponent("beats.wav")      // a folder named like audio
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let missing = dir.appendingPathComponent("gone.mp3")
        let input = names.map { dir.appendingPathComponent($0) } + [folder, missing,
                    URL(string: "https://example.com/x.mp3")!]
        let kept = Faceplate.audioFiles(input).map { $0.lastPathComponent }
        XCTAssertEqual(kept, ["a.wav", "c.MP3", "d.aiff", "f.opus"])   // opus via UTType .audio
        XCTAssertEqual(Faceplate.audioFiles([folder, dir.appendingPathComponent("b.pdf")]), [])
    }

    func testDropAcceptsEveryContainerBeatKeyReads() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("orion-formats-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let names = ["a.flac", "b.OGG", "c.caf", "d.m4a", "e.aac", "f.mp4", "g.m4v", "h.MOV", "i.mid", "j.midi",
                     "k.mp3", "l.wav", "m.aif", "n.aiff", "o.mkv", "p.zip", "q.png"]
        for n in names { fm.createFile(atPath: dir.appendingPathComponent(n).path, contents: Data([0])) }
        let kept = Faceplate.audioFiles(names.map { dir.appendingPathComponent($0) }).map { $0.lastPathComponent }
        XCTAssertEqual(kept, Array(names.prefix(14)))
    }

    func testTextureBundleCandidatesNeverNeedBundleModule() {
        let c = Textures.bundleCandidates()
        XCTAssertFalse(c.isEmpty)
        XCTAssertTrue(c.allSatisfy { $0.lastPathComponent == "Orion_Orion.bundle" })
    }

    func testRuntimeRootOverride() {
        let rt = Runtime.appDefault(env: ["ORION_RUNTIME_ROOT": "/tmp/rt"])
        XCTAssertEqual(rt.root.path, "/tmp/rt")
        XCTAssertNotEqual(Runtime.appDefault(env: [:]).root.path, "/tmp/rt")
        // the downloads folder override is read by the app itself (Doctor.downloadsFolder), not passed to yt-dlp
        XCTAssertEqual(Doctor.downloadsFolder(env: ["ORION_DOWNLOADS": "/tmp/dl"]).path, "/tmp/dl")
        XCTAssertEqual(Downloader.appDefault(rt, env: ["ORION_DOWNLOADS": "/tmp/dl"]).downloads.path, "/tmp/dl")
        XCTAssertEqual(Set(rt.environment.keys), ["PATH", "HOME"], "yt-dlp gets PATH and HOME only")
        XCTAssertNil(Downloader.appDefault(rt, env: ["ORION_DOWNLOADS": "/tmp/dl"]).environment["ORION_DOWNLOADS"])
    }
}
