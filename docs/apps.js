"use strict";
const DOCS = "docs.html";
const REPO = "https://github.com/lilzieusrye/hyprland-lilzieus";
const booted = Date.now();
const icon = (name) => `<svg><use href="#i-${name}"/></svg>`;

/* ---- The home folder: real config files from the repo (files.js) plus the wallpapers ---- */
const HOME = { dir: {} };
function addFile(path, leaf) {
  const parts = path.split("/");
  const name = parts.pop();
  let at = HOME;
  for (const p of parts) at = at.dir[p] ??= { dir: {} };
  at.dir[name] = leaf;
}
["Documents", "Downloads"].forEach((d) => { HOME.dir[d] = { dir: {} }; });
Object.entries(FILES).forEach(([path, text]) => addFile(path, { text }));
WALLS.forEach(([, name], i) => addFile(`Pictures/Wallpapers/${name.toLowerCase().replaceAll(" ", "-")}.webp`, { wall: i }));
addFile(".config/hypr/look.lua", { live: true });
["install.sh", "uninstall.sh"].forEach((n) => addFile(`hyprland-lilzieus/${n}`, { script: n }));

const tilde = (parts) => ["~", ...parts].join("/");
function resolve(cwd, path = "") {
  const out = path.startsWith("~") ? [] : [...cwd];
  for (const p of path.replace(/^~\/?/, "").split("/")) {
    if (p === "..") out.pop();
    else if (p && p !== ".") out.push(p);
  }
  return out;
}
const lookup = (parts) => parts.reduce((at, p) => (at?.dir && Object.hasOwn(at.dir, p) ? at.dir[p] : null), HOME);
const listDir = (node, all) => Object.keys(node.dir).filter((n) => all || !n.startsWith("."))
  .sort((a, b) => !!node.dir[b].dir - !!node.dir[a].dir || a.localeCompare(b));
const readFile = (leaf) => (leaf.live ? lookText.value : leaf.text);

/* ---- The shell: every kitty window gets its own, and so does the scratchpad ---- */
const say = (cls, text) => `<span class="${cls}">${esc(text)}</span>`;
function fastfetch() {
  const up = Math.floor((Date.now() - booted) / 60000);
  const row = (key, value, last) => ` ${last ? "└─" : "├─"} ${say("p3", key.padEnd(9))} ${esc(value)}`;
  const line = "─".repeat(12);
  return `<div class="ff"><img src="thumbs/${WALLS[wall][0]}.webp" alt=""><pre>┌${line} This screen ${line}
${row("Size", `${innerWidth}x${innerHeight}`)}
${row("Threads", String(navigator.hardwareConcurrency || "unknown"))}
${row("Uptime", up ? `${up} min` : "just started", true)}
┌${line} Software ${"─".repeat(15)}
${row("OS", "Ubuntu 26.04 LTS")}
${row("WM", "Hyprland 0.57.2 (Wayland)")}
${row("Shell", "Quickshell")}
${row("Theme", preset || "Matugen")}
${row("Wallpaper", WALLS[wall][1])}
${row("Terminal", "kitty", true)}
  ${["p1", "p2", "p3", "p4", "p5"].map((c) => `<span class="${c}">●</span>`).join(" ")}</pre></div>`;
}
const appCmd = (id, about) => ({ about, run: () => { openApp(id); } });
const CMDS = {
  help: { about: "this list", run: () => Object.entries(CMDS).filter(([, c]) => c.about).map(([n, c]) => `  ${say("th", n.padEnd(12))}${esc(c.about)}`).join("\n") },
  fastfetch: { about: "system summary", run: fastfetch },
  ls: { about: "list a folder (ls -a shows hidden files)", run: (t, args) => {
    const all = args.some((a) => /^-\w*a/.test(a));
    const path = args.find((a) => !a.startsWith("-"));
    const node = lookup(resolve(t.cwd, path));
    if (!node) return `ls: ${esc(path)}: no such file or folder`;
    if (!node.dir) return esc(path);
    return listDir(node, all).map((n) => (node.dir[n].dir ? say("th", `${n}/`) : esc(n))).join("  ") || say("td", "empty");
  } },
  cd: { about: "change folder", run: (t, [path = "~"]) => {
    const to = resolve(t.cwd, path);
    if (!lookup(to)?.dir) return `cd: no such folder: ${esc(path)}`;
    t.cwd = to;
    t.prompt();
  } },
  cat: { about: "print a file, for example cat keybinds.lua", run: (t, [path]) => {
    if (!path) return "Usage: cat &lt;file&gt;";
    const node = lookup(resolve(t.cwd, path));
    if (!node) return `cat: ${esc(path)}: no such file`;
    if (node.dir) return `cat: ${esc(path)}: is a folder`;
    if (node.wall !== undefined) return `That is a picture. Try ${say("th", `wall ${node.wall + 1}`)}.`;
    if (node.script) return `Read it on GitHub: <a href="${REPO}/blob/main/${node.script}" target="_blank" rel="noopener noreferrer">${node.script}</a>`;
    return paintCode(readFile(node), path);
  } },
  vim: { about: "open a file in the editor", run: (t, [path = "look.lua"]) => {
    const parts = resolve(t.cwd, path);
    const node = lookup(parts) || (path === "look.lua" ? { live: true } : null);
    if (!node || node.dir) return `vim: ${esc(path)}: no such file`;
    openNode(node, parts);
  } },
  theme: { about: "theme list, theme dracula, theme auto, theme toggle", run: (t, [name]) => {
    if (!name || name === "list") return Object.entries(PRESETS).map(([id, p]) => `  ${say("th", id.padEnd(19))}${esc(p.about)}`).join("\n");
    if (name === "auto" || name === "matugen") useMatugen();
    else if (name === "toggle") toggleMode();
    else {
      const id = Object.keys(PRESETS).find((k) => k === name) || Object.keys(PRESETS).find((k) => k.includes(name));
      if (!id) return `No theme called ${esc(name)}. Try ${say("th", "theme list")}.`;
      usePreset(id);
    }
    return `Theme: ${say("th", preset || "Matugen")} (${light ? "light" : "dark"})`;
  } },
  wall: { about: "next wallpaper, or wall 1 to 6", run: (t, [n]) => { setWall(Number(n) ? Number(n) - 1 : wall + 1); return `Wallpaper: ${say("th", WALLS[wall][1])}`; } },
  btop: appCmd("btop", "what this desktop is running"),
  cava: appCmd("cava", "audio bars"),
  cmatrix: appCmd("cmatrix", "falling letters"),
  kitty: appCmd("kitty", "another terminal"),
  files: appCmd("files", "file manager"),
  browser: appCmd("browser", "web browser"),
  settings: appCmd("settings", "settings window"),
  hyprctl: { about: "hyprctl clients, activewindow, workspaces, version", run: (t, [what]) => {
    const show1 = (w) => {
      const r = rectIn(w);
      return `${say("th", `Window ${w.pid.toString(16)}`)} -> ${esc(w.title)}
  at: ${Math.round(r.x)},${Math.round(r.y)}   size: ${Math.round(r.w)},${Math.round(r.h)}
  workspace: ${w.ws}   floating: ${w.float ? 1 : 0}   pid: ${w.pid}`;
    };
    if (what === "clients") return wins.map(show1).join("\n");
    if (what === "activewindow") return active ? show1(active) : "No active window";
    if (what === "workspaces") return sections.map((_, i) => `workspace ${i + 1}: ${onWs(i + 1).length} windows`).join("\n");
    if (what === "version") return "Hyprland 0.57.2";
    return "Usage: hyprctl clients | activewindow | workspaces | version";
  } },
  ps: { about: "list windows and their pids", run: () => wins.map((w) => `${String(w.pid).padStart(6)}  ${esc(w.title)}`).join("\n") },
  kill: { about: "close a window by pid", run: (t, [pid]) => {
    const w = wins.find((x) => x.pid === Number(pid));
    if (!w) return `kill: no process ${esc(pid || "")}. Try ${say("th", "ps")}.`;
    closeWin(w);
  } },
  ws: { about: "ws 1 to ws 6, go to a workspace", run: (t, [n]) => { if (!(n >= 1 && n <= sections.length)) return `Usage: ws 1..${sections.length}`; goTo(Number(n)); } },
  lock: { about: "lock the screen", run: () => { openLock(); } },
  reboot: { about: "start the desktop over", run: () => { POWER.reboot(); } },
  clear: { about: "clear the screen", run: (t) => { t.out.replaceChildren(); } },
  exit: { about: "close this terminal", run: (t) => { if (t.win) closeWin(t.win); else setDrawer("term", false); } },
  pwd: { run: (t) => esc(tilde(t.cwd).replace("~", "/home/you")) },
  echo: { run: (t, args) => esc(args.join(" ")) },
  whoami: { run: () => "you" },
  date: { run: () => esc(new Date().toString()) },
  uname: { run: () => "Linux" },
  sudo: { run: () => "Nothing here needs root." },
  git: { run: () => `The real one is on GitHub. Copy the clone command from ${say("th", "ws 1")}.` },
  "install.sh": { run: () => { visit(5); return "Nothing to install in a browser. Workspace 5 builds the command for your machine."; } },
};
Object.assign(CMDS, { ll: CMDS.ls, la: { run: (t, a) => CMDS.ls.run(t, ["-a", ...a]) }, nvim: { run: CMDS.vim.run }, nano: { run: CMDS.vim.run }, neofetch: { run: fastfetch }, nautilus: { run: CMDS.files.run }, brave: { run: CMDS.browser.run }, shutdown: { run: () => { POWER.shutdown(); } } });
CMDS.ll = { run: CMDS.ls.run };

function makeShell(host, { cwd = [], intro = [], win = null } = {}) {
  host.classList.add("tty", "scrolls");
  host.innerHTML = `<div class="tty-out" role="log" aria-live="polite"></div>
    <div class="tty-ps"><span class="ps">${icon("folder")}<b></b></span><label><i aria-hidden="true">❯</i><input type="text" autocomplete="off" autocapitalize="off" spellcheck="false" enterkeyhint="go" aria-label="Terminal command"></label></div>`;
  const input = host.querySelector("input");
  const t = { cwd, win, input, out: host.querySelector(".tty-out"), past: [], at: 0 };
  t.prompt = () => { host.querySelector(".ps b").textContent = tilde(t.cwd); };
  t.print = (html) => {
    const div = document.createElement("div");
    div.className = "term-line";
    div.innerHTML = html;
    t.out.append(div);
  };
  t.run = (raw) => {
    const text = raw.trim();
    t.print(`${say("tp", "❯")} ${say("tc", text)}`);
    if (text) { t.past.push(text); t.at = t.past.length; }
    for (const part of text.split(/&&|;/)) {
      const [first = "", ...args] = part.trim().split(/\s+/);
      if (!first) continue;
      const name = first.replace(/^\.\//, "").toLowerCase();
      const cmd = Object.hasOwn(CMDS, name) ? CMDS[name] : null;
      const said = cmd ? cmd.run(t, args) : `zsh: command not found: ${esc(first)}. Type ${say("th", "help")} for the list.`;
      if (said) t.print(said);
    }
    host.scrollTop = host.scrollHeight;
  };
  const complete = () => {
    const words = input.value.split(" ");
    const last = words.at(-1);
    const cut = last.lastIndexOf("/") + 1;
    const folder = lookup(resolve(t.cwd, last.slice(0, cut)));
    const names = words.length === 1 ? Object.keys(CMDS)
      : words[0] === "theme" ? Object.keys(PRESETS)
        : folder?.dir ? listDir(folder, true).map((n) => last.slice(0, cut) + n + (folder.dir[n].dir ? "/" : "")) : [];
    const hits = names.filter((n) => n.startsWith(last));
    if (!hits.length) return;
    let same = hits[0];
    for (const h of hits) while (!h.startsWith(same)) same = same.slice(0, -1);
    words[words.length - 1] = same;
    input.value = words.join(" ");
    if (hits.length > 1 && same === last) { t.print(hits.map(esc).join("  ")); host.scrollTop = host.scrollHeight; }
  };
  input.addEventListener("keydown", (e) => {
    if (e.isComposing) return;
    if (e.key === "Enter") { t.run(input.value); input.value = ""; }
    else if (e.key === "Tab" && input.value && !e.shiftKey) complete();
    else if (e.key === "ArrowUp" && !e.altKey) input.value = t.past[t.at = Math.max(0, t.at - 1)] ?? "";
    else if (e.key === "ArrowDown" && !e.altKey) input.value = t.past[t.at = Math.min(t.past.length, t.at + 1)] ?? "";
    else if (e.ctrlKey && e.key === "l") t.out.replaceChildren();
    else if (e.ctrlKey && e.key === "c" && getSelection().isCollapsed) { t.print(`${say("tp", "❯")} ${say("tc", `${input.value}^C`)}`); input.value = ""; }
    else return;
    e.preventDefault();
  });
  host.addEventListener("click", (e) => { if (getSelection().isCollapsed && !e.target.closest("a")) input.focus({ preventScroll: true }); });
  new ResizeObserver(() => { host.scrollTop = host.scrollHeight; }).observe(host);
  t.prompt();
  intro.forEach((c) => (c.startsWith("<") ? t.print(c) : t.run(c)));
  t.past.length = t.at = 0;
  return t;
}

/* ---- Canvas that keeps up with its window ---- */
function canvasIn(host, draw) {
  const c = document.createElement("canvas");
  c.setAttribute("aria-hidden", "true");
  host.append(c);
  const o = { g: c.getContext("2d"), w: 0, h: 0 };
  new ResizeObserver(() => {
    const r = Math.min(devicePixelRatio, 2);
    o.w = host.clientWidth;
    o.h = host.clientHeight;
    c.width = o.w * r;
    c.height = o.h * r;
    o.g.setTransform(r, 0, 0, r, 0, 0);
    draw(o);
  }).observe(host);
  return o;
}
const PASTEL = ["#94e2d5", "#89dceb", "#74c7ec", "#89b4fa", "#cba6f7", "#f5c2e7", "#eba0ac", "#fab387"];   // cava/config

function makeCava(w, body) {
  let now = 4;
  let loud = calm.matches ? 0.8 : 0;            // follows the track, not the bar's wave
  const draw = (o) => {
    const { g } = o;
    const pad = 16;
    const n = Math.max(4, Math.floor((o.w - 2 * pad + 8) / 24));
    const step = (o.w - 2 * pad + 8) / n;
    const top = g.createLinearGradient(0, o.h - pad, 0, pad);
    PASTEL.forEach((c, i) => top.addColorStop(i / (PASTEL.length - 1), c));
    g.clearRect(0, 0, o.w, o.h);
    g.fillStyle = top;
    for (let i = 0; i < n; i++) {
      const u = i / n;
      const real = readSpectrum(u);
      let tall;
      if (real !== null) {
        tall = Math.max(3, real * loud * (o.h - 2 * pad));
      } else {
        const v = 0.34 + 0.24 * Math.sin(u * 8 - now * 2.1) + 0.2 * Math.sin(u * 19 + now * 3.4) + 0.14 * Math.sin(u * 43 - now * 5.2);
        const beat = 0.72 + 0.28 * Math.abs(Math.sin(now * 2.6));
        tall = Math.max(3, Math.abs(v) * beat * loud * 1.15 * (o.h - 2 * pad));
      }
      g.fillRect(pad + i * step, o.h - pad - tall, step - 8, tall);
    }
  };
  const o = canvasIn(body, draw);
  painters.set(w, (t, dt) => {
    if (calm.matches) return;
    loud += ((playing ? 1 : 0) - loud) * Math.min(1, dt * 6);
    now = t;
    draw(o);
  });
}

const GLYPHS = "abcdefghijkmnpqrstuvwxyzABDEFGHJKLMNPQRTUVWXYZ0123456789$%&#@+-<>[]{}()?!=*";
function makeMatrix(w, body) {
  const CW = 17;
  const CH = 20;
  const cols = [];
  const colours = [PASTEL[0], PASTEL[3], PASTEL[4], PASTEL[5], PASTEL[7], "#cdd6f4"];
  const spawn = (rows) => ({ y: -Math.random() * rows * 1.4, len: 6 + Math.random() * 16, v: 6 + Math.random() * 12, seed: Math.floor(Math.random() * 999), c: colours[Math.floor(Math.random() * colours.length)] });
  const draw = (o) => {
    const { g } = o;
    const rows = Math.ceil(o.h / CH);
    const n = Math.floor(o.w / CW);
    while (cols.length < n) { const c = spawn(rows); c.y = Math.random() * rows * 1.3; cols.push(c); }
    g.clearRect(0, 0, o.w, o.h);
    g.font = '600 15px "Lilzieus Mono", monospace';
    g.textBaseline = "top";
    for (let i = 0; i < n; i++) {
      const c = cols[i];
      const head = Math.floor(c.y);
      if (head - c.len > rows) cols[i] = spawn(rows);
      g.fillStyle = light ? "" : c.c;
      if (light) g.fillStyle = getComputedStyle(root).getPropertyValue("--accent");
      for (let j = 0; j < c.len; j++) {
        const row = head - j;
        if (row < 0 || row >= rows) continue;
        g.globalAlpha = 1 - (j / c.len) * 0.8;
        g.fillText(GLYPHS[(c.seed + row * 17 + i * 31) % GLYPHS.length], i * CW + 6, row * CH + 4);
      }
    }
    g.globalAlpha = 1;
  };
  const o = canvasIn(body, draw);
  let wait = 0;
  painters.set(w, (t, dt) => {
    if (calm.matches) return;
    cols.forEach((c) => { c.y += c.v * dt; });
    if ((wait += dt) < 0.055) return;            // a terminal redraws whole cells, not every frame
    wait = 0;
    draw(o);
  });
}

function makeBtop(w, body) {
  body.classList.add("btop", "scrolls");
  body.innerHTML = `
    <section class="bx b-cpu"><h4>cpu</h4><div class="graph"></div><div class="cores"></div></section>
    <section class="bx b-mem"><h4>mem</h4></section>
    <section class="bx b-net"><h4>net</h4><div class="graph"></div><p></p></section>
    <section class="bx b-proc"><h4>proc</h4><div class="proc-head"><span>Pid</span><span>Program</span><span>Ws</span><span>Cpu%</span></div><ul></ul></section>`;
  const $$in = (s) => body.querySelector(s);
  const cores = Math.min(navigator.hardwareConcurrency || 8, 8);
  const loads = Array.from({ length: cores }, () => 20 + Math.random() * 40);
  const cpu = Array.from({ length: 200 }, (_, i) => 26 + 14 * Math.sin(i / 9) + Math.random() * 14);
  const net = Array.from({ length: 200 }, () => Math.random() ** 3 * 90);
  $$in(".cores").innerHTML = loads.map((_, i) => `<div><span>C${i}</span><i></i><b></b></div>`).join("");
  $$in(".b-mem").insertAdjacentHTML("beforeend", ["Used", "Available", "Cached", "Free"].map((n) => `<div><span>${n}</span><b></b><i></i></div>`).join(""));
  const dots = (data, c1, c2) => (o) => {
    const { g } = o;
    const step = 5;
    const n = Math.floor(o.w / step);
    const fade = g.createLinearGradient(0, o.h, 0, 0);
    fade.addColorStop(0, c1);
    fade.addColorStop(1, c2);
    g.clearRect(0, 0, o.w, o.h);
    g.fillStyle = fade;
    for (let i = 0; i < n; i++) {
      const v = data[data.length - n + i] ?? 0;
      for (let y = 0; y < (v / 100) * o.h; y += step) g.fillRect(i * step, o.h - y - 3, 3, 3);
    }
  };
  const drawCpu = dots(cpu, PASTEL[0], PASTEL[4]);
  const drawNet = dots(net, PASTEL[3], PASTEL[5]);
  const cpuO = canvasIn($$in(".b-cpu .graph"), drawCpu);
  const netO = canvasIn($$in(".b-net .graph"), drawNet);
  const list = $$in(".b-proc ul");
  const tick = () => {
    const busy = 12 + wins.length * 3;
    loads.forEach((v, i) => { loads[i] = Math.min(96, Math.max(3, v + (Math.random() - 0.5) * 24 + (busy - v) * 0.15)); });
    cpu.push(loads.reduce((a, b) => a + b, 0) / cores);
    net.push(Math.random() ** 3 * 90);
    cpu.shift();
    net.shift();
    drawCpu(cpuO);
    drawNet(netO);
    [...$$in(".cores").children].forEach((d, i) => { d.children[1].style.setProperty("--v", `${loads[i]}%`); d.lastChild.textContent = `${Math.round(loads[i])}%`; });
    const used = Math.min(88, 22 + wins.length * 2.4);
    [used, 100 - used, 26, 74 - used * 0.7].forEach((v, i) => {
      const d = $$in(".b-mem").children[i + 1];
      d.children[1].textContent = `${Math.round(v)}%`;
      d.lastChild.style.setProperty("--v", `${v}%`);
    });
    $$in(".b-net p").textContent = `▼ ${(net.at(-1) * 1.7).toFixed(1)} KiB/s`;
    const rows = [...wins.map((x) => ({ pid: x.pid, name: x.title, ws: x.ws, load: x === active ? 4 + Math.random() * 8 : Math.random() * 2, win: x })),
      { pid: 1207, name: "Hyprland", ws: "", load: 2 + Math.random() * 3 }, { pid: 1391, name: "quickshell", ws: "", load: 1 + Math.random() * 3 }, { pid: 1288, name: "pipewire", ws: "", load: Math.random() }]
      .sort((a, b) => b.load - a.load);
    const held = list.contains(document.activeElement) ? document.activeElement.dataset.pid : null;
    list.replaceChildren(...rows.map((r) => {
      const li = document.createElement("li");
      const row = document.createElement(r.win ? "button" : "div");
      row.dataset.pid = r.pid;
      row.append(...[r.pid, r.name, r.ws, r.load.toFixed(1)].map((v) => { const s = document.createElement("span"); s.textContent = v; return s; }));
      if (r.win) { row.title = `Go to ${r.name}`; row.onclick = () => focusWin(r.win); }
      li.append(row);
      return li;
    }));
    if (held) list.querySelector(`[data-pid="${held}"]`)?.focus({ preventScroll: true });
  };
  tick();
  let wait = 0;
  painters.set(w, (t, dt) => { if ((wait += dt) > 1.2) { wait = 0; tick(); } });
}

/* ---- Files ---- */
function openNode(node, parts) {
  if (node.live) return setDrawer("editor", true);
  if (node.script) return visit(5);
  if (node.wall !== undefined) return setWall(node.wall);
  openApp("text", parts);
}
function makeFiles(w, body) {
  body.classList.add("files");
  const bar = w.el.querySelector(".head-main");
  bar.innerHTML = `<button type="button" class="ib" aria-label="Back">${icon("left")}</button><strong></strong>`;
  const side = document.createElement("nav");
  side.setAttribute("aria-label", "Places");
  const grid = document.createElement("div");
  grid.className = "f-grid scrolls";
  body.append(side, grid);
  const past = [];
  let at = [];
  const places = [["Home", []], ["Wallpapers", ["Pictures", "Wallpapers"]], ["Hyprland config", [".config", "hypr"]], ["Repository", ["hyprland-lilzieus"]]];
  const go = (parts, back) => {
    if (!back) past.push(at);
    at = parts;
    bar.querySelector("strong").textContent = tilde(at);
    bar.querySelector("button").disabled = !past.length;
    [...side.children].forEach((b, i) => markCurrent(b, places[i][1].join("/") === at.join("/")));
    const node = lookup(at);
    grid.replaceChildren(...listDir(node, true).map((name) => {
      const leaf = node.dir[name];
      const b = document.createElement("button");
      b.type = "button";
      b.innerHTML = leaf.wall !== undefined ? `<img src="thumbs/${WALLS[leaf.wall][0]}.webp" alt="">` : icon(leaf.dir ? "folder" : "file");
      b.classList.toggle("f-dir", !!leaf.dir);
      b.append(Object.assign(document.createElement("span"), { textContent: name }));
      b.onclick = (e) => (leaf.dir ? go([...at, name]) : leaf.wall !== undefined ? setWall(leaf.wall, e) : openNode(leaf, [...at, name]));
      return b;
    }));
    if (!grid.children.length) grid.innerHTML = '<p class="f-none">This folder is empty.</p>';
    grid.scrollTop = 0;
  };
  side.append(...places.map(([name, parts]) => {
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = name;
    b.onclick = () => go(parts);
    return b;
  }));
  bar.querySelector("button").onclick = () => past.length && go(past.pop(), true);
  go([], true);
}
function makeText(w, body, parts) {
  w.title = parts.at(-1);
  w.el.querySelector(".head-main").innerHTML = "<strong></strong><span></span>";
  w.el.querySelector(".head-main strong").textContent = w.title;
  w.el.querySelector(".head-main span").textContent = tilde(parts.slice(0, -1));
  body.innerHTML = '<pre class="lua-code scrolls" tabindex="0"></pre>';
  body.firstChild.innerHTML = paintCode(readFile(lookup(parts)), w.title);
}
function makeBrowser(w, body) {
  w.el.querySelector(".head-main").innerHTML = `<span class="url">${icon("lock")}lilzieusrye.github.io/hyprland-lilzieus/docs.html</span><a href="${REPO}" target="_blank" rel="noopener noreferrer">GitHub</a>`;
  const page = document.createElement("iframe");
  page.src = DOCS;
  page.title = "Project docs";
  page.onload = () => { try { page.contentWindow.addEventListener("keydown", (e) => (e.altKey || e.key === "Escape") && onKey(e)); } catch { /* another site was opened inside */ } };
  body.append(page);
}

/* ---- Settings ---- */
const BINDS = [
  ["Terminal", "T"], ["Browser", "B"], ["Files", "D"], ["Settings", "S"], ["Launcher", "A"], ["Clipboard", "V"],
  ["Close window", "Q"], ["Fullscreen", "F"], ["Float or tile", "Space"], ["Overview", "G"], ["Drop-down terminal", "R"], ["Drop-down editor", "E"],
  ["Dynamic Island", "N"], ["Wallpaper", "W"], ["Dark or light", "."], ["Opacity", "O"], ["Lock screen", "L"], ["Power menu", "`"],
];
const MORE_BINDS = [["Go to a workspace", "SUPER + 1 to 6"], ["Send the window there", "SUPER + SHIFT + 1 to 6"], ["Snap to a half or corner", "SUPER + arrows"], ["Move a window", "SUPER + drag"], ["Resize a window", "SUPER + right-drag"]];
function makeSettings(w, body, page = "Appearance") {
  body.classList.add("settings");
  const slider = (key, label, min, max, step = 1) => `<label class="set-row"><span>${label}</span><input type="range" data-look="${key}" min="${min}" max="${max}" step="${step}"><b data-look-val="${key}"></b></label>`;
  const PAGES = {
    Appearance: () => `<h3>Windows</h3>
      ${slider("radius", "Rounding", 0, 28)}${slider("gapsIn", "Gap between windows", 0, 20)}${slider("gapsOut", "Gap at the edges", 0, 40)}${slider("border", "Border", 0, 5)}${slider("alpha", "Opacity", 72, 100)}
      <label class="set-row"><span>Float new windows<small>Starts on after a real install. It is off here so you can watch them tile.</small></span><input type="checkbox" data-look="floatNew"></label>
      <h3>AudioWave</h3>
      <div class="seg" role="group" aria-label="AudioWave position"><button type="button" data-wavepos="top">Top</button><button type="button" data-wavepos="bottom">Dock</button><button type="button" data-wavepos="off">Off</button></div>`,
    Themes: () => `<h3>Wallpaper</h3><div class="thumbs"></div><h3>Presets</h3><div class="set-themes"></div>`,
    Keybinds: () => `<p>On this page press the key alone, or hold ALT as SUPER while you type. Click one to run it.</p><div class="set-keys">${BINDS.map(([n, k]) => `<button type="button" data-key="${k}"><span>${n}</span><kbd>SUPER + ${k}</kbd></button>`).join("")}${MORE_BINDS.map(([n, k]) => `<div><span>${n}</span><kbd>${k}</kbd></div>`).join("")}</div>`,
  };
  body.innerHTML = `<nav aria-label="Settings pages">${Object.keys(PAGES).map((n) => `<button type="button" data-page="${n}">${n}</button>`).join("")}</nav><div class="set-page scrolls"></div>`;
  const view = body.querySelector(".set-page");
  w.go = (name = "Appearance") => {
    w.el.querySelector(".head-main").innerHTML = `<strong>Settings</strong><span>${name}</span>`;
    body.querySelectorAll("[data-page]").forEach((b) => markCurrent(b, b.dataset.page === name));
    view.innerHTML = PAGES[name]();
    view.scrollTop = 0;
    if (name === "Appearance") applyLook(true);
    if (name === "Themes") {
      wallThumbs(view.querySelector(".thumbs"));
      const grid = view.querySelector(".set-themes");
      const add = (label, colors, run) => {
        const b = document.createElement("button");
        b.type = "button";
        b.textContent = label;
        b.dataset.theme = label;
        if (colors) b.style.cssText = `background:${colors.bg};color:${colors.text};--dot:${colors.accent}`;
        b.onclick = run;
        grid.append(b);
      };
      add("Matugen", null, () => useMatugen());
      Object.entries(PRESETS).forEach(([id, p]) => add(id, p.colors, () => usePreset(id)));
      markTheme();
    }
  };
  body.addEventListener("click", (e) => {
    const tab = e.target.closest("[data-page]");
    const key = e.target.closest("[data-key]");
    if (tab) w.go(tab.dataset.page);
    else if (key) KEYS[key.dataset.key === "Space" ? " " : key.dataset.key.toLowerCase()]();
  });
  w.go(page);
}
function markTheme() {
  $$("[data-theme]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.theme === (preset || "Matugen")));
}

const APPS = {
  kitty: { title: "kitty", icon: "term", make: (w, body, intro) => {
    const t = makeShell(body, { win: w, intro: intro || [] });
    w.focus = () => t.input.focus({ preventScroll: true });
  } },
  browser: { title: "Brave", icon: "globe", head: true, make: makeBrowser },
  files: { title: "Files", icon: "folder", head: true, make: makeFiles },
  settings: { title: "Settings", icon: "gear", head: true, single: true, make: makeSettings },
  text: { title: "Text Editor", icon: "file", head: true, make: makeText },
  btop: { title: "btop", icon: "chart", make: makeBtop },
  cava: { title: "cava", icon: "wave", make: makeCava },
  cmatrix: { title: "cmatrix", icon: "rain", make: makeMatrix },
};

/* ---- Start ---- */
const scratch = makeShell($("#drawer-term .tty"), { cwd: [".config", "hypr"], intro: ["ls"] });
$$(".term-chips button").forEach((b) => (b.onclick = () => { scratch.run(b.dataset.cmd); if (matchMedia("(hover: hover)").matches) scratch.input.focus({ preventScroll: true }); }));

let greeted = false;
const plainOpen = APPS.kitty.make;
APPS.kitty.make = (w, body) => {                 // only the first terminal introduces itself
  plainOpen(w, body, greeted ? [] : ["fastfetch", `<span class="td">Type</span> ${say("th", "help")} <span class="td">for commands.</span><span class="mouse"> <span class="td">While you type, ALT stands in for SUPER:</span> ${say("th", "ALT + T")} <span class="td">opens another terminal.</span></span>`]);
  greeted = true;
};

sections.forEach((s) => s.insertAdjacentHTML("beforeend", '<p class="nothing"><span class="mouse">Nothing open here. Press <kbd>T</kbd> for a terminal or <kbd>A</kbd> for the launcher.</span></p>'));
const start = sections.findIndex((s) => `#${s.id}` === location.hash) + 1 || 1;
adoptCards();
applyLook();
setMode("theme");
useMatugen(false);
markWall();
if (!phone()) {                                  // workspace 4 starts with a few things running
  const card = tours.find((w) => w.home === 4);
  const at = { ws: 4, quiet: true };
  const top = openApp("btop", null, at);
  const rain = openApp("cmatrix", null, at);
  const bars = openApp("cava", null, at);
  [top, rain, bars].forEach(remove);
  insert(top, 4, card, false, "w");
  insert(rain, 4, top, false, "h");
  insert(bars, 4, card, false, "h");
  top.node.up.ratio = 0.6;
}
tileAll(false);
goTo(start, true);
onWorkspace(start);
sections.forEach((s) => io.observe(s));
if (!still()) onWs(start).filter((w) => w.home).forEach((w) => (w.anim = w.el.animate([{ opacity: 0, transform: "scale(.94)" }, { opacity: 1, transform: "none" }], { duration: 600, easing: EASE_IN })));

setTimeout(() => {                               // one nudge, only for someone who has not tried anything yet
  if (!greeted && current === 1 && !popup && !locked && !zoomed) {
    notify("This desktop works", phone() ? "Tap here to open a terminal." : "Press T or click here to open a terminal.", () => openApp("kitty"));
  }
}, 5000);
