import Foundation

/// Beat Key › Run Doctor: re-checks and repairs the bundled tools, one step at a time.
///   1 yt-dlp: Runtime.repairYtDlp now (ignores the weekly stamp); the LCD line comes from its result
///   2 ffmpeg / ffprobe: `-version` from the bin dir the Runtime picks
///   3 JS: `deno --version`, the JavaScript runtime yt-dlp needs for YouTube (none on macOS 11)
///   4 analyzer: the analysis core loads its tempo weights (Core.load, the one readiness rule,
///     in-process). The app ships no Python since plan step 19; the core, ffmpeg, yt-dlp and deno
///     are everything it runs.
///   5 the downloads folder is writable
struct Doctor {
    static let stages = DoctorReport.stages
    static let permissionHint = DoctorReport.permissionHint

    let runtime: Runtime
    var runner: CommandRunner = RealRunner()
    /// Copy the bundle's yt-dlp over the App Support one.
    var reseed: () throws -> Void
    /// Write and remove a probe file in the downloads folder.
    var downloadsWritable: () -> Bool
    /// The core's readiness: nil = ready, else why not (Core.load).
    var coreCheck: () -> String?

    init(runtime: Runtime, runner: CommandRunner = RealRunner(),
         reseed: (() throws -> Void)? = nil, downloadsWritable: (() -> Bool)? = nil,
         downloads: URL = Doctor.downloadsFolder(), coreCheck: @escaping () -> String? = { Core.load() }) {
        self.coreCheck = coreCheck
        self.runtime = runtime
        self.runner = runner
        self.reseed = reseed ?? { try runtime.reseed() }
        self.downloadsWritable = downloadsWritable ?? { Doctor.probeWritable(downloads) }
    }

    static func downloadsFolder(env: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let d = env["ORION_DOWNLOADS"], !d.isEmpty { return URL(fileURLWithPath: d) }
        return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
    }

    static func probeWritable(_ dir: URL) -> Bool {
        let probe = dir.appendingPathComponent(".beatkey-doctor-\(getpid())")
        guard FileManager.default.createFile(atPath: probe.path, contents: Data()) else { return false }
        try? FileManager.default.removeItem(at: probe)
        return true
    }

    /// One line per failing tool: its exit status and the tail of its output (the LCD names only the first).
    static func logFailure(_ call: String, _ r: (status: Int32, output: String)) {
        let tail = r.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300)
        AppLog.log("doctor: \(call) exited \(r.status): \(tail.isEmpty ? "no output" : String(tail))")
    }

    /// Runs every step, calling `progress` with each stage name first. Blocking: call off main.
    func run(progress: (String) -> Void) -> DoctorReport {
        var fixed: [String] = []
        var problem: String?
        var note: String?

        // 1 yt-dlp
        progress(Doctor.stages[0])
        do {
            let r = try runtime.repairYtDlp(runner: runner, reseed: reseed)
            if r.restored { fixed.append("RESTORED YT-DLP") }
            if let b = r.before, b != r.after { note = "YT-DLP UPDATED TO \(r.after)" } else { note = "YT-DLP \(r.after)" }
        } catch {
            // repairYtDlp logged the step that failed (.reseedFailed or .wontRun)
            problem = "YT-DLP WON'T RUN · REINSTALL \(Brand.wordmark)"
        }

        // 2 ffmpeg / ffprobe
        progress(Doctor.stages[1])
        for tool in ["ffmpeg", "ffprobe"] {
            let r = runner.run(runtime.binDir.appendingPathComponent(tool), ["-version"], environment: nil, timeout: 60)
            if r.status != 0 {
                Doctor.logFailure("\(tool) -version", r)
                if problem == nil { problem = "\(tool.uppercased()) WON'T RUN · REINSTALL \(Brand.wordmark)" }
            }
        }

        // 3 the JavaScript runtime (V8 needs its JIT entitlements to start at all)
        progress(Doctor.stages[2])
        if runtime.hasJSRuntime {
            let js = runner.run(runtime.deno, ["--version"], environment: nil, timeout: Runtime.versionTimeout)
            if js.status != 0 {
                Doctor.logFailure("deno --version", js)
                if problem == nil { problem = "JS RUNTIME WON'T RUN · REINSTALL \(Brand.wordmark)" }
            }
        }

        // 4 the analyzer (the core's own rule: its weights load)
        progress(Doctor.stages[3])
        if let why = coreCheck() {
            AppLog.log("doctor: the analysis core is not ready: \(why)")
            if problem == nil { problem = "ANALYZER IS INCOMPLETE · REINSTALL \(Brand.wordmark)" }
        }

        // 5 downloads folder
        progress(Doctor.stages[4])
        if !downloadsWritable() {
            AppLog.log("doctor: the downloads folder is not writable (\(Doctor.permissionHint))")
            if problem == nil { problem = Doctor.permissionHint.uppercased() }
        }

        if let p = problem { return DoctorReport(outcome: .failed, title: "DOCTOR FOUND A PROBLEM", line: p) }
        if !fixed.isEmpty {
            let v = note.map { " · \($0)" } ?? ""
            return DoctorReport(outcome: .fixed, title: "DOCTOR FIXED IT", line: fixed.joined(separator: " · ") + v)
        }
        return DoctorReport(outcome: .ok, title: "DOCTOR OK", line: (note ?? "YT-DLP OK") + " · ALL CHECKS PASSED")
    }
}
