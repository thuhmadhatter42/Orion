#!/bin/sh
# plugin/validate-aax.sh: the AAX gate (plan step 13): Avid's AAX Validator (the aaxval dish) on Beat Key's own
# AAX bundle ONLY.  Never installs, never scans a plug-in folder, never opens Pro Tools.
#   sh plugin/validate-aax.sh
#   sh plugin/validate-aax.sh --midi     the same on Beat Key MIDI.aaxplugin (plan step 15); log aaxval-midi.txt
#
# PRO TOOLS PREFERENCES.  Avid's test runner (DTT runsuite.rb) deletes ~/Library/Preferences/Avid/Pro*Tools* and
# every volume's "Avid Databases" before each script BY DEFAULT (runsuite.rb `delete_prefs = true`,
# ScriptRunner.rb `@target.delete_pt_prefs if @delete_prefs`, PTPrefWrangler.rb).  It wiped J's prefs on
# 2026-11-19 and 2026-11-30.  So this gate runs ONLY through runsuite.rb with `-n` (--no_pref_delete) and `-o`
# (--no_move_options), the one route that takes the guard, and refuses to run when:
#   - the unpacked runsuite.rb no longer offers `-n`, or ScriptRunner.rb no longer gates the delete on that flag
#     (a validator update could move the delete where `-n` does not reach);
#   - the command it is about to run does not carry `-n`.
# The bare `dsh runtests` route (used here until 2026-12-06) has no preference option at all, so it is not used.
# After the run it checks that ~/Library/Preferences/Avid still exists if it existed before (read only) and fails
# loudly if it is gone.
#
# The validator is Avid's (developer-only licence), so it is never in this repo: $AAX_VALIDATOR_TGZ names the
# archive from the AAX developer tools (default: J's SDK folder).  It is unpacked into
# plugin/build.noindex/aaxval once.  arm64 only (Avid ships no x86_64 build of 2024.6), so it checks the arm64
# slice; the x86_64 slice is checked by Pro Tools on Sofia.  Avid's runner starts dsh through a shell string, so
# the unpacked path must hold no space.
#
# The script Avid ships for this (DTT ValidatorRunAllTests, mode all) runs every test on every bundle in a folder,
# so the bundle under test is copied alone into build.noindex/validate/aaxval-target-<kind>/ and that folder is
# named.
#
# One fix is applied to the unpacked copy: its system-info Ruby (DTT SysInfo.rb) crashes on a mounted volume
# that reports no "Container Free Space" (macOS 27; seen 2026-11-19), and every test that starts a separate host
# process (test.data_model, info.productids, info.support.general) then reports E_ABORTED without loading the
# plug-in.  The fix only makes that parsing tolerate the missing field.
#
# Judged (exit 0 only if all hold): every test that ran is E_COMPLETED_PASS, except
#   test.cycle_counts            AAX DSP (TI) only; Beat Key is Native only: aborts by design
#   test.page_table.load         the validator cannot load its page-table library here ("Failed to load page
#                                tables library", before the plug-in is touched); Beat Key ships no page table
# and the core tests must be among the passes: test.describe_validation, test.data_model, test.load_unload,
# test.parameters.  Log: plugin/build.noindex/validate/aaxval.txt (aaxval-midi.txt for --midi).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/build.noindex"
fail() { echo "plugin/validate-aax.sh: FAIL: $*" >&2; exit 1; }
AX="$OUT/Beat Key.aaxplugin"; KIND=aax; LOGNAME_=aaxval.txt
if [ "${1:-}" = "--midi" ]; then AX="$OUT/Beat Key MIDI.aaxplugin"; KIND=aax-midi; LOGNAME_=aaxval-midi.txt; fi
[ -d "$AX" ] || fail "no AAX at $AX (run plugin/build.sh)"
TGZ=${AAX_VALIDATOR_TGZ:-$HOME/dev/ProTools SDK/AAX/aax-validator-dsh-2024-6-0-138bab0d-mac-arm64.tar.gz}
NAME=$(basename "$TGZ" .tar.gz)
V="$OUT/aaxval/$NAME"
case "$V" in *" "*) fail "the validator path holds a space ($V); Avid's runner cannot start dsh from it" ;; esac
if [ ! -x "$V/CommandLineTools/dsh" ]; then
  [ -f "$TGZ" ] || fail "AAX Validator archive not found at $TGZ (set AAX_VALIDATOR_TGZ)"
  mkdir -p "$OUT/aaxval"
  tar xzf "$TGZ" -C "$OUT/aaxval" || fail "could not unpack $TGZ"
  xattr -dr com.apple.quarantine "$V" 2>/dev/null || true
fi

# The route: top-level DTT (its scripts folder holds ValidatorRunAllTests), Avid's bundled Ruby, dsh beside it.
DTT="$V/DTT/sources"
RUBY="$V/ruby_dist/bin/ruby"
RS="$DTT/bin/runsuite.rb"
for f in "$RUBY" "$RS" "$DTT/classes/ScriptRunner.rb" "$DTT/classes/SysInfo.rb" "$DTT/scripts/ValidatorRunAllTests.rb" \
         "$V/CommandLineTools/dsh"; do
  [ -e "$f" ] || fail "validator layout changed: no $f"
done

# The preference guard, proven from the unpacked sources before anything runs.
grep -q "opts.on('-n', '--no_pref_delete') { delete_prefs = false }" "$RS" \
  || fail "REFUSED: $RS no longer offers -n/--no_pref_delete; running it could delete Pro Tools preferences (~/Library/Preferences/Avid)"
grep -q "@target.delete_pt_prefs if @delete_prefs" "$DTT/classes/ScriptRunner.rb" \
  || fail "REFUSED: ScriptRunner.rb no longer gates its Pro Tools preference delete on -n; running it could delete ~/Library/Preferences/Avid"
[ "$(grep -c 'delete_pt_prefs' "$DTT/classes/ScriptRunner.rb")" = 1 ] \
  || fail "REFUSED: ScriptRunner.rb calls delete_pt_prefs somewhere -n does not guard; running it could delete ~/Library/Preferences/Avid"

# SysInfo.rb in the folder this route loads (a sed -i replaces the file, so a hard-linked twin is not patched).
SI="$DTT/classes/SysInfo.rb"
sed -i '' -e "s/disk\['Container Free Space'\] = disk\['Container Free Space'\]\[/disk['Container Free Space'] = disk['Container Free Space'].to_s[/" \
  -e "s/disk\['Total Size'\] = disk\['Total Size'\]\[/disk['Total Size'] = disk['Total Size'].to_s[/" \
  -e "s/disk\['Mount Point'\] += /disk['Mount Point'] = disk['Mount Point'].to_s + /" "$SI"

mkdir -p "$OUT/validate"
LOG="$OUT/validate/$LOGNAME_"
TARGET="$OUT/validate/aaxval-target-$KIND"
RESULTS="$OUT/validate/aaxval-results-$KIND"
rm -rf "$TARGET" "$RESULTS"
mkdir -p "$TARGET" "$RESULTS"
ditto "$AX" "$TARGET/$(basename "$AX")" || fail "could not copy $AX into $TARGET"

set -- "$RUBY" "$RS" -n -o -e --script ValidatorRunAllTests \
  -a "pi_path=$TARGET" -a "out_path=$RESULTS" -a "result_format=yaml" -a "mode=all"
case " $* " in *" -n "*) ;; *) fail "REFUSED: the validator command lost -n; it would delete Pro Tools preferences" ;; esac

PREFS="$HOME/Library/Preferences/Avid"
HAD_PREFS=no; [ -d "$PREFS" ] && HAD_PREFS=yes
echo "== AAX Validator ($NAME, runsuite -n) on $AX"
"$@" 2>&1 | tr -d '\000' | LC_ALL=C tr -c '[:print:]\n\t' '?' > "$LOG" || true
if [ "$HAD_PREFS" = yes ] && [ ! -d "$PREFS" ]; then
  fail "Pro Tools preferences folder $PREFS is GONE after the validator ran with -n (log $LOG)"
fi
[ -s "$LOG" ] || fail "the validator wrote nothing (log $LOG)"

python3 -I - "$LOG" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
# ValidatorRunAllTests logs "  test_id: <id>, path: <bundle>" then "    result_status: <E_...>" per test.
rows = re.findall(r'test_id: ((?:test|info)\.[\w.]+), path: [^\n]*\n[^\n]*?result_status: (E_\w+|\(not provided\))', text)
if not rows:
    sys.exit("no test results in the log")
excused = {"test.cycle_counts", "test.page_table.load"}
must = {"test.describe_validation", "test.data_model", "test.load_unload", "test.parameters"}
bad, passed = [], set()
for tid, st in rows:
    mark = "PASS" if st == "E_COMPLETED_PASS" else ("excused" if tid in excused else "FAIL")
    print(f"{tid:40s} {st:20s} {mark}")
    if st == "E_COMPLETED_PASS":
        passed.add(tid)
    elif tid not in excused:
        bad.append(tid)
missing = sorted(must - passed)
if bad or missing:
    sys.exit(f"failed: {bad}  required but not passed: {missing}")
print(f"AAX VALIDATOR OK: {len(passed)} passed, {len(rows) - len(passed)} excused")
PY
