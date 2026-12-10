const base = {
  status: "READY", key: "Ebm", lock: "LOCKED", sure: 86, bpm: "128", cents: ".04", file: "Beat A",
  top3: [["Ebm", 86], ["Gb", 9], ["Bbm", 5]],
  root: 3, pitches: [1, 3, 5, 6, 8, 10, 11], scale: "E♭ minor", notes: "E♭ F G♭ A♭ B♭ C♭ D♭",
  tuning: "+12.0 ct  A4 = 443.1 Hz", source: "System Audio", format: "MP3", heard: [22, 5, 33, 100, 11, 44, 9, 78, 17, 33, 95, 11],
  camelot: "2A", chords: [["E♭m", "i"], ["Fdim", "ii°"], ["G♭", "III"], ["A♭m", "iv"], ["B♭m", "v"], ["C♭", "VI"], ["D♭", "VII"]],
  borrowed: [["E♭", "I"], ["F♭", "♭II"], null, ["A♭", "IV"], ["B♭", "V"]], match: "Fm", fit: "Pitch the beat +2 to fit Fm", shift: 2,
  tips: {"showInFinder": ["SHOW IN FINDER", "Reveal the file in Finder."], "report": ["REPORT", "Email a report with log attached."], "openAudio": ["OPEN AUDIO", "Open audio file/s from Finder."], "advanced": ["ADVANCED", "Select to get the full Beat Key experience."], "autoTune": ["SEND TO AUTO-TUNE", "Set key in Auto-Tune"], "bars": ["BAR", "Bars per chord when dragged out as MIDI."], "borrowed": ["BORROWED", "Borrowed chords (modal interchange): parallel major/minor."], "bpm": ["BPM", "Click: normal, double or half time."], "chords": ["CHORDS", "Click to play and copy MIDI. Drag to drop a clip."], "download": ["DOWNLOAD", "Download YouTube audio (pasted or copied link)."], "exportMidi": ["EXPORT MIDI", "Export a MIDI file with tempo and key."], "findKey": ["ANALYZE", "Get BPM and key of the file. ← → page files."], "help": ["HELP", "Help on. Hover for tips. Click to turn off."], "keyDial": ["KEY", "The song's key. Ring and % show how sure Beat Key is."], "keyWheel": ["KEY WHEEL", "Circle of fifths. Click a key to pin it, song or no song."], "keyboard": ["KEYBOARD", "Play A W S E D F T G Y H U J K. Z X: octave."], "linkField": ["LINK", "Paste a YouTube link."], "listen": ["LISTEN", "Live BPM and key."], "manual": ["MANUAL", "Click to pin any of the 24 keys."], "matchShift": ["−6 … +6", "Semitones to pitch. The lit one fits."], "matchTo": ["MATCH TO", "Pick your project's key. See the pitch to fit."], "mini": ["MINI", "Small always-on-top chord pad. Plays over MIDI."], "openWindow": ["OPEN BEAT KEY", "Open the full window: YouTube, MIDI export, chords."], "quality": ["TRIAD · 7TH · 9TH", "Chord size: 3 notes, add 7th, add 7th and 9th."], "recent": ["RECENT", "Past readings. Pick one to bring it back."], "scale": ["SCALE", "The key's seven notes."], "sendDAW": ["SEND TO DAW", "Send BPM and key to the open DAW."], "settings": ["SETTINGS", "Open Beat Key Settings."], "source": ["SOURCE", "System Audio, External Input, or App Input."], "status": ["STATUS", "READY, WORKING, FAILED or LIVE."], "tempoFactor": ["×0.5 · ×1 · ×2", "Halve or double the BPM."], "topKeys": ["TOP KEYS", "Three likeliest keys. Click to pin, again to unpin."], "tuning": ["TUNING", "Cents off standard pitch. Green = in tune."], "voicing": ["INVERSION", "Root position, 1st inversion, 2nd inversion. OPEN = spread."], "notesHeard": ["NOTES HEARD", "Note strength. Dotted = in the scale."], "color": ["COLOR", "Pick the display colour. Reset to Amber."], "downloadFormat": ["FORMAT", "File type DOWNLOAD saves: MP3, WAV, M4A or AIFF."], "hold": ["HOLD", "Keep this key and BPM. Click again to let go."], "reset": ["NEW SONG", "Clear listen history."]},
};
const places = {
  bar: { name: "MENU BAR" },
  app: { name: "APP", top: "<i></i><i></i><i></i>" },
  plugin: { name: "PLUG-IN", status: "LIVE · TRACK INPUT", live: true, file: "Track input", source: "Track input", top: "Audio 1 — Beat Key" },
  suite: { name: "AUDIOSUITE", file: "AudioSuite selection", source: "AudioSuite selection", top: "Audio Suite: Beat Key", end: "<b>ANALYZE</b><b>RENDER</b>" },
};
const show = (id) => {
  const p = places[id];
  Panel.show({ ...base, ...p, surface: id });
  $(".hostbar.top").innerHTML = p.top ?? "";
  $(".hostbar.end").innerHTML = p.end ?? "";
  $(".panel").classList.toggle("open", id === "app");
  document.querySelectorAll(".places button").forEach((b) => b.classList.toggle("on", b.dataset.place === id));
  location.hash = id;
  fit();
};
const fit = () => { const p = $(".stage"); p.style.zoom = 1; p.style.zoom = Math.min(1.5, (innerHeight - 76) / p.offsetHeight, (innerWidth - 24) / p.offsetWidth); };
document.body.insertAdjacentHTML("afterbegin", `<div class="places">${each(Object.entries(places), ([id, p]) => `<button data-place="${id}">${p.name}</button>`)}</div><style>
body { padding-top: 52px; place-items: center; } .places { position: fixed; top: 12px; left: 50%; translate: -50% 0; display: flex; gap: 6px; z-index: 5; } .places button { height: 28px; padding: 0 14px; border-radius: 14px; background: #33373d; font-size: 12px; font-weight: 600; } .places .on { background: #fff; color: #111; }</style>`);
$(".places").addEventListener("click", (e) => e.target.dataset.place && show(e.target.dataset.place));
addEventListener("resize", fit);
show(places[location.hash.slice(1)] ? location.hash.slice(1) : "bar");
