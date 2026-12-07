"""tools/update-mac.sh against a fake Mac: ssh, ssh-rc, pgrep, open, osascript and stat are stubs on a
temporary PATH, the "remote" runs locally with HOME and BEATKEY_UPDATE_ROOT inside a temp folder.
Nothing real is touched: no ssh, no /Applications, no /Library, no app launched."""
import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
V = "9.8.7"
PLUGINS = ("Beat Key.component", "Beat Key MIDI.component", "Beat Key.vst3", "Beat Key MIDI.vst3",
           "Beat Key.aaxplugin", "Beat Key MIDI.aaxplugin")

# ssh: run the command locally as the fake Mac (stdin passes through for the `cat > file` uploads).
SSH = r'''#!/bin/bash
echo "ssh $*" >> "$CALL_LOG"
[ -n "${STUB_SSH_DOWN:-}" ] && { echo "Host key verification failed." >&2; exit 255; }
while [ "${1#-}" != "$1" ]; do [ "$1" = -o ] && shift; shift; done
shift   # host
HOME="$FAKE_HOME" BEATKEY_UPDATE_ROOT="$FAKE_ROOT" bash -c "$*"
'''
SSH_RC = r'''#!/bin/bash
echo "ssh-rc $*" >> "$CALL_LOG"
[ -n "${STUB_SSH_DOWN:-}" ] && exit 255
shift
HOME="$FAKE_HOME" BEATKEY_UPDATE_ROOT="$FAKE_ROOT" bash -c "$*"
'''
PGREP = '#!/bin/bash\necho "pgrep $*" >> "$CALL_LOG"\nexit 1\n'   # nothing running
OPEN = '#!/bin/bash\necho "open $*" >> "$CALL_LOG"\n'
OSASCRIPT = '#!/bin/bash\necho "osascript $*" >> "$CALL_LOG"\n'
# stat -f %Su <path>: "root" for paths named in STUB_ROOT_OWNED (a pkg-installed copy), else the real stat.
STAT = r'''#!/bin/bash
if [ "$1 $2" = "-f %Su" ] && [ -n "${STUB_ROOT_OWNED:-}" ] && [[ "$3" == *"$STUB_ROOT_OWNED"* ]]; then echo root; exit 0; fi
exec /usr/bin/stat "$@"
'''


def bundle(path: Path, version: str):
    (path / "Contents").mkdir(parents=True, exist_ok=True)
    with open(path / "Contents" / "Info.plist", "wb") as f:
        plistlib.dump({"CFBundleShortVersionString": version}, f)
    (path / "Contents" / "payload").write_text(version)


def version_of(path: Path) -> str:
    with open(path / "Contents" / "Info.plist", "rb") as f:
        return plistlib.load(f)["CFBundleShortVersionString"]


class UpdateMacShTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="update-mac-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.repo = self.tmp / "repo"
        (self.repo / "tools").mkdir(parents=True)
        shutil.copy(ROOT / "tools" / "update-mac.sh", self.repo / "tools" / "update-mac.sh")
        (self.repo / "VERSION").write_text(V + "\n")
        bundle(self.repo / "app" / "build" / "Beat Key.app", V)
        for b in PLUGINS:
            bundle(self.repo / "plugin" / "build.noindex" / b, V)
        # the fake Mac: an older app and every plug-in in the system folders
        self.home = self.tmp / "home"
        (self.home / ".Trash").mkdir(parents=True)
        self.root = self.tmp / "mac"
        bundle(self.root / "Applications" / "Beat Key.app", "9.8.6")
        for b in PLUGINS:
            bundle(self.root / self.sys_dir(b) / b, "9.8.6")
        self.bin = self.tmp / "stubbin"
        self.bin.mkdir()
        for name, body in (("ssh", SSH), ("ssh-rc", SSH_RC), ("pgrep", PGREP), ("open", OPEN),
                           ("osascript", OSASCRIPT), ("stat", STAT)):
            p = self.bin / name
            p.write_text(body)
            p.chmod(0o755)
        self.log = self.tmp / "calls.log"
        self.log.write_text("")

    @staticmethod
    def sys_dir(b):
        if b.endswith(".component"):
            return "Library/Audio/Plug-Ins/Components"
        if b.endswith(".vst3"):
            return "Library/Audio/Plug-Ins/VST3"
        return "Library/Application Support/Avid/Audio/Plug-Ins"

    def run_update(self, *targets, **env_extra):
        env = {"PATH": f"{self.bin}:/usr/bin:/bin:/usr/sbin", "HOME": str(self.tmp / "localhome"),
               "CALL_LOG": str(self.log), "FAKE_HOME": str(self.home), "FAKE_ROOT": str(self.root),
               "SSH_RC": str(self.bin / "ssh-rc")}
        env.update(env_extra)
        r = subprocess.run(["/bin/bash", str(self.repo / "tools" / "update-mac.sh"), *(targets or ("me@fake",))],
                           capture_output=True, text=True, env=env, timeout=120)
        return r, r.stdout + r.stderr

    def test_a_updates_everything_and_says_done(self):
        r, out = self.run_update()
        self.assertEqual(r.returncode, 0, out)
        self.assertIn(f"== done {V}", out)
        self.assertEqual(version_of(self.root / "Applications" / "Beat Key.app"), V)
        for b in PLUGINS:
            self.assertEqual(version_of(self.root / self.sys_dir(b) / b), V, b)
        self.assertIn("me@fake: updated", out)
        self.assertNotIn("open ", self.log.read_text(), "Beat Key was not running: never reopened")
        self.assertTrue((self.repo / "app" / "build" / "update-mac.log").read_text().strip())

    def test_b_root_owned_app_is_not_done(self):
        # 2026-12-05: Sofia's pkg-installed app was skipped, and the script still said "== done"
        r, out = self.run_update(STUB_ROOT_OWNED="Applications/Beat Key.app")
        self.assertNotEqual(r.returncode, 0, out)
        self.assertNotIn(f"== done {V}", out)
        self.assertIn("== NOT UPDATED", out)
        self.assertIn("me@fake: NOT UPDATED", out)

    def test_b_root_owned_plugin_is_not_done(self):
        r, out = self.run_update(STUB_ROOT_OWNED="Beat Key.aaxplugin")
        self.assertNotEqual(r.returncode, 0, out)
        self.assertNotIn(f"== done {V}", out)
        self.assertIn("Beat Key.aaxplugin", out.split("== NOT UPDATED")[-1])

    def test_b_unreachable_mac_fails(self):
        r, out = self.run_update(STUB_SSH_DOWN="1")
        self.assertNotEqual(r.returncode, 0, out)
        self.assertIn("me@fake: NOT UPDATED", out)

    def test_c_missing_plugin_refused_locally_nothing_sent(self):
        shutil.rmtree(self.repo / "plugin" / "build.noindex" / "Beat Key MIDI.vst3")
        r, out = self.run_update()
        self.assertNotEqual(r.returncode, 0, out)
        self.assertIn("REFUSED", out)
        self.assertIn("Beat Key MIDI.vst3", out)
        self.assertEqual(self.log.read_text(), "", "no Mac is touched when the build is incomplete")
        self.assertEqual(version_of(self.root / self.sys_dir("Beat Key MIDI.vst3") / "Beat Key MIDI.vst3"), "9.8.6")
        self.assertIn("REFUSED", (self.repo / "app" / "build" / "update-mac.log").read_text())

    def test_c_stale_plugin_refused_locally(self):
        bundle(self.repo / "plugin" / "build.noindex" / "Beat Key.component", "9.8.6")
        r, out = self.run_update()
        self.assertNotEqual(r.returncode, 0, out)
        self.assertIn("REFUSED", out)
        self.assertIn("Beat Key.component", out)
        self.assertEqual(self.log.read_text(), "")

    def test_d_zip_rebuilt_every_run(self):
        # rebuilding the same VERSION after a fix must push the new build, never the cached zip
        self.run_update()
        bundle(self.root / "Applications" / "Beat Key.app", "9.8.6")
        (self.repo / "app" / "build" / "Beat Key.app" / "Contents" / "payload").write_text("rebuilt")
        r, out = self.run_update()
        self.assertEqual(r.returncode, 0, out)
        self.assertEqual((self.root / "Applications" / "Beat Key.app" / "Contents" / "payload").read_text(), "rebuilt")

    def test_e_copy_failure_keeps_the_installed_copy(self):
        # a copy that fails must leave the installed bundle in place (it used to be trashed first)
        target_dir = self.root / self.sys_dir("Beat Key.vst3")
        (self.bin / "ditto").write_text(
            '#!/bin/bash\nfor a in "$@"; do last=$a; done\n'
            'case "$last" in *VST3/"Beat Key.vst3"*) echo "ditto: No space left on device" >&2; exit 1;; esac\n'
            'exec /usr/bin/ditto "$@"\n')
        (self.bin / "ditto").chmod(0o755)
        r, out = self.run_update()
        self.assertNotEqual(r.returncode, 0, out)
        self.assertTrue((target_dir / "Beat Key.vst3").is_dir(), "installed copy must survive a failed copy")
        self.assertEqual(version_of(target_dir / "Beat Key.vst3"), "9.8.6")
        self.assertIn("ERROR", out)
        self.assertNotIn(f"== done {V}", out)


if __name__ == "__main__":
    unittest.main()
