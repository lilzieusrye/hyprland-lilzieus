"use strict";
const $ = (s) => document.querySelector(s);
const $$ = (s) => [...document.querySelectorAll(s)];
const root = document.documentElement;
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const still = () => calm.matches || "game" in root.dataset;

const markCurrent = (el, on) => (on ? el.setAttribute("aria-current", "true") : el.removeAttribute("aria-current"));
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

/* ---- Colours: the rules of theme.py. A new wallpaper brings its Matugen palette, a preset replaces it ---- */
const WALLS = [
  ["38", "Jellyfish over the city"],
  ["62", "Castle at dusk"],
  ["60", "Neon city"],
  ["57", "Red planet"],
  ["63", "Field of swords"],
  ["56", "Ringed sky"],
];
let wall = 0;
let preset = "";                          // empty: Matugen
let light = false;
let wallJob = 0;

async function showWallpaper(x, y) {
  const job = ++wallJob;
  const img = new Image();
  img.alt = "";
  img.src = `walls/${WALLS[wall][0]}.webp`;
  try { await img.decode(); } catch { return; }
  if (job !== wallJob) return;            // a newer wallpaper was picked while this one loaded
  const walls = $(".walls");
  walls.append(img);
  if (!still()) {
    // awww's "grow" transition: the new wallpaper opens from where you clicked
    const at = `${x}px ${y}px`;
    try {
      await img.animate(
        { clipPath: [`circle(0 at ${at})`, `circle(${Math.hypot(innerWidth, innerHeight)}px at ${at})`] },
        { duration: 900, easing: "cubic-bezier(.5,0,.2,1)" },
      ).finished;
    } catch { /* cancelled by a newer job */ }
  }
  if (job !== wallJob) return;            // keep cleanup strictly owned by the latest finished job
  [...walls.children].slice(0, -1).forEach((o) => o.remove());
}

function paint(colors, isLight) {
  light = isLight;
  for (const [name, value] of Object.entries(colors)) root.style.setProperty(`--${name}`, value);
  root.style.colorScheme = isLight ? "light" : "dark";
  root.toggleAttribute("data-light", isLight);
  $("#mode").setAttribute("aria-pressed", isLight);
  $("#mode").setAttribute("aria-label", isLight ? "Dark mode" : "Light mode");
  $(".theme-name").textContent = preset || "Matugen";
  $("#open-themes").setAttribute("aria-label", `Theme: ${preset || "Matugen"}. Click to open theme picker`);
  markActive();
  markTheme();
  readWaveColor();
}
function usePreset(id) {
  if (!PRESETS[id]) return false;
  preset = id;
  paint(PRESETS[id].colors, PRESETS[id].light);
  return true;
}
function useMatugen(toLight = light) {
  preset = "";
  paint(MATUGEN[WALLS[wall][0]][toLight ? "light" : "dark"], toLight);
}
function toggleMode() {
  const pair = (light ? DARK_OF : LIGHT_OF)[preset];
  if (pair) usePreset(pair);
  else useMatugen(!light);
  osd(light ? "Light mode" : "Dark mode");
}
function setWall(i, e) {
  wall = (i + WALLS.length) % WALLS.length;
  markWall();
  showWallpaper(e?.clientX || innerWidth / 2, e?.clientY || innerHeight / 2);
  useMatugen();
  if (locked) $("#lock-bg").style.backgroundImage = `url(walls/${WALLS[wall][0]}.webp)`;
  osd(WALLS[wall][1]);
}

function markWall() {
  $$("[data-wall]").forEach((b) => b.setAttribute("aria-pressed", Number(b.dataset.wall) === wall));
  root.style.setProperty("--wall", `url("${new URL(`walls/${WALLS[wall][0]}.webp`, location.href)}")`);
}

let osdTimer;
function osd(text, pct = null) {
  const el = $("#osd");
  $("#osd-text").textContent = text;
  const bar = $("#osd-bar");
  if (typeof pct === "number") {
    bar.hidden = false;
    $("#osd-fill").style.width = `${Math.max(0, Math.min(100, pct))}%`;
  } else {
    bar.hidden = true;
  }
  el.classList.add("on");
  clearTimeout(osdTimer);
  osdTimer = setTimeout(() => el.classList.remove("on"), 1500);
}

function wallThumbs(host) {
  WALLS.forEach(([id, name], i) => {
    const b = document.createElement("button");
    b.style.backgroundImage = `url(thumbs/${id}.webp)`;
    b.setAttribute("aria-label", name);
    b.dataset.wall = i;
    b.onclick = (e) => setWall(i, e);
    host.append(b);
  });
  markWall();
}
wallThumbs($("#thumbs"));
$("#next-wall").onclick = (e) => setWall(wall + 1, e);
$("#open-themes").onclick = () => {
  if (popup === "launcher" && mode === "theme") show();
  else { show("launcher"); setMode("theme"); }
};
$("#mode").onclick = toggleMode;

/* ---- Volume OSD (matches VolumeOsd.qml feel) ---- */
let vol = 50;
let muted = false;
function setVolume(next, toggleMute = false) {
  if (toggleMute) muted = !muted;
  else { muted = false; vol = Math.max(0, Math.min(100, next)); }
  const eff = muted ? 0 : vol;
  syncAudioVolume();
  $("#vol-pct").textContent = muted ? "MUTE" : `${vol}%`;
  $("#bar-vol use").setAttribute("href", eff === 0 ? "#i-vol-mute" : "#i-vol");
  $("#bar-vol").setAttribute("aria-label", muted ? "Volume muted, click to unmute" : `Volume ${vol}%, scroll to adjust`);
  osd(muted ? "Muted" : `Volume · ${vol}%`, eff);
}
$("#bar-vol").onclick = () => setVolume(vol, true);
$("#bar-vol").addEventListener("wheel", (e) => {
  e.preventDefault();
  e.stopPropagation();
  setVolume(vol + (e.deltaY < 0 ? 5 : -5));
}, { passive: false });

/* ---- Workspaces: one wheel gesture or key press moves one workspace ---- */
const spaces = $("#spaces");
const sections = $$(".space");
const POPUP = { 2: "island", 3: "launcher" };   // the popup a workspace is about
let current = 1;                                // the one on screen
let aim = 1;                                    // the one we are scrolling to
let steer = 0;                                  // set while a key or a click is doing the scrolling

const popupOf = (n) => (onWs(n).some((w) => !w.home) ? null : POPUP[n]);   // never on top of your apps

function goTo(n, instant = still()) {
  aim = Math.min(Math.max(n, 1), sections.length);
  const left = (aim - 1) * innerWidth;
  steer = instant || Math.abs(spaces.scrollLeft - left) < 2 ? 0 : aim;
  spaces.scrollTo({ left, behavior: instant ? "instant" : "smooth" });
}
function onWorkspace(n) {
  current = n;
  root.dataset.on = n;
  syncFull();
  if (n === aim) setActive(latest(n));
  $$(".ws").forEach((a) => markCurrent(a, Number(a.dataset.ws) === n));
  const last = n === sections.length;
  $("#go use").setAttribute("href", last ? "#i-left" : "#i-right");
  $("#go-lbl").textContent = last ? "Back" : "Next";
  $("#go").dataset.tip = last ? "Previous workspace" : "Next workspace";
  $("#go").dataset.kbd = last ? "←" : "→";
  $("#go").setAttribute("aria-label", last ? "Previous workspace" : "Next workspace");
  history.replaceState(null, "", `#${sections[n - 1].id}`);
  show(n === aim ? popupOf(n) : null);          // nothing pops up on a workspace we only pass
  changed();
}
const io = new IntersectionObserver((entries) => {
  if (zoomed) return;
  for (const e of entries) {
    const n = Number(e.target.dataset.n);
    if (e.isIntersecting && n !== current) onWorkspace(n);
  }
}, { root: spaces, threshold: 0.6 });
spaces.addEventListener("scrollend", () => {    // a swipe has no aim until it lands
  if (zoomed) return;
  const n = Math.round(spaces.scrollLeft / spaces.clientWidth) + 1;
  if (steer && n !== steer) return goTo(steer, true);   // something cut the scroll short
  steer = 0;
  const swiped = aim !== n;
  aim = n;
  if (n !== current) onWorkspace(n);
  else if (swiped) { show(popupOf(n)); setActive(latest(n)); }
});
let tabbing = false;                            // Tab can walk into the next workspace: go there with it
addEventListener("keydown", (e) => {
  if (e.key !== "Tab") return;
  tabbing = true;
  setTimeout(() => (tabbing = false));
}, true);
spaces.addEventListener("focusin", (e) => {
  const n = Number(e.target.closest(".space")?.dataset.n);
  if (tabbing && !zoomed && n && n !== aim) goTo(n);
});
addEventListener("click", (e) => {
  const a = e.target.closest('a[href^="#"]');
  if (!a) return;
  e.preventDefault();
  const n = sections.findIndex((s) => `#${s.id}` === a.hash) + 1;
  if (zoomed) setOverview(false, n);
  else if (a.matches(".ws")) goTo(n);
  else visit(n);
});

let lastWheel = 0;
addEventListener("wheel", (e) => {
  if (Math.abs(e.deltaX) > Math.abs(e.deltaY)) steer = 0;
  if (locked || zoomed || e.ctrlKey || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
  if (e.target.closest("#results, .drawer, #bar-vol, .power, .placed .scrolls")) return;
  const s = sections[current - 1];
  const room = e.deltaY > 0 ? s.scrollHeight - s.clientHeight - s.scrollTop : s.scrollTop;
  if (room > 1) return;
  e.preventDefault();
  if (Math.abs(e.deltaY) < 4) return;
  const sameGesture = e.timeStamp - lastWheel < 150;
  lastWheel = e.timeStamp;
  if (!sameGesture) goTo(aim + Math.sign(e.deltaY));
}, { passive: false });

/* ---- Popups: one at a time, like the real shell ---- */
const clock = $("#clock");
const panel = $("#panel");
const launcher = $("#launcher");
let popup = null;
let byHover = false;
let leaveTimer;

function show(name = null) {
  popup = name;
  byHover = false;
  panel.classList.toggle("open", name === "island");
  launcher.classList.toggle("open", name === "launcher");
  clock.setAttribute("aria-expanded", name === "island");
  clock.setAttribute("aria-label", name === "island" ? "Close Dynamic Island" : "Open Dynamic Island");
  if (name === "launcher") setMode(current === 3 ? "theme" : "apps");
  else if (document.activeElement === query) query.blur();
  syncDock();
}
const toggle = (name) => show(popup === name ? null : name);

clock.onclick = () => (byHover ? (byHover = false) : toggle("island"));
for (const el of [clock, panel]) {
  el.addEventListener("pointerenter", (e) => {
    if (e.pointerType !== "mouse" || locked || dragging) return;
    clearTimeout(leaveTimer);
    if (popup !== "island") { show("island"); byHover = true; }
  });
  el.addEventListener("pointerleave", () => {
    leaveTimer = setTimeout(() => byHover && show(popupOf(current)), 280);
  });
}
spaces.addEventListener("pointerdown", () => {
  closeCtx();
  if (popup && popup !== popupOf(current)) show(popupOf(current));
});
new ResizeObserver(() => root.style.setProperty("--island-h", `${panel.offsetHeight}px`)).observe(panel);

/* ---- Slide-down Scratchpads: kitty-scratch (R) & look.lua live editor (E) ---- */
const drawers = { term: false, editor: false };
const termEl = $("#drawer-term");
const editorEl = $("#drawer-editor");

function setDrawer(name, on) {
  drawers[name] = on;
  const el = name === "term" ? termEl : editorEl;
  el.classList.toggle("open", on);
  el.setAttribute("aria-hidden", String(!on));
  if (!on && el.contains(document.activeElement)) document.activeElement.blur();
  if (on && zoomed) setOverview(false);
  if (on && matchMedia("(hover: hover)").matches) {
    setTimeout(() => drawers[name] && (name === "term" ? scratch.input : lookText).focus({ preventScroll: true }), 140);
  }
  syncDock();
}
function toggleDrawer(name) {
  setDrawer(name, !drawers[name]);
}
$$(".drawer-close").forEach((b) => (b.onclick = () => setDrawer(b.dataset.close, false)));

/* look.lua: type in it or use the sliders, the desktop follows either way */
const LOOK = { radius: 20, alpha: 94, border: 2, gapsIn: 5, gapsOut: 12, wavePos: "top", floatNew: false };
const look = { ...LOOK };
const LOOK_KEYS = {                              // name in look.lua -> [ours, min, max, scale]
  gaps_in: ["gapsIn", 0, 30, 1], gaps_out: ["gapsOut", 0, 80, 1], border_size: ["border", 0, 10, 1],
  rounding: ["radius", 0, 40, 1], active_opacity: ["alpha", 60, 100, 100],
};
const lookText = $("#lua-text");
const lookSource = () => `-- ~/.config/hypr/look.lua
-- Change a number. The desktop reloads as you type.
hl.config({
  general = {
    gaps_in     = ${look.gapsIn},
    gaps_out    = ${look.gapsOut},
    border_size = ${look.border},
    layout      = "dwindle",
  },
  decoration = {
    rounding       = ${look.radius},
    active_opacity = ${(look.alpha / 100).toFixed(2)},
  },
})
`;
/* One pass of colour for lua, conf, toml and json: comment, string, keyword, number, key */
function paintCode(src, name) {
  if (/\.md$/.test(name)) return esc(src);
  const comment = /\.lua$/.test(name) ? "--[^\\n]*" : /\.jsonc$/.test(name) ? "\\/\\/[^\\n]*" : "#[^\\n]*";
  const re = new RegExp(`(${comment})|("(?:[^"\\\\\\n]|\\\\.)*"|'[^'\\n]*')|\\b(local|function|return|if|then|elseif|else|end|for|in|do|while|and|or|not|true|false|nil)\\b|\\b(\\d+(?:\\.\\d+)?)\\b|([A-Za-z_]\\w*)(?=\\s*=)`, "g");
  let out = "";
  let i = 0;
  for (const m of src.matchAll(re)) {
    const cls = ["lc", "ls", "lw", "ln", "lk"][m.slice(1).findIndex((x) => x !== undefined)];
    out += `${esc(src.slice(i, m.index))}<span class="${cls}">${esc(m[0])}</span>`;
    i = m.index + m[0].length;
  }
  return out + esc(src.slice(i));
}
const paintLook = () => { $("#lua-code").innerHTML = `${paintCode(lookText.value, "look.lua")}\n`; };
function readLook(text) {
  const next = {};
  for (const [i, row] of text.split("\n").entries()) {
    const m = row.replace(/--.*/, "").match(/^\s*(\w+)\s*=\s*([^,{}]*?)\s*,?\s*$/);
    if (!m || !(m[1] in LOOK_KEYS)) continue;
    const n = Number(m[2]);
    if (!m[2] || Number.isNaN(n)) return `look.lua:${i + 1}: ${m[1]} needs a number`;
    const [key, min, max, scale] = LOOK_KEYS[m[1]];
    next[key] = Math.min(max, Math.max(min, Math.round(n * scale)));
  }
  const bare = text.replace(/--.*/g, "").replace(/"[^"\n]*"/g, "");
  if (bare.split("{").length !== bare.split("}").length) return "look.lua: a brace is missing";
  Object.assign(look, next);
  return "";
}
lookText.addEventListener("input", () => {
  paintLook();
  const error = readLook(lookText.value);
  $("#cfg-error").textContent = error;
  $("#cfg-error").hidden = !error;               // Hyprland keeps the last good config too
  if (!error) applyLook(true);
});
const LOOK_UNIT = { alpha: "%" };
function applyLook(typed = false) {
  root.style.setProperty("--radius", `${look.radius}px`);
  root.style.setProperty("--win-alpha", `${look.alpha}%`);
  root.style.setProperty("--border-w", `${look.border}px`);
  $$("[data-look]").forEach((i) => { if (i.type === "checkbox") i.checked = look[i.dataset.look]; else i.value = look[i.dataset.look]; });
  $$("[data-look-val]").forEach((b) => { b.textContent = look[b.dataset.lookVal] + (LOOK_UNIT[b.dataset.lookVal] || "px"); });
  $$("[data-wavepos]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.wavepos === look.wavePos));
  const waveOn = look.wavePos !== "off";
  root.toggleAttribute("data-wave", waveOn);
  $('.tg[data-toggle="wave"]').setAttribute("aria-pressed", waveOn);
  canvas.classList.toggle("at-bottom", look.wavePos === "bottom");
  sizeWave();
  if (!typed) { lookText.value = lookSource(); paintLook(); $("#cfg-error").hidden = true; }
  tileAll(false);
}
function toggleOpacity() {
  look.alpha = look.alpha > 86 ? 82 : 94;
  applyLook();
  osd(`Opacity · ${look.alpha}%`, look.alpha);
}
addEventListener("input", (e) => {
  const i = e.target.closest?.("[data-look]");
  if (!i) return;
  look[i.dataset.look] = i.type === "checkbox" ? i.checked : Number(i.value);
  applyLook();
});
addEventListener("click", (e) => {
  const b = e.target.closest?.("[data-wavepos]");
  if (!b) return;
  look.wavePos = b.dataset.wavepos;
  applyLook();
  osd({ bottom: "AudioWave · Dock", top: "AudioWave · Top", off: "AudioWave · Off" }[look.wavePos]);
});
$("#look-reset").onclick = () => {
  Object.assign(look, LOOK);
  applyLook();
  osd("look.lua reset");
};

/* ---- Safe inline calculator for Launcher (no eval) ---- */
function evalMath(expr) {
  const s = expr.replace(/\s+/g, "");
  if (!/^[\d.+\-*/()%^]+$/.test(s) || !/[+\-*/%^]/.test(s)) return null;
  let i = 0;
  function parseExpr() {
    let v = parseTerm();
    while (s[i] === "+" || s[i] === "-") { const op = s[i++]; const r = parseTerm(); v = op === "+" ? v + r : v - r; }
    return v;
  }
  function parseTerm() {
    let v = parsePow();
    while (s[i] === "*" || s[i] === "/" || s[i] === "%") {
      const op = s[i++]; const r = parsePow();
      v = op === "*" ? v * r : op === "/" ? v / r : v % r;
    }
    return v;
  }
  function parsePow() {
    let v = parseUnary();
    if (s[i] === "^") { i++; v = Math.pow(v, parsePow()); }
    return v;
  }
  function parseUnary() {
    if (s[i] === "+") { i++; return parseUnary(); }
    if (s[i] === "-") { i++; return -parseUnary(); }
    if (s[i] === "(") {
      i++; const v = parseExpr();
      if (s[i++] !== ")") return NaN;
      return v;
    }
    const start = i;
    while (i < s.length && /[\d.]/.test(s[i])) i++;
    if (i === start) return NaN;
    return Number(s.slice(start, i));
  }
  const res = parseExpr();
  if (i !== s.length || !Number.isFinite(res)) return null;
  return Number(res.toFixed(8)).toString();
}

/* ---- Launcher ---- */
const CLONE = "git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git\ncd hyprland-lilzieus && ./install.sh";
const openExternal = (url) => () => { window.open(url, "_blank", "noopener,noreferrer"); };
const clip = (title, about, text = title) => ({ icon: "copy", title, about, tag: "COPY", run: () => copy(text) });
const MODES = {
  apps: {
    tag: "/", hint: "Search apps, open windows, or calculate…", get items() {
      const app = (id, about) => ({ icon: APPS[id].icon, title: APPS[id].title, about, tag: "APP", run: () => openApp(id) });
      return [
        ...wins.filter((w) => !w.home).map((w) => ({ icon: w.icon, title: w.title, about: "Open window", tag: `WS ${w.ws}`, run: () => focusWin(w) })),
        app("kitty", "Terminal"),
        app("browser", "Reads the project docs"),
        app("files", "Browse the config files"),
        app("settings", "Look, themes and keybinds"),
        app("btop", "What this desktop is running"),
        app("cava", "Audio bars"),
        app("cmatrix", "Falling letters"),
        { icon: "term", title: "kitty-scratch", about: "Drop-down terminal", tag: "R", run: () => toggleDrawer("term") },
        { icon: "code", title: "look.lua", about: "Edit gaps, rounding and opacity", tag: "E", run: () => toggleDrawer("editor") },
        { icon: "grid", title: "Overview", about: "Every workspace at once", tag: "G", run: () => setOverview(true) },
        { icon: "lock", title: "Lock screen", about: "Any password works", tag: "L", run: () => openLock() },
        { icon: "power", title: "Power menu", about: "Shut down, reboot, suspend, log out", tag: "`", run: () => setPower(true) },
        { icon: "window", title: "Welcome", about: "What it is and how to install it", tag: "WS 1", run: () => visit(1) },
        { icon: "clock", title: "Dynamic Island", about: "Calendar, alerts, media and lyrics", tag: "WS 2", run: () => visit(2) },
        { icon: "theme", title: "Themes", about: "27 presets, or colours from the wallpaper", tag: "WS 3", run: () => visit(3) },
        { icon: "float", title: "Tiling", about: "How windows place themselves", tag: "WS 4", run: () => visit(4) },
        { icon: "down", title: "Install", about: "Choose options and copy the command", tag: "WS 5", run: () => visit(5) },
        { icon: "github", title: "GitHub", about: "Source code and releases", tag: "WEB", run: openExternal("https://github.com/lilzieusrye/hyprland-lilzieus") },
      ];
    },
  },
  clip: {
    tag: "CLIP", hint: "Search clipboard history…", items: [
      clip("git clone … && ./install.sh", "Download and install", CLONE),
      clip("./install.sh --dry-run", "List every change without making it"),
      clip("./install.sh --help", "Show all install options"),
      clip("./uninstall.sh --dry-run", "List what would be removed and put back"),
      clip("./uninstall.sh", "Remove it and put your old config back"),
    ],
  },
  theme: {
    tag: "THEME", hint: "Switch preset theme, dark/light, or Matugen…", items: [
      { icon: "half", title: "Toggle Dark / Light Mode", about: "Flip current appearance between dark and light", tag: "MODE", run: toggleMode },
      { icon: "image", title: "Auto: Matugen From Wallpaper", about: "Generate palette from current wallpaper", tag: "AUTO", run: () => { useMatugen(); osd("Matugen"); }, active: () => !preset },
      ...Object.entries(PRESETS).map(([id, p]) => ({
        icon: "theme", title: id, about: p.about, tag: "PRESET", colors: p.colors, run: () => { usePreset(id); osd(id); }, active: () => preset === id,
      })),
    ],
  },
};
const query = $("#q");
const list = $("#results");
let mode = "";
let shown = [];
let picked = 0;

function setMode(name) {
  if (mode === name && !query.value) return pick(0);
  mode = name;
  $$(".l-tabs button").forEach((b) => b.setAttribute("aria-pressed", b.dataset.mode === name));
  $("#l-tag").textContent = MODES[name].tag;
  query.placeholder = MODES[name].hint;
  query.value = "";
  search();
}
function search() {
  const raw = query.value.trim();
  const q = raw.toLowerCase();
  shown = MODES[mode].items.filter((it) => `${it.title} ${it.about}`.toLowerCase().includes(q));
  if (mode === "apps" && raw) {
    const val = evalMath(raw);
    if (val !== null) {
      shown.unshift({ icon: "calc", title: `= ${val}`, about: `${raw} — press Enter to copy`, tag: "CALC", run: () => copy(val) });
    }
  }
  $("#l-count").textContent = shown.length === 1 ? "1 item" : `${shown.length} items`;
  list.replaceChildren(...shown.map((it, i) => {
    const li = document.createElement("li");
    li.id = `r${i}`;
    li.role = "option";
    li.setAttribute("aria-label", `${it.title}, ${it.about}, ${it.tag}`);
    li.innerHTML = `<span class="l-icon"><svg><use href="#i-${it.icon}"/></svg></span><span class="l-text"><b></b><small></small></span><span class="l-badge"></span>`;
    li.querySelector("b").textContent = it.title;
    li.querySelector("small").textContent = it.about;
    li.querySelector(".l-badge").textContent = it.tag;
    if (it.colors) li.firstChild.style.cssText = `background:${it.colors.bg};color:${it.colors.accent}`;
    li.onclick = () => { pick(i); run(); };
    return li;
  }));
  if (!shown.length) list.innerHTML = '<li class="l-none" role="option" aria-disabled="true">No match. Try a shorter word.</li>';
  list.scrollTop = 0;
  markActive();
  pick(0);
}
function pick(i) {
  if (!shown.length) return query.removeAttribute("aria-activedescendant");
  picked = (i + shown.length) % shown.length;
  [...list.children].forEach((li, n) => li.setAttribute("aria-selected", n === picked));
  query.setAttribute("aria-activedescendant", `r${picked}`);
  list.children[picked].scrollIntoView({ block: "nearest" });
}
function run() {
  const it = shown[picked];
  if (!it) return;
  if (mode === "apps") show();
  it.run();
}
function markActive() {
  shown.forEach((it, i) => markCurrent(list.children[i], !!it.active?.()));
}
function launcherKey(key) {
  if (key === "ArrowDown") pick(picked + 1);
  else if (key === "ArrowUp") pick(picked - 1);
  else if (key === "Enter") run();
  else return false;
  return true;
}
query.oninput = search;
$$(".l-tabs button").forEach((b) => (b.onclick = () => setMode(b.dataset.mode)));

/* ---- Clock & Calendar ---- */
const two = (n) => String(n).padStart(2, "0");
function tick() {
  const d = new Date();
  const hm = `${two(d.getHours())}:${two(d.getMinutes())}`;
  $(".t-short").textContent = hm;
  $(".t-long").textContent = hm;
  $("#lock-time").textContent = hm;
  $(".t-sec").textContent = `:${two(d.getSeconds())}`;
  $(".d-short").textContent = `${d.toLocaleDateString("en", { weekday: "short" })}, ${two(d.getDate())}/${two(d.getMonth() + 1)}`;
  $(".is-date").textContent = d.toLocaleDateString("en", { weekday: "short", month: "short", day: "numeric" });
  $("#lock-date").textContent = d.toLocaleDateString("en", { weekday: "long", day: "numeric", month: "long", year: "numeric" });
}
tick();
setInterval(tick, 1000);

let monthShift = 0;
function calendar() {
  const now = new Date();
  const first = new Date(now.getFullYear(), now.getMonth() + monthShift, 1);
  $("#cal-title").textContent = first.toLocaleDateString("en", { month: "long", year: "numeric" });
  const start = new Date(first);
  start.setDate(1 - ((first.getDay() + 6) % 7));
  const body = $("#cal-body");
  body.replaceChildren();
  for (let w = 0; w < 6; w++) {
    const tr = body.insertRow();
    tr.className = "other";
    for (let i = 0; i < 7; i++) {
      const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + i);
      const td = tr.insertCell();
      td.innerHTML = `<span>${d.getDate()}</span>`;
      if (d.getMonth() !== first.getMonth()) td.className = "out";
      if (d.toDateString() === now.toDateString()) { td.className = "today"; td.setAttribute("aria-current", "date"); tr.className = ""; }
    }
  }
}
calendar();
$("#cal-prev").onclick = () => { monthShift--; calendar(); };
$("#cal-next").onclick = () => { monthShift++; calendar(); };

function countNotes() {
  const n = $$("#notes li").length;
  const quiet = "dnd" in root.dataset;
  $("#note-count").textContent = quiet || !n ? "" : n;
  $("#notes").hidden = quiet;
  $(".notes-empty").hidden = !quiet && n > 0;
  $(".notes-empty").textContent = quiet ? "Quiet is on. New alerts wait here." : "Nothing new.";
}
$("#notes").addEventListener("click", (e) => { e.target.closest("button")?.closest("li").remove(); countNotes(); });
countNotes();
function notify(title, text, run) {
  const li = document.createElement("li");
  li.innerHTML = '<div><strong></strong><p></p></div><button class="ib"><svg><use href="#i-x"/></svg></button>';
  li.querySelector("strong").textContent = title;
  li.querySelector("p").textContent = text;
  li.querySelector("button").setAttribute("aria-label", `Dismiss ${title}`);
  $("#notes").prepend(li);
  countNotes();
  if ("dnd" in root.dataset) return;
  const toast = document.createElement("button");
  toast.className = "toast";
  toast.innerHTML = "<strong></strong><span></span>";
  toast.firstChild.textContent = title;
  toast.lastChild.textContent = text;
  const close = () => { toast.classList.remove("on"); setTimeout(() => toast.remove(), 300); };
  toast.onclick = () => { close(); li.remove(); countNotes(); run?.(); };
  $("#toasts").prepend(toast);
  requestAnimationFrame(() => toast.classList.add("on"));
  setTimeout(close, 9000);
}
const clearToasts = () => $$(".toast").forEach((t) => t.remove());
addEventListener("touchstart", () => (steer = 0), { passive: true });

root.dataset.wave = "";
$$(".tg").forEach((b) => b.addEventListener("click", () => {
  const on = b.getAttribute("aria-pressed") !== "true";
  b.setAttribute("aria-pressed", on);
  root.toggleAttribute(`data-${b.dataset.toggle}`, on);
  if (b.dataset.toggle === "wave") {
    look.wavePos = on ? (look.wavePos === "off" ? "top" : look.wavePos) : "off";
    applyLook();
  }
  countNotes();
  wake();
}));

/* ---- Player: 3 Spotify previews + Web Audio spectrum ---- */
const TRACKS = [
  {
    title: "get away (Ultra Slowed)",
    artist: "dxxm, Raingen",
    preview: "https://p.scdn.co/mp3-preview/a9369305e3717323710173d30839b60df3c2ee42",
    cover: "https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e02905adce4e0d9e23e6c46b663",
    spotify: "https://open.spotify.com/track/2SKprnEy7XURcCTQjKzbQH",
  },
  {
    title: "STRUCT - Slowed",
    artist: "UdieNnx",
    preview: "https://p.scdn.co/mp3-preview/612dd418ff27185dea3a1ca377658a63e454a8d0",
    cover: "https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e02b15c0c5096e99e248d8d8853",
    spotify: "https://open.spotify.com/track/0qu88DVMYHhR64V2rsSdHF",
  },
  {
    title: "AKAI - Slowed",
    artist: "UdieNnx, HXVSAGE, Mc Luizinho",
    preview: "https://p.scdn.co/mp3-preview/363d7f0122baba575590d2a35569207d98447396",
    cover: "https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e024075831fe9397a5d757cfea7",
    spotify: "https://open.spotify.com/track/4Td5Zqi4XzkMdesiBJRZTh",
  },
];
const TRACK_LEN = 30;
const audio = new Audio();
audio.crossOrigin = "anonymous";
audio.preload = "none";
audio.loop = true;
let trackIdx = 0;
let loadedIdx = -1;
let playing = false;
let seeking = false;
let switching = false;
let trackPos = 0;
let lastAudioTime = null;
let pendingSeek = null;
let audioCtx = null;
let gainNode = null;
let analyser = null;
let freqData = null;
let spectrumLive = false;
const seek = $("#seek");

function syncAudioVolume() {
  const fade = trackPos > TRACK_LEN - 0.35 ? Math.max(0, (TRACK_LEN - trackPos) / 0.35) : 1;
  const gain = (muted ? 0 : vol / 100) * fade;
  if (gainNode) {
    gainNode.gain.value = gain;
    audio.muted = false;
    audio.volume = 1;
  } else {
    audio.muted = muted;
    audio.volume = gain;
  }
}
syncAudioVolume();

function ensureAudioGraph() {
  if (audioCtx) {
    if (audioCtx.state === "suspended") audioCtx.resume().catch(() => {});
    return;
  }
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) return;
  try {
    audioCtx = new AC();
    const src = audioCtx.createMediaElementSource(audio);
    gainNode = audioCtx.createGain();
    analyser = audioCtx.createAnalyser();
    analyser.fftSize = 256;
    analyser.smoothingTimeConstant = 0.78;
    analyser.minDecibels = -85;
    analyser.maxDecibels = -12;
    src.connect(gainNode);
    gainNode.connect(analyser);
    analyser.connect(audioCtx.destination);
    freqData = new Uint8Array(analyser.frequencyBinCount);
    syncAudioVolume();
  } catch {
    gainNode = null;
    analyser = null;
    freqData = null;
  }
}

function loadCurrentAudio() {
  if (loadedIdx === trackIdx && audio.src) return;
  switching = true;
  loadedIdx = trackIdx;
  audio.src = TRACKS[trackIdx].preview;
  switching = false;
}

function readSpectrum(u) {
  if (!spectrumLive || !freqData) return null;
  const maxBin = Math.max(1, Math.floor(freqData.length * 0.65));
  const idx = Math.min(maxBin - 1, Math.floor(Math.pow(Math.max(0, Math.min(1, u)), 1.35) * maxBin));
  const prev = freqData[Math.max(0, idx - 1)];
  const cur = freqData[idx];
  const next = freqData[Math.min(maxBin - 1, idx + 1)];
  return (prev * 0.25 + cur * 0.5 + next * 0.25) / 255;
}

const fmtTime = (s) => {
  const n = Math.max(0, Math.floor(Number.isFinite(s) ? s : 0));
  return `${Math.floor(n / 60)}:${two(n % 60)}`;
};

TRACKS.forEach((tr, i) => {
  const li = document.createElement("li");
  const b = document.createElement("button");
  b.type = "button";
  b.innerHTML = '<span class="tr-n"></span><span class="tr-name"></span><span class="tr-by"></span>';
  b.querySelector(".tr-n").textContent = String(i + 1);
  b.querySelector(".tr-name").textContent = tr.title;
  b.querySelector(".tr-by").textContent = tr.artist;
  b.onclick = () => (i === trackIdx && playing ? setPlaying(false) : selectTrack(i, true));
  li.append(b);
  $("#tracks").append(li);
});

function syncPlayUI() {
  const tr = TRACKS[trackIdx];
  const icon = playing ? "#i-pause" : "#i-play";
  const lbl = playing ? "Pause" : "Play";
  $("#play").setAttribute("aria-label", lbl);
  $("#play use").setAttribute("href", icon);
  $("#bar-media").setAttribute("aria-label", `${lbl} ${tr.title}`);
  $("#bar-media use").setAttribute("href", icon);
  $("#lock-play").setAttribute("aria-label", `${lbl} ${tr.title}`);
  $("#lock-play use").setAttribute("href", icon);
  if ("mediaSession" in navigator) navigator.mediaSession.playbackState = playing ? "playing" : "paused";
}

function selectTrack(idx, autoPlay = false, announce = false) {
  trackIdx = (idx + TRACKS.length) % TRACKS.length;
  const tr = TRACKS[trackIdx];
  trackPos = 0;
  lastAudioTime = null;
  pendingSeek = null;
  spectrumLive = false;
  if (loadedIdx !== trackIdx) {
    switching = true;
    audio.pause();
    loadedIdx = -1;
    switching = false;
  }
  seek.max = TRACK_LEN;
  seek.value = 0;
  $("#track-time").textContent = `0:00 / ${fmtTime(TRACK_LEN)}`;
  $("#track-cover").src = tr.cover;
  $("#track-title").textContent = tr.title;
  $("#track-artist").textContent = tr.artist;
  $("#track-link").href = tr.spotify;
  $("#bar-track").textContent = tr.title;
  $("#lock-track").textContent = `${tr.title} · ${tr.artist}`;
  $$("#tracks button").forEach((b, n) => markCurrent(b, n === trackIdx));
  if ("mediaSession" in navigator) {
    try {
      navigator.mediaSession.metadata = new MediaMetadata({
        title: tr.title,
        artist: tr.artist,
        artwork: [{ src: tr.cover, sizes: "300x300", type: "image/jpeg" }],
      });
    } catch { /* unsupported metadata */ }
  }
  if (autoPlay) setPlaying(true);
  else { playing = false; syncAudioVolume(); syncPlayUI(); }
  if (announce) osd(tr.title);
}

function advanceTrackPos() {
  if (!playing || audio.paused || audio.seeking || seeking || switching) return;
  const cur = audio.currentTime;
  const dur = audio.duration;
  if (lastAudioTime !== null) {
    let d = cur - lastAudioTime;
    if (d < 0 && Number.isFinite(dur) && dur > 0) d = (dur - lastAudioTime) + cur;
    if (d > 0 && d <= Math.max(5, Number.isFinite(dur) ? dur : TRACK_LEN)) trackPos += d;
  }
  lastAudioTime = cur;
  if (trackPos >= TRACK_LEN) {
    selectTrack(trackIdx + 1, true);
    return;
  }
  if (trackPos > TRACK_LEN - 0.45) syncAudioVolume();
  seek.value = trackPos;
  $("#track-time").textContent = `${fmtTime(trackPos)} / ${fmtTime(TRACK_LEN)}`;
}

function setPlaying(on) {
  playing = on;
  syncPlayUI();
  if (on) {
    loadCurrentAudio();
    ensureAudioGraph();
    syncAudioVolume();
    lastAudioTime = audio.readyState >= 1 ? audio.currentTime : null;
    const req = audio.play();
    if (req?.catch) {
      req.catch((err) => {
        if (err?.name === "AbortError") return;
        playing = false;
        spectrumLive = false;
        syncPlayUI();
        osd("Click Play to start audio");
      });
    }
  } else {
    audio.pause();
    lastAudioTime = null;
    spectrumLive = false;
  }
  wake();
}

audio.addEventListener("loadedmetadata", () => {
  if (pendingSeek !== null) {
    const dur = audio.duration;
    const target = Number.isFinite(dur) && dur > 0 ? pendingSeek % dur : pendingSeek;
    audio.currentTime = target;
    lastAudioTime = null;
    pendingSeek = null;
  } else {
    lastAudioTime = audio.currentTime;
  }
  $("#track-time").textContent = `${fmtTime(trackPos)} / ${fmtTime(TRACK_LEN)}`;
});
audio.addEventListener("timeupdate", advanceTrackPos);
audio.addEventListener("ended", () => {
  if (!playing) return;
  if (trackPos >= TRACK_LEN - 0.5) selectTrack(trackIdx + 1, true);
  else { audio.currentTime = 0; lastAudioTime = 0; audio.play().catch(() => {}); }
});
audio.addEventListener("pause", () => {
  if (switching || audio.ended || !playing) return;
  playing = false;
  lastAudioTime = null;
  spectrumLive = false;
  syncPlayUI();
});
audio.addEventListener("error", () => {
  if (!playing) return;
  playing = false;
  lastAudioTime = null;
  spectrumLive = false;
  syncPlayUI();
  osd("Preview unavailable — open on Spotify");
});

$("#play").onclick = () => setPlaying(!playing);
$("#bar-media").onclick = () => setPlaying(!playing);
$("#lock-play").onclick = () => setPlaying(!playing);
$("#prev").onclick = () => selectTrack(trackIdx - 1, playing, true);
$("#next").onclick = () => selectTrack(trackIdx + 1, playing, true);
$("#lock-prev").onclick = () => selectTrack(trackIdx - 1, playing, true);
$("#lock-next").onclick = () => selectTrack(trackIdx + 1, playing, true);
seek.addEventListener("pointerdown", () => { seeking = true; });
addEventListener("pointerup", () => { seeking = false; });
addEventListener("pointercancel", () => { seeking = false; });
seek.oninput = () => {
  const t = Math.min(TRACK_LEN - 0.1, Math.max(0, Number(seek.value)));
  trackPos = t;
  $("#track-time").textContent = `${fmtTime(t)} / ${fmtTime(TRACK_LEN)}`;
  syncAudioVolume();
  loadCurrentAudio();
  if (audio.readyState >= 1) {
    const dur = audio.duration;
    const target = Number.isFinite(dur) && dur > 0 ? t % dur : t;
    audio.currentTime = target;
    lastAudioTime = null;
  } else {
    pendingSeek = t;
  }
};
seek.onchange = () => { seeking = false; };
if ("mediaSession" in navigator) {
  try {
    navigator.mediaSession.setActionHandler("play", () => setPlaying(true));
    navigator.mediaSession.setActionHandler("pause", () => setPlaying(false));
    navigator.mediaSession.setActionHandler("previoustrack", () => selectTrack(trackIdx - 1, playing, true));
    navigator.mediaSession.setActionHandler("nexttrack", () => selectTrack(trackIdx + 1, playing, true));
  } catch { /* unsupported handlers */ }
}
selectTrack(0, false);

/* ---- AudioWave: hangs from top edge OR rises from bottom parting around the Notch Dock ---- */
const canvas = $("#wave");
const ctx = canvas.getContext("2d");
const dockEl = $("#dock");
let waveColor;
let level = 0;
let frame = 0;
let lastT = 0;

function readWaveColor() {
  waveColor = getComputedStyle(root).getPropertyValue("--text").trim();
  wake();
}
function sizeWave() {
  const r = Math.min(devicePixelRatio, 2);
  canvas.width = innerWidth * r;
  canvas.height = canvas.clientHeight * r;
  ctx.setTransform(r, 0, 0, r, 0, 0);
  wake();
}
function drawWave(t) {
  const w = innerWidth;
  const h = canvas.clientHeight;
  const step = 10;
  const mid = w / 2;
  const atBottom = look.wavePos === "bottom";
  const dr = atBottom ? dockEl.getBoundingClientRect() : null;
  ctx.clearRect(0, 0, w, h);
  ctx.globalAlpha = 0.78;
  ctx.fillStyle = waveColor;
  if (level < 0.01) return;
  for (let x = step / 2; x < w; x += step) {
    let notchMask = 1;
    if (dr) {
      const margin = 16;
      if (x >= dr.left - margin && x <= dr.right + margin) {
        const edgeDist = Math.min(x - (dr.left - margin), (dr.right + margin) - x);
        notchMask = Math.max(0, 1 - edgeDist / 22);
      }
    }
    if (notchMask <= 0.02) continue;
    const u = Math.abs(x - mid) / mid;
    const real = readSpectrum(u);
    const beat = 0.75 + 0.25 * Math.sin(t * 5.2);
    const fallback = (0.42 + 0.26 * Math.sin(u * 9 - t * 1.7) + 0.18 * Math.sin(u * 23 + t * 3.1) + 0.14 * Math.sin(u * 51 - t * 4.3)) * beat;
    const v = real !== null ? Math.max(0.06, real) : fallback;
    const bh = Math.max(2, v * level * h * notchMask);
    ctx.fillRect(x, atBottom ? h - bh : 0, 4, bh);
  }
}
const painters = new Map();                     // window -> what it draws each frame
const painting = () => !calm.matches && [...painters.keys()].some((w) => zoomed || w.ws === current);
function loop(now) {
  const dt = Math.min((now - lastT) / 1000, 0.1);
  lastT = now;
  if (playing && !audio.paused) {
    advanceTrackPos();
    if (analyser && freqData) {
      analyser.getByteFrequencyData(freqData);
      spectrumLive = freqData.some((v) => v > 2);
    }
  } else {
    spectrumLive = false;
  }
  const target = playing && "wave" in root.dataset && !still() ? 1 : 0;
  level += (target - level) * Math.min(1, dt * 6);
  drawWave(now / 1000);
  for (const [w, paintWin] of painters) if (zoomed || w.ws === current) paintWin(now / 1000, dt);
  frame = playing || level > 0.01 || painting() ? requestAnimationFrame(loop) : 0;
}
function wake() {
  if (frame || document.hidden) return;
  lastT = performance.now();
  frame = requestAnimationFrame(loop);
}
document.addEventListener("visibilitychange", () => {
  if (document.hidden) { cancelAnimationFrame(frame); frame = 0; } else wake();
});
addEventListener("resize", () => {
  sizeWave();
  tileAll(false);
  if (zoomed) ovSpots();
  else goTo(aim, true);
});

/* ---- Interactive Lock Screen (L) ---- */
let locked = false;
const lockEl = $("#lock");
const lockPass = $("#lock-pass");

function openLock() {
  closeCtx();
  locked = true;
  $("#lock-bg").style.backgroundImage = `url(walls/${WALLS[wall][0]}.webp)`;
  lockEl.classList.add("open");
  lockEl.setAttribute("aria-hidden", "false");
  lockPass.value = "";
  setTimeout(() => lockPass.focus({ preventScroll: true }), 120);
  syncDock();
}
function closeLock() {
  if (!locked) return;
  locked = false;
  lockEl.classList.remove("open");
  lockEl.setAttribute("aria-hidden", "true");
  lockPass.blur();
  osd("Unlocked");
  syncDock();
}
$("#lock-btn").onclick = openLock;
$("#lock-form").onsubmit = (e) => { e.preventDefault(); closeLock(); };

/* ---- Desktop Right-Click Context Menu ---- */
const ctxMenu = $("#ctx");
function openCtx(x, y) {
  ctxMenu.hidden = false;
  const r = ctxMenu.getBoundingClientRect();
  const lx = Math.min(x, innerWidth - r.width - 12);
  const ly = Math.min(y, innerHeight - r.height - 12);
  ctxMenu.style.left = `${Math.max(12, lx)}px`;
  ctxMenu.style.top = `${Math.max(12, ly)}px`;
}
function closeCtx() {
  ctxMenu.hidden = true;
}
addEventListener("contextmenu", (e) => {
  if (locked) return;
  if (e.target.closest("input, textarea, pre, code, a, .term-out")) return;
  e.preventDefault();
  openCtx(e.clientX, e.clientY);
});
addEventListener("pointerdown", (e) => {
  if (!ctxMenu.hidden && !e.target.closest("#ctx")) closeCtx();
});
ctxMenu.addEventListener("click", (e) => {
  const b = e.target.closest("button[data-ctx]");
  if (!b) return;
  closeCtx();
  act(b.dataset.ctx, e);
});
const ACTIONS = {
  launcher: () => KEYS.a(),
  term: () => toggleDrawer("term"),
  editor: () => toggleDrawer("editor"),
  island: () => toggle("island"),
  overview: () => setOverview(!zoomed),
  wall: (e) => setWall(wall + 1, e),
  themes: () => { show("launcher"); setMode("theme"); },
  mode: toggleMode,
  opacity: toggleOpacity,
  lock: () => openLock(),
  power: () => setPower(true),
  whole: () => wholeScreen(),
  step: () => goTo(current === sections.length ? aim - 1 : aim + 1),
};
function act(name, e) {
  if (name in APPS) openApp(name);
  else ACTIONS[name]?.(e);
}
addEventListener("click", (e) => {
  const b = e.target.closest?.("[data-open], [data-act]");
  if (b) act(b.dataset.open || b.dataset.act, e);
});

/* ---- Bottom Notch Dock sync & clicks ---- */
function syncDock() {
  const states = {
    launcher: popup === "launcher",
    term: drawers.term,
    editor: drawers.editor,
    island: popup === "island",
    overview: zoomed,
    lock: locked,
  };
  $$(".dock-btn[data-act]").forEach((b) => {
    const act = b.dataset.act;
    if (act in states) b.setAttribute("aria-pressed", String(!!states[act]));
  });
}
/* ---- Power menu (`) ---- */
const power = $("#power");
const off = $("#off");
function setPower(on) {
  closeCtx();
  if (on && popup) show();
  if (on && zoomed) setOverview(false);
  power.classList.toggle("open", on);
  power.setAttribute("aria-hidden", !on);
  if (on) power.querySelector("button").focus({ preventScroll: true });
  else if (power.contains(document.activeElement)) document.activeElement.blur();
}
const pause = (ms) => new Promise((r) => setTimeout(r, still() ? 0 : ms));
async function goDark(lines) {
  off.replaceChildren();
  off.classList.add("on");
  for (const l of lines) {
    await pause(260);
    const p = document.createElement("p");
    p.textContent = l;
    off.append(p);
  }
  await pause(500);
}
const STOPPING = ["Stopping Quickshell", "Stopping PipeWire", "Stopping Hyprland 0.57.2"];
function turnOn(label, run) {
  const b = document.createElement("button");
  b.className = "btn";
  b.textContent = label;
  b.onclick = run;
  off.replaceChildren(b);
  b.focus();
}
const boot = () => { history.replaceState(null, "", location.pathname); location.reload(); };
const POWER = {
  shutdown: async () => { await goDark(STOPPING); turnOn("Turn it on again", boot); },
  reboot: async () => { await goDark([...STOPPING, "Rebooting"]); boot(); },
  suspend: async () => { await goDark([]); openLock(); turnOn("Wake up", () => off.classList.remove("on")); },
  logout: () => openLock(),
};
power.addEventListener("click", (e) => {
  const b = e.target.closest("[data-power]");
  if (b || e.target === power) setPower(false);
  if (b) POWER[b.dataset.power]();
});

/* ---- Whole screen: there the browser can hand over the real SUPER key (Chrome, Edge) ---- */
let superKey = false;
async function wholeScreen() {
  if (document.fullscreenElement) return document.exitFullscreen();
  try {
    await root.requestFullscreen();
    await navigator.keyboard?.lock?.(["MetaLeft", "MetaRight"]);
    superKey = !!navigator.keyboard?.lock;
  } catch { osd("This browser blocked fullscreen"); }
}
document.addEventListener("fullscreenchange", () => { if (!document.fullscreenElement) superKey = false; });

/* ---- Install: copy, and the command you build ---- */
async function copy(text) {
  try { await navigator.clipboard.writeText(text); osd("Copied"); return true; } catch { osd("Copy was blocked, select the text instead"); return false; }
}
const flags = () => $$("#flags input:checked").map((i) => ` ${i.value}`).join("");
$("#flags").onchange = () => { $("#command").textContent = `./install.sh${flags()}`; };
$("#copy").onclick = () => copy(CLONE);
$("#copy-built").onclick = () => copy(CLONE + flags());

/* ---- Keyboard: the keys of keybinds.lua. Alone they work while you are not typing; with ALT, always ---- */
const KEYS = {
  a: () => {
    if (zoomed) setOverview(false);
    toggle("launcher");
    if (popup === "launcher" && matchMedia("(hover: hover)").matches) query.focus({ preventScroll: true });
  },
  t: () => openApp("kitty"),
  b: () => openApp("browser"),
  d: () => openApp("files"),
  s: () => openApp("settings"),
  q: () => closeWin(active),
  f: () => active && setFull(active),
  " ": () => toggleFloat(),
  n: () => toggle("island"),
  r: () => toggleDrawer("term"),
  e: () => toggleDrawer("editor"),
  g: () => setOverview(!zoomed),
  v: () => { show("launcher"); setMode("clip"); },
  l: () => openLock(),
  "`": () => setPower(!power.classList.contains("open")),
  o: toggleOpacity,
  w: () => setWall(wall + 1),
  ".": toggleMode,
  "-": () => setVolume(vol - 5),
  "=": () => setVolume(vol + 5),
  Escape: () => {
    if (!ctxMenu.hidden) closeCtx();
    else if (power.classList.contains("open")) setPower(false);
    else if (zoomed) setOverview(false);
    else if (popup) show();
    else if (drawers.term || drawers.editor) { setDrawer("term", false); setDrawer("editor", false); }
    else document.activeElement?.blur();
  },
};
const CODES = { Space: " ", Period: ".", Backquote: "`", Minus: "-", Equal: "=" };
const keyOf = (e) => CODES[e.code] || (/^(Key|Digit)(.)$/.exec(e.code)?.[2].toLowerCase() ?? e.key);

function onKey(e) {
  if (e.ctrlKey || e.isComposing || (e.metaKey && !superKey)) return;
  const mod = e.altKey || e.metaKey;             // stands in for SUPER
  const key = mod || e.shiftKey ? keyOf(e) : e.key.length === 1 ? e.key.toLowerCase() : e.key;
  if (off.classList.contains("on")) return;
  if (locked) {
    if (key === "Escape") { e.preventDefault(); closeLock(); }
    return;
  }
  const on = (sel) => e.target.closest?.(sel);
  if (!mod && popup === "launcher" && (e.target === query || !on("button, a, input, textarea, pre")) && launcherKey(key)) return e.preventDefault();
  if (!mod && on("input, textarea") && key !== "Escape") return;
  if (!mod && (key === " " || key === "Enter") && on("button, a, input")) return;
  const digit = /^[1-9]$/.test(key) ? Number(key) : 0;
  const dir = key.startsWith("Arrow") ? key.slice(5).toLowerCase() : "";
  let run;
  if (digit) run = digit <= sections.length && (() => (e.shiftKey ? sendTo(digit) : zoomed ? setOverview(false, digit) : goTo(digit)));
  else if (dir && zoomed) run = null;
  else if (dir && mod) run = () => snap(dir);
  else if (dir && e.shiftKey) run = () => focusDir(dir);
  else if (dir) run = !on("pre, .scrolls") && { left: () => goTo(aim - 1), right: () => goTo(aim + 1) }[dir];
  else run = !e.shiftKey && KEYS[key];
  if (!run || e.repeat) return;
  e.preventDefault();
  run();
}
addEventListener("keydown", onKey);
