if (!window.webkit?.messageHandlers?.panel) Panel.show({
  status: "READY", key: "Ebm", lock: "LOCKED", sure: 86, bpm: "128", cents: ".04", file: "Beat A",
  top3: [["Ebm", 86], ["Gb", 9], ["Bbm", 5]],
  root: 3, pitches: [1, 3, 5, 6, 8, 10, 11], scale: "E♭ minor", notes: "E♭ F G♭ A♭ B♭ C♭ D♭",
  tuning: "+12.0 ct  A4 = 443.1 Hz", source: "System Audio",
  chords: ["Ebm", "Fdim", "Gb", "Abm", "Bbm", "B", "Db"],
});
const fit = () => { document.body.style.zoom = 1; $(".panel").style.zoom = Math.min(1.5, innerHeight / 640); };
fit();
addEventListener("resize", fit);
