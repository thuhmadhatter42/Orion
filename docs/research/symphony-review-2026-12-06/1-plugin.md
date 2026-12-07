# Symphony review 1: plugin/ (AU, VST3, AAX + MIDI variants, shared layer, face, tests, build scripts)

Repo /Volumes/J2023/10-dev/beatkey, branch main, HEAD 6c2534f (0.1.85). Read-only: nothing edited, built, run or committed.
Standard: ~/.claude/skills/code-symphony/SKILL.md. Format facts: plugin-formats skill (aax/validation, vst3 header docs) and the vendored SDKs.
Scope: every tracked file under plugin/ except plugin/vendor and plugin/build.noindex. All of it is new since the 2026-11-10 review
(13 commits, 31057d4 .. 6c2534f); the 11-10 reports cover no plug-in file, so nothing here repeats them.

## Coverage table

| File | Lines | Read fully | Verdict |
|---|---|---|---|
| plugin/shared/bkp.h | 195 | yes | 1 minor (F10: stale comments) |
| plugin/shared/bkp.cpp | 997 | yes | clean (audio path, state, clip, MIDI all hold) |
| plugin/shared/bkp_view.h | 89 | yes | 1 minor (F10) |
| plugin/shared/bkp_view.c | 141 | yes | clean |
| plugin/au/beatkey_au.cpp | 312 | yes | F6 |
| plugin/au/beatkey_au_view.m | 42 | yes | 1 minor (F10) |
| plugin/au/Info.plist.in, Info-MIDI.plist.in, exports*.txt | 32+32+1+1 | yes | clean |
| plugin/vst3/beatkey_vst3.cpp | 592 | yes | F8 |
| plugin/vst3/beatkey_vst3.h | 20 | yes | clean |
| plugin/vst3/beatkey_vst3_view.mm | 157 | yes | clean |
| plugin/vst3/Info*.plist.in, moduleinfo*.json.in, exports.txt | 17+17+29+29+3 | yes | clean |
| plugin/aax/beatkey_aax.h | 134 | yes | clean |
| plugin/aax/beatkey_aax.cpp | 369 | yes | F9 |
| plugin/aax/beatkey_aax_describe.cpp | 169 | yes | clean |
| plugin/aax/beatkey_aax_audiosuite.cpp | 228 | yes | F2 |
| plugin/aax/beatkey_aax_view.mm | 107 | yes | F11 |
| plugin/aax/Info*.plist.in, exports.txt | 21+21+7 | yes | clean |
| plugin/ui/FaceBridge.h | 6 | yes | clean |
| plugin/ui/FaceBridge.swift | 218 | yes | F7 |
| plugin/ui/FaceHostPlugin.swift | 19 | yes | clean |
| plugin/ui/FaceHouse.swift | 92 | yes | clean |
| plugin/ui/FaceModel.swift | 289 | yes | clean |
| plugin/ui/MidiOut.swift | 96 | yes | clean |
| plugin/ui/PluginFace.swift | 245 | yes | F12 |
| plugin/ui/Senders.swift | 395 | yes | F4, F5 |
| plugin/ui/build-face.sh | 47 | yes | clean |
| plugin/build.sh | 195 | yes | F13 (no own log) |
| plugin/build-midi.sh | 61 | yes | clean |
| plugin/smoke.sh | 103 | yes | clean |
| plugin/test.sh | 122 | yes | F3, F10 |
| plugin/validate.sh | 112 | yes | clean (logs kept in build.noindex/validate) |
| plugin/validate-aax.sh | 71 | yes | F1 |
| plugin/tools/build-vst3-validator.sh | 30 | yes | clean |
| plugin/test/bkp_test.cpp | 779 | yes | clean (tests real paths; see F2 for the one path it does not reach) |
| plugin/test/vst3_harness.cpp | 335 | yes | clean |
| plugin/test/face_test.swift | 441 | yes | clean |
| plugin/test/audiosuite-parity.sh | 88 | yes | F3 |
| plugin/test/clip_parity.cpp | 100 | yes | clean |
| plugin/.gitignore | 2 | yes | clean |

Marble count: 3 bags cracked. plugin/ui (F4, F5, F7, F12: 4 cracks in 6 files, the bag is suspect), the AAX shim set (F1, F2, F9, F11), the test
scripts' log handling (F3 in both scripts that make scratch logs). The C instance layer (bkp.cpp, bkp_view.c) is the cleanest code in scope.

## Findings

1. **[Now] plugin/validate-aax.sh:49 runs Avid's AAX Validator without `-n` / `--no_pref_delete`.**
   What: the gate runs `load_dish aaxval` + `runtests "<bundle>"` through `dsh` with no preference guard of any kind. The plugin-formats AAX skill
   (`aax/validation/validation.md:16`) and the global rule say Avid's validator deletes Pro Tools prefs (`~/Library/Preferences/Avid/Pro*Tools*`) by default
   and must always run with `-n`. The validator's own DTT code confirms the default: `runsuite.rb:123 delete_prefs = true`, `:145 opts.on('-n', '--no_pref_delete')`,
   `ScriptRunner.rb:57 @target.delete_pt_prefs if @delete_prefs`, `PTPrefWrangler.rb:17 PREF_PATH = ["$HOME/Library/Preferences/Avid/Pro*Tools*"]`.
   Failure: `sh plugin/validate-aax.sh` on the MBP (where retail Pro Tools lives) can wipe J's Pro Tools preferences. The script was written and first run
   2026-11-19 (a749471, "AAX Native, built, signed, validated"), the same date the rule records the first wipe.
   Not proven statically: whether the `dsh runtests` entry (as opposed to `runsuite.rb`) reaches `delete_pt_prefs`; the dsh binary is closed. The
   documented `runtests` command (DigiShell_AAXValidator_ReadMe.txt:90-121) has no pref option, so there is no flag to add on this route.
   FIXABLE-OBVIOUS: no (route choice: switch to runsuite with `-n`, or prove the dsh route never deletes and say so in the script; J decides).

2. **[Next] plugin/aax/beatkey_aax_audiosuite.cpp:79 + :94-97: a refused AudioSuite clip is reported as "cancelled?" and the face is never told.**
   What: AnalyzeAudio ignores `bkp_clip_add`'s -1. Once the layer refuses a clip mid-pass (host changes the channel count, out of memory, past 2 hours),
   `have` stops growing, so the last window never reaches `have >= want`; PostAnalyze then sees `want > 0 && have < want` and calls `bkp_clip_cancel` with
   "Pro Tools ended the Analyze pass before the selection was in (cancelled?)". `bkp_clip_cancel` (bkp.cpp:988-995) does not set `why_not`, so
   the face keeps "Select a clip, then press Analyze." (or the old reading) with no error.
   Failure: Analyze on a selection that hits any clip refusal: the user sees nothing happen; plugin.log has the real REFUSED line followed by a wrong
   cause line. bkp_test.cpp:552-561 proves the intended path (`bkp_clip_end` on a refused clip says "Couldn't read the selection: ...") but the shim never takes it
   when the host gave the length.
   Evidence: b86c5e1 (2026-11-19).
   FIXABLE-OBVIOUS: yes. In AnalyzeAudio, when `bkp_clip_add` returns -1, call `finish()` (bkp_clip_end already turns `clip_refused` into the face line and
   the one REFUSED run line); PostAnalyze's cancel branch then only fires for a real early stop.

3. **[Next] plugin/test.sh:32-33 and plugin/test/audiosuite-parity.sh:23-24, 28: the failing run's logs are deleted.**
   What: both scripts set `BEATKEY_LOG_DIR` inside `$TMP` and `trap 'rm -rf "$TMP"' EXIT INT TERM`, so on a FAIL the plugin.log / beatkey.log that
   explain it are removed with the scratch. Failure: a bkp_test / vst3_harness / face_test / clip_parity failure leaves only stdout; the REFUSED and
   SEND lines the checks look for are gone. House rule: failures must land in a log someone can read.
   FIXABLE-OBVIOUS: yes. Remove `$TMP` only on success (trap checks `$?`), and on failure print "logs kept in $TMP".

4. **[Next] plugin/ui/Senders.swift (BPMSend 51-253) vs FaceBridge.swift / app PluginErrorLog: plug-in failures are split over two logs, and the contract
   "every plug-in failure path writes ONE line into beatkey.log" (app/Sources/BeatKeyShared/PluginErrorLog.swift:3-5) is not kept.**
   What: only DOWNLOAD hand-off (Senders.swift:379) and face-load (FaceBridge.swift:16, 21) call `PluginErrorLog.write`. Every other plug-in failure goes to
   plugin.log only: SEND BPM (not installed, couldn't open the app, app never answered, session tempo did not move: Senders.swift:137-233 via
   `FaceLog.send`), SEND AUTO-TUNE write failure (:43-46), weights missing ("Reinstall Beat Key", bkp.cpp:386-392), AudioSuite refusals,
   state-restore refusals, MIDI drag write failure (MidiOut.swift:84).
   Failure: the app's REPORT (which attaches beatkey.log) carries none of these; only the plug-in's own REPORT (FaceBridge.swift:99-106 attaches both)
   does. Two log files for one product's failures is two mechanisms for one behaviour.
   Evidence: 13e13fc (2026-11-20) added PluginErrorLog for the DOWNLOAD work only.
   FIXABLE-OBVIOUS: no (which file is THE plug-in failure log is J's call: route all through PluginErrorLog, or drop the "every path" claim).

5. **[Someday] plugin/ui/Senders.swift: BPMSend (51-253) and DownloadSend (262-395) are two copies of one hand-off.**
   What: the same start (sandbox check, app URL, observe `reading` + reply, running? ping : launch), the same 0.5 s ping timer with "send anyway",
   the same finish (invalidate timers, unobserve, static `running` table). Only the payload and the reply handling differ. A fix to the handshake
   (e.g. a new app protocol) must be made twice. Evidence: DownloadSend added in 13e13fc beside f8ab7c6's BPMSend.
   FIXABLE-OBVIOUS: no (extracting one AppHandoff is a design change).

6. **[Someday] plugin/au/beatkey_au.cpp:268-287: a tolerance branch that cannot run, and would run silent.**
   What: ProcessBufferLists checks `mNumberChannels == 1` on every buffer and, if not, copies bytes and skips the analyzer with no log line. The SDK refuses
   any stream format that is not float32 de-interleaved before it is ever set (vendor AudioUnitSDK-1.4.0 AUBase.cpp:1593-1597 ValidFormat; :718, :738
   AUSDK_Require), so the branch is dead; if it ever ran, the analyzer would be deaf with nothing in any log, and outputs without inputs are not zeroed
   (unlike bkp_process). Evidence: f2af54d.
   FIXABLE-OBVIOUS: yes. Delete the branch and pass the buffers to bkp_process (the SDK guarantees the layout; auval in validate.sh proves it).

7. **[Someday] plugin/ui/FaceBridge.swift:15-16, 20-21 and Senders.swift:379 + 391: one failure, two plugin.log lines.**
   What: `FaceLog.install()` sets `SharedLog.sink` to write into plugin.log; `PluginErrorLog.write` calls that sink (PluginErrorLog.swift:42) and then
   bkp_view_create also calls `FaceLog.line` itself for the same event. DownloadSend.fail does the same (sink line, then finish's own FaceLog line).
   FIXABLE-OBVIOUS: yes. In bkp_view_create drop the two `FaceLog.line` calls that sit right before `PluginErrorLog.write` (the sink already mirrors them).

8. **[Someday] plugin/vst3/beatkey_vst3.cpp:401: the MIDI event bus is treated as active before the host activates it.**
   What: `std::atomic<int> mEventOut{ 1 }` ("kDefaultActive until the host says otherwise"). The VST3 header says the opposite: "By default a bus is
   inactive" (vendor ivstcomponent.h:106-107); kDefaultActive only asks the host to call activateBus. A host that never activates the bus still gets
   notes written into its output list. Tolerance branch (rule 5). Evidence: 60e7212.
   FIXABLE-OBVIOUS: no (one-line change to `{ 0 }`, but it may silence MIDI in a host that skips activateBus; needs a host check).

9. **[Someday] plugin/aax/beatkey_aax.cpp:257-287: the "GetChunk without GetChunkSize" guard only works once.**
   What: `mSized` is set by GetChunkSize and never cleared, so after the first save every later GetChunk without a fresh GetChunkSize writes the
   bytes staged at that earlier call (an old reading) and reports success. The comment at :278 says such a call writes nothing. Evidence: a749471.
   FIXABLE-OBVIOUS: no (clearing it after GetChunk is the plain reading, but whether Pro Tools calls GetChunk twice per size, e.g. for compare, needs checking).

10. **[Someday] Stale comments (no behaviour): beatkey_au_view.m:4 names "plugin/shared/bkp_view.m" (the face is plugin/ui/FaceBridge.swift);
    bkp.h:4 "AU, VST3, later AAX"; bkp.h:38-40 says bkp_process copies then pushes, the code taps first (bkp.cpp:447); bkp_view.h:53 lists formats
    without "AAX" / "AAX-MIDI"; test.sh:3 usage omits `clip|midi` (bkp_test takes both).**
    FIXABLE-OBVIOUS: yes. Correct the five comment lines to match the code.

11. **[Someday] plugin/aax/beatkey_aax_view.mm:74 sizes Pro Tools' window from `mView.frame`; GetViewSize (:24-25) and the VST3 view
    (beatkey_vst3_view.mm:110-127) use `bkp_face_size`.** Two sources for "the face's size" in one format. Same value today (FaceHostView sets its frame
    from the same pluginSize), so no user-visible bug. FIXABLE-OBVIOUS: yes. Build the AAX_Point from `bkp_face_size` as GetViewSize does.

12. **[Someday] plugin/ui/PluginFace.swift:47 undoes a factor the instance applied.**
    What: bkp_bpm_in_use applies ×2 / ÷2 (bkp.cpp:599-600), bkp_view_state carries only that result, and the face divides it back
    (`s.bpm.map { $0 / s.factor.multiplier }`) so FaceplateFace can apply the factor again. A value and its counter-value (rule 2). Exact in binary for ×2/÷2,
    so no wrong number today. Evidence: 13e13fc. FIXABLE-OBVIOUS: no (fix = carry the raw BPM in bkp_view_state; touches the C/Swift contract).

13. **[Someday] plugin/build.sh writes no log of its own.** Run alone (`sh plugin/build.sh`, as RELEASING.md and the plug-in docs say), its output goes
    only to the terminal; only app/build.sh's run lands in app/build/build-*.log. Every refusal prints a reason, so this is a gap, not silence.
    FIXABLE-OBVIOUS: no (where the plug-in build log lives is a convention choice).

## Summary

1. 13 findings: 1 [Now], 3 [Next], 9 [Someday].
2. The [Now] is the AAX gate: validate-aax.sh runs Avid's validator with no `-n`, the tool that has wiped J's Pro Tools prefs.
3. The shared C layer (bkp.cpp, bkp_view.c) is rigid and well tested; the cracks sit in the shims' edges and the Swift face (two logs, two hand-offs, a stack).
4. Error logging: AudioSuite refusals mislogged and hidden from the face (F2), test failures lose their logs (F3), most plug-in failures never reach beatkey.log (F4).
5. FIXABLE-OBVIOUS: F2, F3, F6, F7, F10, F11.

## Errors during this review

- One `grep -rln` over app/ (to find PluginErrorLog's definition) ran past the 120 s limit (it walked app/.build); stopped it and used `git grep` instead. No effect on findings.
- The AAX validator archive was unpacked into the session scratchpad only to read its Ruby sources for F1, then deleted. Nothing in the repo or ~/Library was touched.
