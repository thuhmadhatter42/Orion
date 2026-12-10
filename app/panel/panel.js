const $ = (q) => document.querySelector(q);
const each = (list, make) => list.map(make).join("");

const Panel = {
  show(s) {
    $(".stage").dataset.surface = s.surface;
    document.querySelectorAll("[data-on]").forEach((el) => { el.hidden = !el.dataset.on.split(" ").includes(s.surface); });
    $(".status").classList.toggle("live-lamp", s.live ?? false);
    document.querySelectorAll("[data-show]").forEach((el) => { el.textContent = s[el.dataset.show] ?? ""; });
    $(".arc").style.strokeDasharray = `${s.sure} 100`;
    $(".top3").innerHTML = each(s.top3, ([key, pct], i) => `<div><small>${i + 1}</small><b>${key}</b><span>${pct}%</span><em><i style="width:${Math.max(pct, 8)}%"></i></em></div>`);
    $(".keys").innerHTML = keyboard(s);
    $(".chords").innerHTML = each(s.chords, ([c, n], i) => `<button data-act="chord" class="${i ? "" : "home"}">${c}<small>${n}</small></button>`);
    $(".borrowed").innerHTML = each(s.borrowed, (b) => (b ? `<button data-act="chord">${b[0]}<small>${b[1]}</small></button>` : "<i></i>"));
    $(".shifts").innerHTML = each([...Array(13).keys()], (i) => `<button class="${i - 6 === s.shift ? "on" : ""}">${i > 6 ? "+" : i < 6 ? "−" : ""}${Math.abs(i - 6)}</button>`);
    $(".bars").innerHTML = each("C D♭ D E♭ E F G♭ G A♭ A B♭ B".split(" "), (n, i) => `<div class="${s.pitches.includes(i) ? "in" : ""} ${s.root === i ? "root" : ""}"><em><i style="height:${s.heard[i]}%"></i></em><small>${n}</small></div>`);
    Panel.tips = s.tips;
    $(".wheel").innerHTML = wheel(s);
  },
  send(action, detail) {
    if (action === "advanced") $(".panel").classList.toggle("open");
    if (action === "listen") $(".listen").textContent = $(".panel").classList.toggle("listening") ? "STOP" : "LISTEN";
    if (action === "help") Panel.helping = $("[data-act=help]").classList.toggle("on");
    dispatchEvent(new Event("resize"));
    window.webkit?.messageHandlers?.panel?.postMessage({ action, detail });
  },
};

function keyboard(s) {
  const cls = (n) => `${s.pitches.includes(n) ? "in" : ""} ${s.root === n ? "root" : ""}`;
  const names = "CDEFGAB";
  const white = each([0, 2, 4, 5, 7, 9, 11], (n, i) => `<div class="${cls(n)}">${s.pitches.includes(n) ? names[i] : ""}</div>`);
  const black = each([[1, 1], [3, 2], [6, 4], [8, 5], [10, 6]], ([n, at]) => `<div class="flat ${cls(n)}" style="left:calc(${at} * 100% / 7 - 12px)">${s.root === n ? "●" : ""}</div>`);
  return white + black;
}

function wheel(s) {
  const xy = (deg, r) => { const a = (deg * Math.PI) / 180; return `${r * Math.sin(a)} ${-r * Math.cos(a)}`; };
  const slice = (i, r1, r2, cls) => { const a = i * 30 - 15, b = a + 30; return `<path class="${cls}" d="M${xy(a, r1)}L${xy(a, r2)}A${r2} ${r2} 0 0 1 ${xy(b, r2)}L${xy(b, r1)}A${r1} ${r1} 0 0 0 ${xy(a, r1)}Z"/>`; };
  const outer = "C G D A E B F# Db Ab Eb Bb F".split(" "), inner = "Am Em Bm F#m C#m G#m Ebm Bbm Fm Cm Gm Dm".split(" ");
  const here = inner.indexOf(s.key) < 0 ? outer.indexOf(s.key) : inner.indexOf(s.key), minor = inner.includes(s.key);
  const [mine, other] = minor ? [[34, 70], [70, 100]] : [[70, 100], [34, 70]];
  const all = each([...Array(12).keys()], (i) => slice(i, 70, 100, "") + slice(i, 34, 70, ""));
  const lit = slice(here + 1, ...mine, "near") + slice(here, ...other, "near") + slice(here - 1, ...mine, "edge") + slice(here, ...mine, "here");
  const word = (k, i, r, cls) => { const [x, y] = xy(i * 30, r).split(" "); return `<text class="${cls} ${k === s.key ? "now" : i === here ? "lit" : ""}" x="${x}" y="${y}">${k}</text>`; };
  return all + lit + each(outer, (k, i) => word(k, i, 85, "")) + each(inner, (k, i) => word(k, i, 52, "sm")) + `<text class="lit" x="0" y="0">${s.camelot}</text>`;
}

function hover(e) {
  const tip = $(".tip"), words = Panel.helping && Panel.tips?.[e.target.closest?.("[data-tip]")?.dataset.tip];
  tip.style.display = words ? "block" : "none";
  if (!words) return;
  [tip.children[0].textContent, tip.children[1].textContent] = words;
  tip.style.left = `${Math.min(e.clientX + 14, innerWidth - tip.offsetWidth - 8)}px`;
  tip.style.top = `${e.clientY + 18 + tip.offsetHeight > innerHeight ? e.clientY - tip.offsetHeight - 10 : e.clientY + 18}px`;
}

$(".ticks").innerHTML = each([...Array(12).keys()], (i) => `<line class="${i % 3 ? "" : "big"}" x1="55" y1="${i % 3 ? 4 : 1}" x2="55" y2="7" transform="rotate(${i * 30} 55 55)"/>`);
$(".meter").innerHTML = each([...Array(9).keys()], (i) => `<i style="height:${5 + i}px"></i>`);
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-act]");
  if (b) Panel.send(b.dataset.act, e.target.textContent.trim());
});
document.addEventListener("mousemove", hover);
$("nav input").addEventListener("input", (e) => document.documentElement.style.setProperty("--amber", e.target.value));
