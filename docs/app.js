/* Hyprland lilzieus — Architectural Showcase Interactive Controller */
(() => {
  const root = document.documentElement;
  const STORAGE_THEME = "lilzieus-site-theme";
  const STORAGE_PALETTE = "lilzieus-site-palette";

  /* ── 1. Palette & Dark/Light Mode ─────────────────────────────────── */
  const PALETTES = [
    { id: "lilzieus",    name: "Lilzieus",    sub: "Obsidian / Periwinkle", cols: ["#08090c", "#14171f", "#9ebaff", "#7dd3fc"] },
    { id: "catppuccin",  name: "Catppuccin",  sub: "Mocha / Latte",         cols: ["#0d0d14", "#1a1a29", "#89b4fa", "#94e2d5"] },
    { id: "gruvbox",     name: "Gruvbox",     sub: "Retro Earth",           cols: ["#17191a", "#282828", "#83a598", "#fabd2f"] },
    { id: "dracula",     name: "Dracula",     sub: "Violet Night",          cols: ["#13141a", "#232530", "#bd93f9", "#8be9fd"] },
    { id: "nord",        name: "Nord",        sub: "Arctic Frost",          cols: ["#161a21", "#252b36", "#88c0d0", "#81a1c1"] },
    { id: "tokyo-night", name: "Tokyo Night", sub: "Electric Indigo",       cols: ["#111219", "#1d202e", "#7aa2f7", "#7dcfff"] },
  ];

  const ROLE_LIST = [
    { name: "Accent",     var: "--accent" },
    { name: "On accent",  var: "--on-accent" },
    { name: "Secondary",  var: "--secondary" },
    { name: "Tertiary",   var: "--tertiary" },
    { name: "Success",    var: "--success" },
    { name: "Error",      var: "--error" },
    { name: "Canvas",     var: "--bg" },
    { name: "Surface",    var: "--surface-2" },
    { name: "Ink",        var: "--text" },
    { name: "Hairline",   var: "--rule-strong" },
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
        ? `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M4.93 19.07l1.41-1.41m11.32-11.32 1.41-1.41"/></svg>`
        : `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>`;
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

  /* Render palette strips & popover buttons */
  const palList = document.getElementById("palette-cards");
  if (palList) {
    palList.innerHTML = PALETTES.map((p) => `
      <button class="pal-strip" type="button" data-set-palette="${p.id}" aria-pressed="${p.id === savedPal}">
        <div class="pal-strip-info">
          <strong>${p.name}</strong>
          <span>${p.sub}</span>
        </div>
        <div class="pal-chips">
          ${p.cols.map(c => `<i style="background:${c}"></i>`).join("")}
        </div>
      </button>
    `).join("");
  }

  const popPalettes = document.getElementById("pop-palettes");
  if (popPalettes) {
    popPalettes.innerHTML = PALETTES.map((p) => `
      <button class="pop-pal-btn" type="button" data-set-palette="${p.id}" aria-pressed="${p.id === savedPal}">
        <span class="pop-dot" style="background:${p.cols[2]}"></span>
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
      lbl.textContent = "COPIED";
      setTimeout(() => {
        delete row.dataset.copied;
        lbl.textContent = row.dataset.hex;
      }, 1100);
    });
  }

  applyTheme(savedTheme);
  applyPalette(savedPal);

  document.addEventListener("click", (e) => {
    const palBtn = e.target.closest("[data-set-palette]");
    if (palBtn) { applyPalette(palBtn.dataset.setPalette); return; }
    const themeBtn = e.target.closest("[data-set-theme]");
    if (themeBtn) { applyTheme(themeBtn.dataset.setTheme); return; }
  });

  document.getElementById("mode-toggle")?.addEventListener("click", () => {
    applyTheme(root.dataset.theme === "dark" ? "light" : "dark");
  });

  /* Header popovers */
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
    if (!e.target.closest(".header-tools")) {
      document.querySelectorAll(".popover.open").forEach((p) => p.classList.remove("open"));
    }
  });

  /* ── 2. Hero Spring Cycling Accent Pill ───────────────────────────── */
  const cycleWrap = document.getElementById("hero-cycle");
  if (cycleWrap) {
    const words = [
      "whole desktop.",
      "dynamic island.",
      "live wallpaper.",
      "opacity pill.",
      "audio wave.",
      "lock screen.",
      "cursor theme.",
    ];
    let idx = 0;
    const setWidth = (el) => {
      const w = el.getBoundingClientRect().width;
      cycleWrap.style.width = `${Math.ceil(w + 40)}px`;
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

  /* ── 3. Live Telemetry Strip (Clock, Date, Day Progress) ──────────── */
  const teleClock = document.getElementById("tele-clock");
  const teleDate = document.getElementById("tele-date");
  const telePct = document.getElementById("tele-pct");
  const teleBar = document.getElementById("tele-bar");

  function tickTelemetry() {
    const now = new Date();
    const hh = String(now.getHours()).padStart(2, "0");
    const mm = String(now.getMinutes()).padStart(2, "0");
    const ss = String(now.getSeconds()).padStart(2, "0");
    if (teleClock) teleClock.textContent = `${hh}:${mm}:${ss}`;
    if (teleDate) {
      teleDate.textContent = now.toLocaleDateString("en-US", {
        weekday: "short", day: "2-digit", month: "short", year: "numeric"
      }).toUpperCase();
    }
    const pct = Math.round(((now.getHours() * 60 + now.getMinutes()) / 1440) * 100);
    if (telePct) telePct.textContent = `${pct}%`;
    if (teleBar) teleBar.style.width = `${pct}%`;
  }
  if (teleClock) {
    tickTelemetry();
    setInterval(tickTelemetry, 1000);
  }

  /* ── 4. Interactive Core Modules Showcase Console ─────────────────── */
  const MODULES = [
    {
      label: "01 / DYNAMIC ISLAND & LYRICS",
      src: "assets/screenshots/05-sidepanel.webp",
      lbIdx: 2,
      tags: ["SUPER + N", "lrclib.net", "SponsorBlock sync", "hyprsunset CTM"],
      subtabs: null,
    },
    {
      label: "02 / LAUNCHER & 27 THEMES",
      src: "assets/screenshots/03-launcher.webp",
      lbIdx: 3,
      tags: ["SUPER + A", "SUPER + V", "27 presets", "Matugen auto"],
      subtabs: [
        { label: "APPS", src: "assets/screenshots/03-launcher.webp", lbIdx: 3 },
        { label: "THEMES", src: "assets/screenshots/04-theme-picker.webp", lbIdx: 4 },
      ],
    },
    {
      label: "03 / TERMINAL & SCRATCHPADS",
      src: "assets/screenshots/02-terminal.webp",
      lbIdx: 1,
      tags: ["SUPER + T", "SUPER + R / E (Scratchpads)", "kitty · zsh · starship", "btop · cava · cmatrix"],
      subtabs: [
        { label: "TILED RICE", src: "assets/screenshots/02-terminal.webp", lbIdx: 1 },
        { label: "SCRATCHPADS", src: "assets/screenshots/12-scratchpads.webp", lbIdx: 11 },
      ],
    },
    {
      label: "04 / MINIMAL OPACITY PILL",
      src: "assets/screenshots/09-opacity.webp",
      lbIdx: 8,
      tags: ["SUPER + O", "Scroll anywhere ±5%", "5 quick presets", "65ms live response"],
      subtabs: null,
    },
  ];

  const consoleImg = document.getElementById("console-img");
  const consoleLabel = document.getElementById("console-label");
  const consoleTags = document.getElementById("console-tags");
  const consoleSubtabs = document.getElementById("console-subtabs");
  const consoleViewport = document.getElementById("console-viewport");

  function swapConsoleImg(src) {
    if (!consoleImg || consoleImg.getAttribute("src") === src) return;
    consoleImg.classList.add("fading");
    setTimeout(() => {
      consoleImg.src = src;
      requestAnimationFrame(() => consoleImg.classList.remove("fading"));
    }, 110);
  }

  function selectModule(index) {
    const mod = MODULES[index];
    if (!mod || !consoleImg) return;
    document.querySelectorAll(".console-tab").forEach((t, i) => {
      t.setAttribute("aria-selected", String(i === index));
    });
    swapConsoleImg(mod.src);
    consoleLabel.textContent = mod.label;
    consoleViewport.dataset.openLb = String(mod.lbIdx);
    consoleTags.innerHTML = mod.tags.map(t => `<span class="tag">${t}</span>`).join("");

    if (mod.subtabs) {
      consoleSubtabs.innerHTML = mod.subtabs.map((st, idx) => `
        <button type="button" data-sub-src="${st.src}" data-sub-lb="${st.lbIdx}" aria-pressed="${idx === 0}">${st.label}</button>
      `).join("");
    } else {
      consoleSubtabs.innerHTML = "";
    }
  }

  document.querySelectorAll(".console-tab").forEach((btn, idx) => {
    btn.addEventListener("click", () => selectModule(idx));
  });

  consoleSubtabs?.addEventListener("click", (e) => {
    const b = e.target.closest("button[data-sub-src]");
    if (!b || !consoleImg) return;
    consoleSubtabs.querySelectorAll("button").forEach(x => x.setAttribute("aria-pressed", String(x === b)));
    swapConsoleImg(b.dataset.subSrc);
    consoleViewport.dataset.openLb = b.dataset.subLb;
  });

  if (consoleImg) selectModule(0);

  /* ── 5. Copy Command Buttons ──────────────────────────────────────── */
  document.querySelectorAll("[data-copy]").forEach((btn) => {
    btn.addEventListener("click", () => {
      navigator.clipboard?.writeText(btn.dataset.copy).catch(() => {});
      const orig = btn.textContent;
      btn.classList.add("done");
      btn.textContent = "COPIED";
      setTimeout(() => {
        btn.classList.remove("done");
        btn.textContent = orig;
      }, 1400);
    });
  });

  /* ── 6. Native <dialog> Lightbox Gallery ──────────────────────────── */
  const GALLERY = [
    { src: "assets/screenshots/01-desktop.webp",           title: "Clean Desktop & Top AudioWave" },
    { src: "assets/screenshots/02-terminal.webp",          title: "Kitty · btop · cmatrix · cava · fastfetch" },
    { src: "assets/screenshots/05-sidepanel.webp",         title: "Dynamic Island · Calendar · Live Lyrics" },
    { src: "assets/screenshots/03-launcher.webp",          title: "Quickshell App Launcher" },
    { src: "assets/screenshots/04-theme-picker.webp",      title: "27 Theme Presets & Matugen Auto" },
    { src: "assets/screenshots/06-settings.webp",          title: "Settings — Appearance & Game Mode" },
    { src: "assets/screenshots/07-settings-keybinds.webp", title: "Interactive Keybinds Recorder" },
    { src: "assets/screenshots/08-wallpapers.webp",        title: "HyprQuickPaper (55 PNG + 19 Live MP4)" },
    { src: "assets/screenshots/09-opacity.webp",           title: "Minimal Bottom-Pill Opacity Switcher" },
    { src: "assets/screenshots/10-overview.webp",          title: "Fullscreen Workspace Overview" },
    { src: "assets/screenshots/11-lockscreen.webp",        title: "Quickshell Lock Screen" },
    { src: "assets/screenshots/12-scratchpads.webp",       title: "Slide-Down Scratchpads (kitty & Text Editor)" },
    { src: "assets/screenshots/13-dock.webp",              title: "Bottom Notch Dock & Stereo AudioWave" },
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
      countEl.textContent = `${String(cur + 1).padStart(2, "0")} / ${GALLERY.length}`;
      thumbsEl?.querySelectorAll(".viewer-thumb").forEach((el, idx) => {
        el.classList.toggle("active", idx === cur);
      });
    }

    document.addEventListener("click", (e) => {
      const opener = e.target.closest("[data-open-lb]");
      if (!opener) return;
      showSlide(Number(opener.dataset.openLb) || 0);
      dialog.showModal();
    });

    dialog.querySelector("#lb-prev")?.addEventListener("click", () => showSlide(cur - 1));
    dialog.querySelector("#lb-next")?.addEventListener("click", () => showSlide(cur + 1));
    dialog.querySelector("#lb-close")?.addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", (e) => { if (e.target === dialog) dialog.close(); });
    document.addEventListener("keydown", (e) => {
      if (!dialog.open) return;
      if (e.key === "ArrowLeft") showSlide(cur - 1);
      if (e.key === "ArrowRight") showSlide(cur + 1);
    });
  }

  /* ── 7. Docs Live Search ──────────────────────────────────────────── */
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

  /* ── 8. Scroll Reveal ─────────────────────────────────────────────── */
  const io = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting || entry.boundingClientRect.top < window.innerHeight) {
        entry.target.classList.add("in");
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.02, rootMargin: "0px 0px 80px 0px" });
  document.querySelectorAll("[data-rise]").forEach((el) => io.observe(el));

  /* ── 9. GitHub Stars ──────────────────────────────────────────────── */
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
