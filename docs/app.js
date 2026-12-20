/* Hyprland lilzieus Showcase Interactive Controller */
(() => {
  const root = document.documentElement;
  const STORAGE_THEME = "lilzieus-site-theme";
  const STORAGE_PALETTE = "lilzieus-site-palette";

  /* ── 1. Palette & Dark/Light Mode ─────────────────────────────────── */
  const PALETTES = [
    { id: "lilzieus",    name: "Lilzieus",    sub: "Obsidian & Lavender", bg: "#0e1318", s2: "#1b222b", accent: "#9ebaff", sec: "#89dceb" },
    { id: "catppuccin",  name: "Catppuccin",  sub: "Mocha / Latte",       bg: "#11111b", s2: "#1e1e2e", accent: "#89b4fa", sec: "#94e2d5" },
    { id: "gruvbox",     name: "Gruvbox",     sub: "Warm retro earth",    bg: "#1d2021", s2: "#282828", accent: "#83a598", sec: "#fabd2f" },
    { id: "dracula",     name: "Dracula",     sub: "Violet night",        bg: "#191a21", s2: "#282a36", accent: "#bd93f9", sec: "#8be9fd" },
    { id: "nord",        name: "Nord",        sub: "Arctic frost",        bg: "#1b2027", s2: "#2e3440", accent: "#88c0d0", sec: "#81a1c1" },
    { id: "tokyo-night", name: "Tokyo Night", sub: "Electric indigo",     bg: "#16161e", s2: "#1f2335", accent: "#7aa2f7", sec: "#7dcfff" },
  ];

  const ROLE_LIST = [
    { name: "Primary",           var: "--accent" },
    { name: "On primary",        var: "--on-accent" },
    { name: "Primary container", var: "--accent-c" },
    { name: "Secondary",         var: "--secondary" },
    { name: "Tertiary",          var: "--tertiary" },
    { name: "Error",             var: "--error" },
    { name: "Surface",           var: "--bg" },
    { name: "Surface high",      var: "--s3" },
    { name: "On surface",        var: "--text" },
    { name: "Outline",           var: "--line" },
  ];

  function rgbToHex(val) {
    const tmp = document.createElement("span");
    tmp.style.color = val;
    document.body.appendChild(tmp);
    const cs = getComputedStyle(tmp).color;
    tmp.remove();
    const m = cs.match(/\d+/g);
    if (!m || m.length < 3) return val.toUpperCase();
    return "#" + m.slice(0, 3).map(n => Number(n).toString(16).padStart(2, "0")).join("").toUpperCase();
  }

  function refreshSwatches() {
    const box = document.getElementById("role-swatches");
    if (!box) return;
    const cs = getComputedStyle(root);
    box.querySelectorAll(".role-row").forEach((row) => {
      const cssVar = row.dataset.var;
      const raw = cs.getPropertyValue(cssVar).trim();
      const hex = raw.startsWith("#") ? raw.toUpperCase() : rgbToHex(raw);
      row.dataset.hex = hex;
      const sw = row.querySelector(".role-swatch");
      const lbl = row.querySelector(".role-hex");
      if (sw) sw.style.background = `var(${cssVar})`;
      if (lbl && !row.dataset.copied) lbl.textContent = hex;
    });
  }

  function applyTheme(theme) {
    root.dataset.theme = theme;
    localStorage.setItem(STORAGE_THEME, theme);
    document.querySelectorAll("[data-set-theme]").forEach((btn) => {
      btn.setAttribute("aria-pressed", String(btn.dataset.setTheme === theme));
    });
    const modeBtn = document.getElementById("mode-toggle");
    if (modeBtn) {
      modeBtn.setAttribute("aria-label", theme === "dark" ? "Switch to light mode" : "Switch to dark mode");
      modeBtn.innerHTML = theme === "dark"
        ? `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M4.93 19.07l1.41-1.41m11.32-11.32 1.41-1.41"/></svg>`
        : `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>`;
    }
    requestAnimationFrame(refreshSwatches);
  }

  function applyPalette(pal) {
    if (pal === "lilzieus") {
      delete root.dataset.palette;
    } else {
      root.dataset.palette = pal;
    }
    localStorage.setItem(STORAGE_PALETTE, pal);
    document.querySelectorAll("[data-set-palette]").forEach((btn) => {
      btn.setAttribute("aria-pressed", String(btn.dataset.setPalette === pal));
    });
    requestAnimationFrame(refreshSwatches);
  }

  const savedTheme = localStorage.getItem(STORAGE_THEME) || "dark";
  const savedPal = localStorage.getItem(STORAGE_PALETTE) || "lilzieus";

  /* Build palette cards & swatches if present */
  const palGrid = document.getElementById("palette-cards");
  if (palGrid) {
    palGrid.innerHTML = PALETTES.map((p) => `
      <button class="pal-card" type="button" data-set-palette="${p.id}" aria-pressed="${p.id === savedPal}">
        <div class="pal-preview" style="background:${p.bg}">
          <div class="pal-bars">
            <i style="background:${p.s2};width:100%"></i>
            <i style="background:${p.sec};width:65%"></i>
          </div>
          <div class="pal-orb" style="background:${p.accent}"></div>
        </div>
        <strong>${p.name}</strong>
        <span>${p.sub}</span>
      </button>
    `).join("");
  }

  const popPalettes = document.getElementById("pop-palettes");
  if (popPalettes) {
    popPalettes.innerHTML = PALETTES.map((p) => `
      <button class="pop-pal-btn" type="button" data-set-palette="${p.id}" aria-pressed="${p.id === savedPal}">
        <span class="pop-dot" style="background:${p.accent}"></span>
        <span>${p.name}</span>
      </button>
    `).join("");
  }

  const roleBox = document.getElementById("role-swatches");
  if (roleBox) {
    roleBox.innerHTML = ROLE_LIST.map((r) => `
      <button class="role-row" type="button" data-var="${r.var}" title="Click to copy hex">
        <span class="role-left">
          <span class="role-swatch" style="background:var(${r.var})"></span>
          <span class="role-name">${r.name}</span>
        </span>
        <span class="role-hex"></span>
      </button>
    `).join("");

    roleBox.addEventListener("click", (e) => {
      const row = e.target.closest(".role-row");
      if (!row || !row.dataset.hex) return;
      navigator.clipboard?.writeText(row.dataset.hex).catch(() => {});
      const lbl = row.querySelector(".role-hex");
      row.dataset.copied = "1";
      lbl.textContent = `Copied ${row.dataset.hex}`;
      setTimeout(() => {
        delete row.dataset.copied;
        lbl.textContent = row.dataset.hex;
      }, 1300);
    });
  }

  applyTheme(savedTheme);
  applyPalette(savedPal);

  document.addEventListener("click", (e) => {
    const palBtn = e.target.closest("[data-set-palette]");
    if (palBtn) {
      applyPalette(palBtn.dataset.setPalette);
      return;
    }
    const themeBtn = e.target.closest("[data-set-theme]");
    if (themeBtn) {
      applyTheme(themeBtn.dataset.setTheme);
      return;
    }
  });

  const modeBtn = document.getElementById("mode-toggle");
  if (modeBtn) {
    modeBtn.addEventListener("click", () => {
      applyTheme(root.dataset.theme === "dark" ? "light" : "dark");
    });
  }

  /* Header Popovers */
  function wirePopover(btnId, popId) {
    const btn = document.getElementById(btnId);
    const pop = document.getElementById(popId);
    if (!btn || !pop) return;
    btn.addEventListener("click", (e) => {
      e.stopPropagation();
      const willOpen = !pop.classList.contains("open");
      document.querySelectorAll(".popover.open").forEach((p) => p.classList.remove("open"));
      if (willOpen) pop.classList.add("open");
      btn.setAttribute("aria-expanded", String(willOpen));
    });
  }
  wirePopover("pal-toggle", "pal-popover");
  wirePopover("mobile-menu-btn", "mobile-popover");
  document.addEventListener("click", (e) => {
    if (!e.target.closest(".util-pill")) {
      document.querySelectorAll(".popover.open").forEach((p) => p.classList.remove("open"));
    }
  });

  /* ── 2. Hero Cycling Word Pill ────────────────────────────────────── */
  const cycleWrap = document.getElementById("hero-cycle");
  if (cycleWrap) {
    const words = [
      "whole desktop.",
      "dynamic island.",
      "live wallpaper.",
      "audio wave.",
      "lock screen.",
      "screenshot tool.",
      "cursor theme.",
    ];
    let idx = 0;
    const setWidth = (el) => {
      const w = el.getBoundingClientRect().width;
      cycleWrap.style.width = `${Math.ceil(w + 36)}px`;
    };
    const first = cycleWrap.querySelector(".ht-word");
    if (first) requestAnimationFrame(() => setWidth(first));

    setInterval(() => {
      const current = cycleWrap.querySelector(".ht-word.in") || cycleWrap.firstElementChild;
      idx = (idx + 1) % words.length;
      const next = document.createElement("span");
      next.className = "ht-word in";
      next.textContent = words[idx];
      cycleWrap.appendChild(next);
      setWidth(next);
      if (current) {
        current.classList.remove("in");
        current.classList.add("out");
        setTimeout(() => current.remove(), 420);
      }
    }, 2600);
  }

  /* ── 3. Live Desktop Widgets (Clock, Calendar, Day Ring) ──────────── */
  const clkH = document.getElementById("w-hour");
  const clkM = document.getElementById("w-min");
  const clkDate = document.getElementById("w-date-line");
  const todayDow = document.getElementById("w-dow");
  const todayDom = document.getElementById("w-dom");
  const todayMon = document.getElementById("w-mon");
  const ringFg = document.getElementById("w-ring-fg");
  const ringPct = document.getElementById("w-ring-pct");
  const ringLeft = document.getElementById("w-ring-left");

  function tickWidgets() {
    const now = new Date();
    const hh = String(now.getHours()).padStart(2, "0");
    const mm = String(now.getMinutes()).padStart(2, "0");
    const ss = String(now.getSeconds()).padStart(2, "0");
    if (clkH) clkH.textContent = hh;
    if (clkM) clkM.textContent = mm;
    if (clkDate) clkDate.textContent = `${hh}:${mm}:${ss}`;
    if (todayDow) todayDow.textContent = now.toLocaleDateString("en-US", { weekday: "long" });
    if (todayDom) todayDom.textContent = String(now.getDate());
    if (todayMon) todayMon.textContent = now.toLocaleDateString("en-US", { month: "long", year: "numeric" });

    if (ringFg && ringPct && ringLeft) {
      const minsPassed = now.getHours() * 60 + now.getMinutes();
      const pct = Math.round((minsPassed / 1440) * 100);
      const minsLeft = 1440 - minsPassed;
      const lh = Math.floor(minsLeft / 60);
      const lm = minsLeft % 60;
      const circ = 2 * Math.PI * 28;
      ringFg.style.strokeDasharray = `${circ}`;
      ringFg.style.strokeDashoffset = `${circ * (1 - pct / 100)}`;
      ringPct.textContent = `${pct}%`;
      ringLeft.textContent = `${lh}h ${lm}m left today`;
    }
  }
  if (clkH || todayDom) {
    tickWidgets();
    setInterval(tickWidgets, 1000);
  }

  /* ── 4. Real Audio Sound Pads (.oga from Quickshell) ──────────────── */
  const audioCache = new Map();
  document.querySelectorAll(".pad[data-sound]").forEach((pad) => {
    pad.addEventListener("click", () => {
      const file = pad.dataset.sound;
      let audio = audioCache.get(file);
      if (!audio) {
        audio = new Audio(`assets/sounds/${file}.oga`);
        audioCache.set(file, audio);
      }
      audio.currentTime = 0;
      audio.play().catch(() => {});
      pad.classList.remove("playing");
      void pad.offsetWidth;
      pad.classList.add("playing");
      clearTimeout(pad._t);
      pad._t = setTimeout(() => pad.classList.remove("playing"), 650);
    });
  });

  /* ── 5. Feature Card Image Tab Switcher ───────────────────────────── */
  document.querySelectorAll("[data-tab-target]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const targetId = btn.dataset.tabTarget;
      const src = btn.dataset.src;
      const group = btn.closest(".tab-switch");
      if (group) {
        group.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", String(b === btn)));
      }
      const img = document.getElementById(targetId);
      if (img && src) img.src = src;
    });
  });

  /* ── 6. Copy Command Buttons ──────────────────────────────────────── */
  document.querySelectorAll("[data-copy]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const text = btn.dataset.copy;
      navigator.clipboard?.writeText(text).catch(() => {});
      const orig = btn.textContent;
      btn.classList.add("done");
      btn.textContent = "Copied!";
      setTimeout(() => {
        btn.classList.remove("done");
        btn.textContent = orig;
      }, 1500);
    });
  });

  /* ── 7. Native <dialog> Lightbox Gallery ──────────────────────────── */
  const GALLERY = [
    { src: "assets/screenshots/01-desktop.webp",           title: "Clean Desktop & Top AudioWave",       tag: "Desktop" },
    { src: "assets/screenshots/02-terminal.webp",          title: "Kitty · btop · cmatrix · cava · fastfetch", tag: "Terminal" },
    { src: "assets/screenshots/05-sidepanel.webp",         title: "Dynamic Island · Calendar · Lyrics",  tag: "SidePanel" },
    { src: "assets/screenshots/03-launcher.webp",          title: "Quickshell App Launcher",             tag: "Launcher" },
    { src: "assets/screenshots/04-theme-picker.webp",      title: "27 Theme Presets & Matugen Auto",     tag: "Themes" },
    { src: "assets/screenshots/06-settings.webp",          title: "Settings — Appearance & Game Mode",   tag: "Settings" },
    { src: "assets/screenshots/07-settings-keybinds.webp", title: "Interactive Keybinds Recorder",       tag: "Keybinds" },
    { src: "assets/screenshots/08-wallpapers.webp",        title: "HyprQuickPaper (55 PNG + 19 Live MP4)", tag: "Wallpapers" },
    { src: "assets/screenshots/09-opacity.webp",           title: "Per-Window Live Opacity Switcher",    tag: "Opacity" },
    { src: "assets/screenshots/10-overview.webp",          title: "Fullscreen Workspace Overview",       tag: "Overview" },
    { src: "assets/screenshots/11-lockscreen.webp",        title: "Quickshell Lock Screen",              tag: "Lock" },
  ];

  const dialog = document.getElementById("lightbox");
  if (dialog) {
    let cur = 0;
    const imgEl = dialog.querySelector("#lb-img");
    const titleEl = dialog.querySelector("#lb-title");
    const countEl = dialog.querySelector("#lb-count");
    const thumbsEl = dialog.querySelector("#lb-thumbs");

    if (thumbsEl) {
      thumbsEl.innerHTML = GALLERY.map((g, i) => `
        <button class="viewer-thumb" type="button" data-lb-idx="${i}" aria-label="${g.title}">
          <img src="${g.src}" alt="${g.title}" loading="lazy" />
        </button>
      `).join("");
      thumbsEl.addEventListener("click", (e) => {
        const t = e.target.closest("[data-lb-idx]");
        if (t) showSlide(Number(t.dataset.lbIdx));
      });
    }

    function showSlide(i) {
      cur = (i + GALLERY.length) % GALLERY.length;
      const item = GALLERY[cur];
      imgEl.src = item.src;
      imgEl.alt = item.title;
      titleEl.textContent = item.title;
      countEl.textContent = `${cur + 1} of ${GALLERY.length}`;
      thumbsEl?.querySelectorAll(".viewer-thumb").forEach((el, idx) => {
        el.classList.toggle("active", idx === cur);
      });
    }

    document.querySelectorAll("[data-open-lb]").forEach((el) => {
      el.addEventListener("click", () => {
        showSlide(Number(el.dataset.openLb) || 0);
        dialog.showModal();
      });
    });

    dialog.querySelector("#lb-prev")?.addEventListener("click", () => showSlide(cur - 1));
    dialog.querySelector("#lb-next")?.addEventListener("click", () => showSlide(cur + 1));
    dialog.querySelector("#lb-close")?.addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", (e) => {
      if (e.target === dialog) dialog.close();
    });
    document.addEventListener("keydown", (e) => {
      if (!dialog.open) return;
      if (e.key === "ArrowLeft") showSlide(cur - 1);
      if (e.key === "ArrowRight") showSlide(cur + 1);
    });
  }

  /* ── 8. Docs / Keybinds Live Search ───────────────────────────────── */
  const searchInput = document.getElementById("docs-search");
  if (searchInput) {
    searchInput.addEventListener("input", () => {
      const q = searchInput.value.trim().toLowerCase();
      document.querySelectorAll(".doc-section").forEach((sec) => {
        const rows = sec.querySelectorAll("tbody tr");
        if (rows.length > 0) {
          let any = false;
          rows.forEach((tr) => {
            const match = !q || tr.textContent.toLowerCase().includes(q);
            tr.hidden = !match;
            if (match) any = true;
          });
          sec.hidden = !any && !sec.querySelector("h2").textContent.toLowerCase().includes(q);
        } else {
          sec.hidden = Boolean(q) && !sec.textContent.toLowerCase().includes(q);
        }
      });
    });
  }

  /* ── 9. Scroll Reveal Observer ────────────────────────────────────── */
  const io = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("in");
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.08, rootMargin: "0px 0px -24px 0px" });

  document.querySelectorAll("[data-rise]").forEach((el) => io.observe(el));

  /* ── 10. GitHub Repo Stars (graceful fallback) ────────────────────── */
  fetch("https://api.github.com/repos/lilzieusrye/hyprland-lilzieus")
    .then((r) => (r.ok ? r.json() : null))
    .then((data) => {
      if (!data || typeof data.stargazers_count !== "number") return;
      document.querySelectorAll("[data-gh-stars]").forEach((el) => {
        el.textContent = String(data.stargazers_count);
      });
    })
    .catch(() => {});
})();
