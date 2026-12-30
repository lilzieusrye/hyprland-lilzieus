"use strict";
/* Windows. One tree per workspace, like Hyprland's dwindle layout: a new window splits
   the one you are on along its longer side, and that split stays (preserve_split).
   The text cards are windows too. While a workspace holds nothing else they keep the
   place the stylesheet gives them; the first app makes them tile. */
const wins = [];
const byEl = new WeakMap();
const trees = sections.map(() => null);
const tours = [];
let active = null;
let pids = 4200;
let raised = 10;                                // z-index of the top floating window
let turn = 0;                                   // who had focus last
let dragging = false;
let zoomed = false;                             // the overview is open

const phone = () => innerWidth <= 700;
const typing = () => !!document.activeElement?.matches("iframe, textarea, input:not([type=range], [type=checkbox])");
const leaves = (node) => (!node ? [] : node.win ? [node.win] : [...leaves(node.a), ...leaves(node.b)]);
const onWs = (ws) => wins.filter((w) => w.ws === ws);
const isHome = (ws) => phone() || leaves(trees[ws - 1]).every((w) => w.home === ws);
const latest = (ws) => onWs(ws).reduce((a, b) => (a && a.seen > b.seen ? a : b), null);

function area() {
  const g = look.gapsOut;
  const y = 10 + $(".bar").offsetHeight + Math.max(g, 8);
  return { x: g, y, w: innerWidth - 2 * g, h: innerHeight - y - dockEl.offsetHeight - g };
}
function layout(node, box) {
  if (node.win) { node.win.box = box; return; }
  const gap = look.gapsIn * 2;
  node.box = box;
  node.side ??= box.w >= box.h ? "w" : "h";
  const { side } = node;
  const at = side === "w" ? "x" : "y";
  const first = Math.round((box[side] - gap) * node.ratio);
  layout(node.a, { ...box, [side]: first });
  layout(node.b, { ...box, [at]: box[at] + first + gap, [side]: box[side] - gap - first });
}
function insert(w, ws, target, before = false, side) {
  const sec = sections[ws - 1];
  // moveBefore keeps a page inside an <iframe> alive when its window changes workspace
  if (w.el.isConnected && sec.moveBefore) sec.moveBefore(w.el, null);
  else sec.append(w.el);
  w.ws = ws;
  const leaf = { win: w };
  w.node = leaf;
  const all = leaves(trees[ws - 1]);
  const t = (all.includes(target) ? target : all.at(-1))?.node;
  if (!t) { trees[ws - 1] = leaf; return; }
  const up = t.up;
  const split = { ratio: 0.5, side, a: before ? leaf : t, b: before ? t : leaf, up };
  t.up = leaf.up = split;
  if (up) up[up.a === t ? "a" : "b"] = split;
  else trees[ws - 1] = split;
}
function remove(w) {
  const node = w.node;
  if (!node) return;
  w.node = null;
  const p = node.up;
  if (!p) { trees[w.ws - 1] = null; return; }
  const rest = p.a === node ? p.b : p.a;
  rest.up = p.up;
  if (p.up) p.up[p.up.a === p ? "a" : "b"] = rest;
  else trees[w.ws - 1] = rest;
}

/* Where a window is right now, in its own workspace's pixels (the overview scales those) */
function rectIn(w, sec = sections[w.ws - 1]) {
  const r = w.el.getBoundingClientRect();
  const s = sec.getBoundingClientRect();
  const k = s.width / innerWidth || 1;
  return { x: (r.left - s.left) / k, y: (r.top - s.top) / k, w: r.width / k, h: r.height / k };
}
function put(w, b) {
  w.el.classList.toggle("placed", !!b);
  w.el.classList.toggle("over", !!w.float || (phone() && !w.home));   // lies on top of other windows
  const s = w.el.style;
  for (const [name, key] of [["left", "x"], ["top", "y"], ["width", "w"], ["height", "h"]]) s[name] = b ? `${b[key]}px` : "";
}
function boxFor(w, home) {
  if (w.full) return { x: 0, y: 0, w: innerWidth, h: innerHeight };
  if (phone()) return w.home ? null : area();   // a phone shows one app at a time
  return w.float || (home ? null : w.box);
}
const EASE_MOVE = "cubic-bezier(.23, 1, .32, 1)";   // look.lua: easeOutQuint
const EASE_IN = "cubic-bezier(.16, 1, .3, 1)";      // look.lua: easeOutExpo

function tile(ws, animate = !still()) {
  const sec = sections[ws - 1];
  const here = onWs(ws).filter((w) => !w.held);
  const from = animate ? here.map((w) => rectIn(w)) : [];
  const home = isHome(ws);
  here.forEach((w) => w.anim?.cancel());
  if (trees[ws - 1] && !home) layout(trees[ws - 1], area());
  const apps = here.some((w) => !w.home);
  sec.classList.toggle("busy", !home || (phone() && apps));
  if (!home || apps) sec.scrollTop = 0;
  here.forEach((w) => put(w, boxFor(w, home)));
  if (!animate) { here.forEach((w) => (w.fresh = false)); return; }
  here.forEach((w, i) => {
    if (w.fresh) {
      w.fresh = false;
      w.anim = w.el.animate([{ opacity: 0, transform: "scale(.88)" }, { opacity: 1, transform: "none" }], { duration: 420, easing: EASE_IN });
      return;
    }
    const a = from[i];
    const b = boxFor(w, home) || rectIn(w);
    if (["x", "y", "w", "h"].every((k) => Math.abs(a[k] - b[k]) < 1)) return;
    const frames = w.el.classList.contains("placed")
      ? [a, b].map((r) => ({ left: `${r.x}px`, top: `${r.y}px`, width: `${r.w}px`, height: `${r.h}px` }))
      : [{ transformOrigin: "0 0", transform: `translate(${a.x - b.x}px, ${a.y - b.y}px) scale(${a.w / b.w}, ${a.h / b.h})` }, { transformOrigin: "0 0", transform: "none" }];
    w.anim = w.el.animate(frames, { duration: 460, easing: EASE_MOVE });
  });
}
const tileAll = (animate) => sections.forEach((_, i) => tile(i + 1, animate));

/* ---- Focus ---- */
function setActive(w) {
  if (w) {
    w.seen = ++turn;
    if (w.float || phone()) w.el.style.zIndex = ++raised;
  }
  if (active === w) return;
  active?.el.removeAttribute("data-active");
  active = w;
  w?.el.setAttribute("data-active", "");
}
function focusWin(w) {
  if (zoomed) setOverview(false, w.ws);
  else if (w.ws !== aim) goTo(w.ws);
  setActive(w);
  if (document.activeElement !== document.body) document.activeElement.blur();
  if (matchMedia("(hover: hover)").matches) w.focus?.();
}
function focusDir(dir) {
  const c = (w) => { const r = rectIn(w); return [r.x + r.w / 2, r.y + r.h / 2]; };
  if (!active || active.ws !== current) return setActive(latest(current));
  const [x, y] = c(active);
  const [i, sign] = { left: [0, -1], right: [0, 1], up: [1, -1], down: [1, 1] }[dir];
  const next = onWs(current).filter((w) => w !== active)
    .map((w) => { const p = c(w); return { w, far: (p[i] - [x, y][i]) * sign, off: Math.abs(p[1 - i] - [x, y][1 - i]) }; })
    .filter((o) => o.far > 20).sort((a, b) => a.far + a.off * 2 - b.far - b.off * 2)[0];
  if (next) focusWin(next.w);
}

/* ---- Open and close ---- */
const CTL = `<span class="ctl">
  <button type="button" class="grip" tabindex="-1" aria-hidden="true" title="Drag to move"><svg><use href="#i-grip"/></svg></button>
  <button type="button" data-do="float" aria-label="Float or tile this window" title="Float or tile"><svg><use href="#i-float"/></svg></button>
  <button type="button" data-do="full" aria-label="Fullscreen" title="Fullscreen"><svg><use href="#i-full"/></svg></button>
  <button type="button" data-do="close" aria-label="Close window" title="Close"><svg><use href="#i-x"/></svg></button>
</span>`;

function roomOn(ws) {                           // the tile a new window should split, if one is big enough
  if (!trees[ws - 1]) return { ok: true };
  layout(trees[ws - 1], area());
  const fits = ({ box }) => (box.w >= box.h ? box.w >= 520 : box.h >= 320);
  const all = leaves(trees[ws - 1]);
  if (all.includes(active) && fits(active)) return { ok: true, target: active };
  const big = all.sort((a, b) => b.box.w * b.box.h - a.box.w * a.box.h)[0];
  return { ok: fits(big), target: big };
}
function centre() {
  const a = area();
  const w = Math.round(a.w * 0.85);
  const h = Math.round(a.h * 0.85);
  return { x: a.x + (a.w - w) / 2, y: a.y + (a.h - h) / 2, w, h };
}
function openApp(id, arg, { ws = 0, quiet = false } = {}) {
  const def = APPS[id];
  const old = def.single && wins.find((w) => w.app === id);
  if (old) { if (arg) old.go?.(arg); focusWin(old); return old; }
  if (!quiet) clearToasts();
  if (!quiet && popup) show();
  if (zoomed) setOverview(false, current);
  let at = ws || aim;
  let room = phone() || look.floatNew ? { ok: true } : roomOn(at);
  if (!room.ok && !ws) {                        // full: use the next workspace with space
    const free = [6, 1, 2, 3, 5, 4].find((n) => n !== at && roomOn(n).ok);
    if (free) { at = free; room = roomOn(free); osd(`Opened on workspace ${free}`); }
  }
  onWs(at).filter((w) => w.full).forEach((w) => setFull(w, false));
  const w = { app: id, title: def.title, icon: def.icon, pid: (pids += 7), ws: at, float: null, full: false, node: null, seen: ++turn, fresh: !quiet };
  w.el = document.createElement("div");
  w.el.className = "win app";
  w.el.dataset.app = id;
  w.el.setAttribute("role", "group");
  byEl.set(w.el, w);
  wins.push(w);
  if (def.head) w.el.innerHTML = `<div class="head"><span class="head-main"></span>${CTL}</div>`;
  else w.el.innerHTML = CTL;
  const body = document.createElement("div");
  body.className = "body";
  w.el.append(body);
  insert(w, at, room.target);
  if (look.floatNew && !phone() && !quiet) { remove(w); w.float = centre(); }
  def.make(w, body, arg);
  w.el.setAttribute("aria-label", `${w.title} window`);
  tile(at, !quiet && !still());
  changed();
  if (!quiet) focusWin(w);
  return w;
}
function closeWin(w) {
  if (!w || !wins.includes(w)) return;
  if (w.full) setFull(w, false);
  const box = rectIn(w);
  w.anim?.cancel();
  wins.splice(wins.indexOf(w), 1);
  painters.delete(w);
  w.el.removeAttribute("data-active");
  remove(w);
  w.float = null;
  if (w.el.contains(document.activeElement)) document.activeElement.blur();
  if (still()) { put(w, null); w.el.remove(); } else {
    put(w, box);
    w.el.classList.add("gone");
    w.el.animate([{ opacity: 1, transform: "none" }, { opacity: 0, transform: "scale(.84)" }], { duration: 220, easing: "cubic-bezier(.4, 0, .2, 1)", fill: "forwards" })
      .finished.then((a) => { w.el.remove(); w.el.classList.remove("gone"); put(w, null); a.cancel(); }, () => {});
  }
  tile(w.ws);
  if (active === w) { active = null; setActive(latest(current)); }
  changed();
}
function setFull(w, on = !w.full) {
  w.full = on;
  w.el.classList.toggle("full", on);
  syncFull();
  tile(w.ws);
}
const syncFull = () => root.toggleAttribute("data-full", !zoomed && wins.some((w) => w.full && w.ws === current));

/* The text cards: closing one is fine, a link to its workspace brings it back */
function adoptCards() {
  $$(".win[data-card]").forEach((el, i) => {
    const ws = Number(el.closest(".space").dataset.n);
    const w = { app: "card", title: el.dataset.card, icon: "window", pid: (pids += 7), ws, home: ws, el, float: null, full: false, node: null, seen: -i };
    el.setAttribute("role", "group");
    el.setAttribute("aria-label", `${w.title} window`);
    el.insertAdjacentHTML("afterbegin", CTL);
    byEl.set(el, w);
    tours.push(w);
    wins.push(w);
    insert(w, ws);
  });
}
function visit(ws) {
  const cards = tours.filter((w) => w.home === ws);
  const lost = cards.filter((w) => !wins.includes(w));
  for (const w of lost) { wins.push(w); w.fresh = true; insert(w, ws); }
  if (lost.length) {
    cards.filter((w) => w.ws === ws).forEach((w) => sections[ws - 1].append(w.el));   // back in reading order
    tile(ws);
    changed();
  }
  goTo(ws);
}

/* ---- SUPER + Space, SUPER + arrows, SUPER + SHIFT + number (windows.lua) ---- */
function toggleFloat(w = active) {
  if (!w || w.full || phone()) return;
  if (w.float) { w.float = w.spot = null; insert(w, w.ws, roomOn(w.ws).target); } else { remove(w); w.float = centre(); w.el.style.zIndex = ++raised; }
  tile(w.ws);
}
const SNAP = {
  left: { any: "left", topright: "topleft", botright: "botleft" },
  right: { any: "right", topleft: "topright", botleft: "botright" },
  up: { any: "centre", left: "topleft", right: "topright", botleft: "topleft", botright: "topright" },
  down: { any: "back", topleft: "botleft", topright: "botright" },
};
function snap(dir) {
  const w = active;
  if (!w || w.ws !== current || w.full || phone()) return;
  const a = area();
  const g = look.gapsIn;
  const half = { w: a.w / 2 - g, h: a.h / 2 - g };
  const right = a.x + a.w / 2 + g;
  const low = a.y + a.h / 2 + g;
  const spots = {
    centre: centre(),
    left: { x: a.x, y: a.y, w: half.w, h: a.h }, right: { x: right, y: a.y, w: half.w, h: a.h },
    topleft: { x: a.x, y: a.y, ...half }, topright: { x: right, y: a.y, ...half },
    botleft: { x: a.x, y: low, ...half }, botright: { x: right, y: low, ...half },
  };
  const here = w.float ? w.spot : null;
  const to = SNAP[dir][here] || SNAP[dir].any;
  if (to === here) return;
  if (to === "back") {
    if (!w.back) return;
    if (w.back === "tiled") { w.float = null; insert(w, w.ws, roomOn(w.ws).target); } else w.float = w.back;
    w.back = w.spot = null;
  } else {
    if (!here || here === "centre") w.back = w.float || "tiled";
    remove(w);
    w.float = spots[to];
    w.spot = to;
    w.el.style.zIndex = ++raised;
  }
  tile(w.ws);
}
function sendTo(ws, w = active) {
  if (!w || w.ws === ws) return;
  const from = w.ws;
  if (w.full) setFull(w, false);
  const { float } = w;
  remove(w);
  insert(w, ws, roomOn(ws).target);
  if (float) remove(w);
  tile(from);
  tile(ws, false);
  changed();
  focusWin(w);
}

/* ---- Drag: the window lifts out, the others close the gap, and it lands in the half you point at ---- */
const ghost = document.createElement("div");
ghost.className = "ghost";

function dropGoal(e, w, loose) {
  const under = document.elementsFromPoint(e.clientX, e.clientY);
  const link = under.find((el) => el.matches(".ws"));
  if (link) return { ws: Number(link.dataset.ws), link };
  const sec = under.find((el) => el.matches(".space")) || sections[w.ws - 1];
  const ws = Number(sec.dataset.n);
  if (loose && ws === w.ws) return { ws, float: true };
  if (!trees[ws - 1]) return { ws };
  layout(trees[ws - 1], area());
  const s = sec.getBoundingClientRect();
  const k = s.width / innerWidth;
  const x = (e.clientX - s.left) / k;
  const y = (e.clientY - s.top) / k;
  const target = leaves(trees[ws - 1]).find(({ box: b }) => x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h);
  if (!target) return { ws, target: roomOn(ws).target };
  const { box } = target;
  const side = box.w >= box.h ? "w" : "h";
  const before = side === "w" ? x < box.x + box.w / 2 : y < box.y + box.h / 2;
  return { ws, target, side, before };
}
function showGoal(goal) {
  $$(".ws").forEach((a) => a.classList.toggle("over", a === goal?.link));
  sections.forEach((s) => s.classList.toggle("over", zoomed && Number(s.dataset.n) === goal?.ws));
  if (!goal?.side) return ghost.remove();
  const { side, before, target: { box } } = goal;
  const at = side === "w" ? "x" : "y";
  const b = { ...box, [side]: box[side] / 2, [at]: box[at] + (before ? 0 : box[side] / 2) };
  if (ghost.parentElement !== sections[goal.ws - 1]) sections[goal.ws - 1].append(ghost);
  Object.assign(ghost.style, { left: `${b.x}px`, top: `${b.y}px`, width: `${b.w}px`, height: `${b.h}px` });
}
/* Follow the pointer until it is released; stop() gets false when the drag is cancelled */
function follow(e, move, stop) {
  const ac = new AbortController();
  const opt = { signal: ac.signal };
  const end = (ok) => (ev) => { ac.abort(); dragging = false; delete root.dataset.dragging; stop?.(ok, ev); };
  addEventListener("pointermove", (ev) => ev.pointerId === e.pointerId && move(ev), opt);
  addEventListener("pointerup", end(true), opt);
  addEventListener("pointercancel", end(false), opt);
}
function dragWin(w, e, click) {
  if (w.full) return;
  const sec = sections[w.ws - 1];
  const k = sec.getBoundingClientRect().width / innerWidth;
  const loose = !!w.float || (isHome(w.ws) && !!w.home);     // stays where you drop it
  const at = rectIn(w);
  const r = w.el.getBoundingClientRect();
  let goal = null;
  follow(e, (ev) => {
    const dx = (ev.clientX - e.clientX) / k;
    const dy = (ev.clientY - e.clientY) / k;
    if (!dragging) {
      if (Math.hypot(ev.clientX - e.clientX, ev.clientY - e.clientY) < 6) return;
      dragging = true;
      root.dataset.dragging = "";
      w.anim?.cancel();
      w.held = true;
      w.el.classList.add("held");
      w.el.classList.toggle("lift", !loose);
      w.el.style.transformOrigin = `${(e.clientX - r.left) / k}px ${(e.clientY - r.top) / k}px`;
      remove(w);
      setActive(w);
      tile(w.ws);
    }
    put(w, { ...at, x: at.x + dx, y: at.y + dy });
    goal = dropGoal(ev, w, loose);
    showGoal(goal);
  }, (ok) => {
    if (!w.held) { if (ok) click?.(); return; }
    showGoal(null);
    const from = w.ws;
    const to = ok ? goal || { ws: from } : { ws: from };
    const seen = w.el.getBoundingClientRect();
    w.held = false;
    w.el.classList.remove("held", "lift");
    w.el.style.transformOrigin = "";
    if (to.float && !zoomed) {
      const b = rectIn(w);
      w.float = { ...b, x: Math.min(Math.max(b.x, 90 - b.w), innerWidth - 90), y: Math.min(Math.max(b.y, 10), innerHeight - 90) };
      w.spot = null;
      w.el.style.zIndex = ++raised;
    } else if (w.float && to.ws === from) {
      w.float = { ...w.float };
    } else {
      w.float = null;
      insert(w, to.ws, to.target, to.before, to.side);
      const s = sections[to.ws - 1].getBoundingClientRect();
      const z = s.width / innerWidth;
      put(w, { x: (seen.left - s.left) / z, y: (seen.top - s.top) / z, w: seen.width / z, h: seen.height / z });
    }
    tile(from);
    if (to.ws !== from) tile(to.ws);
    changed();
    if (to.link && to.ws !== from) goTo(to.ws);
  });
}

/* ---- Resize: pull the gap between two tiles, a floating corner, or SUPER + right-drag ---- */
function splitAt(node, x, y) {
  if (!node || node.win) return null;
  const { box, side } = node;
  const gap = look.gapsIn * 2;
  const p = side === "w" ? x - box.x : y - box.y;
  const q = side === "w" ? y - box.y : x - box.x;
  const line = (box[side] - gap) * node.ratio;
  if (p >= line - 4 && p <= line + gap + 4 && q >= 0 && q <= box[side === "w" ? "h" : "w"]) return node;
  return splitAt(node.a, x, y) || splitAt(node.b, x, y);
}
const gapUnder = (e) => (e.target.matches?.(".space") && !zoomed && !isHome(current) ? splitAt(trees[current - 1], e.clientX, e.clientY) : null);
const nudge = (node, px) => { node.ratio = Math.min(0.85, Math.max(0.15, node.ratio + px / node.box[node.side])); };

function dragSplits(nodes, e) {
  let last = e;
  dragging = true;
  root.dataset.dragging = nodes.length > 1 ? "both" : nodes[0].side;
  follow(e, (ev) => {
    for (const n of nodes) nudge(n, n.side === "w" ? ev.clientX - last.clientX : ev.clientY - last.clientY);
    last = ev;
    tile(current, false);
  });
}
function dragSize(w, e) {
  if (w.full || phone()) return;
  if (!w.float) {
    const nodes = [];
    for (let n = w.node?.up; n; n = n.up) if (!nodes.some((o) => o.side === n.side)) nodes.push(n);
    if (nodes.length && !isHome(w.ws)) dragSplits(nodes, e);
    return;
  }
  const b = { ...w.float };
  dragging = true;
  root.dataset.dragging = "both";
  w.spot = null;
  follow(e, (ev) => {
    w.float = { ...b, w: Math.max(260, b.w + ev.clientX - e.clientX), h: Math.max(160, b.h + ev.clientY - e.clientY) };
    tile(w.ws, false);
  });
}

/* ---- Pointer ---- */
spaces.addEventListener("pointerdown", (e) => {
  const w = byEl.get(e.target.closest(".win"));
  if (zoomed) {
    e.preventDefault();
    const sec = e.target.closest(".space");
    if (w && e.button === 1) closeWin(w);
    else if (w && !e.button) dragWin(w, e, () => focusWin(w));
    else if (sec && !e.button) setOverview(false, Number(sec.dataset.n));
    return;
  }
  if (!w) {
    const split = !e.button && gapUnder(e);
    if (split) { e.preventDefault(); dragSplits([split], e); }
    return;
  }
  setActive(w);
  if (e.altKey && e.button === 2) { e.preventDefault(); return dragSize(w, e); }
  if (e.button) return;
  if (e.target.closest(".corner")) { e.preventDefault(); return dragSize(w, e); }
  const handle = e.target.closest(".grip") || (e.target.closest(".head") && !e.target.closest("button:not(.grip), input, a"));
  if ((e.altKey || handle) && !phone()) { e.preventDefault(); dragWin(w, e); }
}, true);
spaces.addEventListener("auxclick", (e) => zoomed && e.preventDefault());
spaces.addEventListener("click", (e) => {
  if (zoomed) { e.preventDefault(); e.stopPropagation(); return; }
  const w = byEl.get(e.target.closest(".win"));
  const b = e.target.closest(".ctl [data-do]");
  if (!w || !b) return;
  if (b.dataset.do === "close") closeWin(w);
  else if (b.dataset.do === "full") setFull(w);
  else toggleFloat(w);
}, true);
spaces.addEventListener("dblclick", (e) => {
  if (zoomed || e.target.closest("button, a, input") || !e.target.closest(".head")) return;
  setFull(byEl.get(e.target.closest(".win")));
});
// follow_mouse = 1, except while you type
spaces.addEventListener("pointerover", (e) => {
  if (e.pointerType !== "mouse" || zoomed || dragging || typing()) return;
  const w = byEl.get(e.target.closest(".win"));
  if (w && w.ws === current) setActive(w);
});
spaces.addEventListener("pointermove", (e) => {
  if (!dragging) spaces.dataset.gap = gapUnder(e)?.side || "";
});

/* ---- Overview (SUPER + G): the workspaces themselves, zoomed out, so every window stays live ---- */
const ov = $("#ov");
let spots = [];

function ovSpots() {
  const cols = 3;
  const rows = Math.ceil(sections.length / cols);
  const gap = phone() ? 12 : 22;
  const label = 30;
  const top = $(".bar").offsetHeight + (phone() ? 60 : 72);
  const room = { w: innerWidth - 2 * 24, h: innerHeight - top - dockEl.offsetHeight - 16 };
  const k = Math.min((room.w - gap * (cols - 1)) / cols / innerWidth, (room.h - rows * label - gap * (rows - 1)) / rows / innerHeight);
  const left = (innerWidth - cols * innerWidth * k - gap * (cols - 1)) / 2;
  spots = sections.map((_, i) => ({
    x: left + (i % cols) * (innerWidth * k + gap),
    y: top + Math.floor(i / cols) * (innerHeight * k + gap + label) + label,
    k,
  }));
  sections.forEach((s, i) => { s.style.transform = `translate(${spots[i].x}px, ${spots[i].y}px) scale(${k})`; });
  $$(".ov-tag").forEach((t, i) => Object.assign(t.style, { left: `${spots[i].x}px`, top: `${spots[i].y - label}px`, width: `${innerWidth * k}px` }));
}
function setOverview(on, to = current) {
  if (on === zoomed) return;
  const old = current;
  zoomed = on;
  if (on) {
    show();
    clearToasts();
    drawers.term && setDrawer("term", false);
    drawers.editor && setDrawer("editor", false);
    document.activeElement?.blur();
  }
  root.toggleAttribute("data-overview", on);
  ov.setAttribute("aria-hidden", !on);
  syncFull();
  const timing = { duration: still() ? 0 : 480, easing: EASE_MOVE };
  if (on) {
    ovSpots();
    sections.forEach((s, i) => s.animate([{ transform: `translate(${(i + 1 - old) * innerWidth}px, 0) scale(1)` }, { transform: s.style.transform }], timing));
  } else {
    sections.forEach((s) => (s.style.transform = ""));
    goTo(to, true);
    onWorkspace(to);
    spaces.style.scrollSnapType = "none";        // snapping would chase the moving workspaces
    const runs = sections.map((s, i) => s.animate([{ transform: `translate(${spots[i].x - (i + 1 - to) * innerWidth}px, ${spots[i].y}px) scale(${spots[i].k})` }, { transform: "none" }], timing).finished);
    Promise.allSettled(runs).then(() => { if (!zoomed) { spaces.style.scrollSnapType = ""; goTo(aim, true); } });
  }
  changed();
  wake();
}
sections.forEach((s, i) => {
  const b = document.createElement("button");
  b.className = "ov-tag";
  b.innerHTML = "<b></b><span></span>";
  b.firstChild.textContent = `WS ${i + 1}`;
  b.onclick = () => setOverview(false, i + 1);
  ov.append(b);
});

/* ---- Everything that lists windows: bar icons, dock dots, overview labels ---- */
function changed() {
  const apps = wins.filter((w) => !w.home);
  $("#bar-apps").replaceChildren(...apps.slice(0, 7).map((w) => {
    const b = document.createElement("button");
    b.className = "ib";
    b.title = `${w.title}, workspace ${w.ws}`;
    b.setAttribute("aria-label", `Go to ${w.title} on workspace ${w.ws}`);
    b.innerHTML = `<svg><use href="#i-${w.icon}"/></svg>`;
    b.onclick = () => focusWin(w);
    return b;
  }));
  $$(".dock-btn[data-open]").forEach((b) => b.toggleAttribute("data-running", apps.some((w) => w.app === b.dataset.open)));
  $$(".ov-tag").forEach((t, i) => {
    const n = onWs(i + 1).length;
    t.lastChild.textContent = n === 1 ? "1 window" : `${n} windows`;
    markCurrent(t, i + 1 === current);
  });
  $("#ov-count").textContent = `${wins.length} windows on ${new Set(wins.map((w) => w.ws)).size} workspaces`;
  syncDock();
  wake();
}
