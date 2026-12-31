// The trackpad pictures behave like the app: a finger moves a level by how far it travels,
// from wherever it lands.
const $ = (selector, root = document) => root.querySelector(selector);
const clamp = (value, low = 0, high = 1) => Math.min(high, Math.max(low, value));
const still = matchMedia("(prefers-reduced-motion: reduce)").matches;

// A disk image is no use on a phone, so there the main button passes the page on instead.
const send = $("[data-send]");
if (send && navigator.share && /iPhone|iPad|Android/.test(navigator.userAgent)) {
  send.textContent = "Send to my Mac";
  send.addEventListener("click", (event) => {
    event.preventDefault();
    navigator.share({ title: document.title, url: "https://touchdeck.vercel.app/" }).catch(() => {});
  });
}

const hud = $(".hud");
let hiding;
function show(icon, level, words) {
  $("use", hud).setAttribute("href", `#${icon}`);
  hud.style.setProperty("--v", level);
  $("output", hud).textContent = words;
  $(".hud__bar", hud).hidden = level === null;
  hud.classList.add("is-on");
  clearTimeout(hiding);
  hiding = setTimeout(() => hud.classList.remove("is-on"), 1100);
}

const hero = $(".hero");
if (hero) {
  const pad = $(".pad", hero), finger = $(".finger", pad), dim = $(".dim");
  const length = 226; // seconds of the song on the bottom edge
  const clock = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
  const levels = { brightness: 0.75, volume: 0.5, position: 0.36 };
  let muted = false;

  const effects = {
    brightness(v) {
      dim.style.opacity = (Math.max(0, 0.75 - v) / 0.75) * 0.78;
      pad.style.backgroundColor = `color-mix(in srgb, #fff ${Math.round(Math.max(0, v - 0.75) * 400)}%, var(--glass))`;
      return ["sun", `${Math.round(v * 100)}%`];
    },
    volume: (v) => [muted || v === 0 ? "muted" : "speaker", muted ? "Muted" : `${Math.round(v * 100)}%`],
    position: (v) => ["play", clock(v * length)],
  };
  function set(edge, value, quiet) {
    const name = edge.dataset.controls;
    levels[name] = clamp(value);
    const [icon, words] = effects[name](levels[name]);
    edge.style.setProperty("--v", name === "volume" && muted ? 0 : levels[name]);
    edge.setAttribute("aria-valuenow", Math.round(levels[name] * 100));
    edge.setAttribute("aria-valuetext", words);
    if (!quiet) show(icon, name === "volume" && muted ? 0 : levels[name], words);
  }
  const place = (x, y) => { finger.style.left = `${x}px`; finger.style.top = `${y}px`; };

  let demo;
  const stopDemo = () => { cancelAnimationFrame(demo); finger.classList.remove("is-on"); };
  for (const edge of pad.querySelectorAll(".edge")) {
    const across = edge.dataset.controls === "position";
    set(edge, levels[edge.dataset.controls], true);
    let last = null, lastTap = 0, travel = 0;
    edge.addEventListener("pointerdown", (event) => {
      stopDemo();
      event.preventDefault();
      edge.focus({ preventScroll: true });
      edge.setPointerCapture(event.pointerId);
      edge.classList.add("is-on");
      last = across ? event.clientX : event.clientY;
      travel = 0;
      follow(event);
    });
    const follow = (event) => {
      const box = pad.getBoundingClientRect();
      place(clamp(event.clientX, box.left + 20, box.right - 20) - box.left, clamp(event.clientY, box.top + 20, box.bottom - 20) - box.top);
      finger.classList.add("is-on");
    };
    edge.addEventListener("pointermove", (event) => {
      if (last === null) return;
      const now = across ? event.clientX : event.clientY;
      const step = across ? (now - last) / edge.clientWidth : (last - now) / edge.clientHeight;
      travel += Math.abs(now - last);
      last = now;
      if (step && travel > 3) {
        if (edge.dataset.controls === "volume") muted = false;
        set(edge, levels[edge.dataset.controls] + step);
      }
      follow(event);
    });
    const lift = (event) => {
      if (last === null) return;
      last = null;
      edge.classList.remove("is-on");
      finger.classList.remove("is-on");
      if (event.type !== "pointerup" || travel > 6) return;
      if (event.timeStamp - lastTap < 350) { doubleTap(edge); lastTap = 0; } else lastTap = event.timeStamp;
    };
    edge.addEventListener("pointerup", lift);
    edge.addEventListener("pointercancel", lift);
    edge.addEventListener("keydown", (event) => {
      const step = { ArrowUp: 0.05, ArrowRight: 0.05, ArrowDown: -0.05, ArrowLeft: -0.05 }[event.key];
      const end = { Home: 0, End: 1 }[event.key];
      if (event.key === "Enter") { event.preventDefault(); doubleTap(edge); return; }
      if (step === undefined && end === undefined) return;
      event.preventDefault();
      stopDemo();
      if (edge.dataset.controls === "volume") muted = false;
      set(edge, end ?? levels[edge.dataset.controls] + step);
    });
  }
  let playing = true;
  function doubleTap(edge) {
    const name = edge.dataset.controls;
    if (name === "volume") { muted = !muted; set(edge, levels.volume); }
    if (name === "position") { playing = !playing; show(playing ? "play" : "pause", levels.position, playing ? "Playing" : "Paused"); }
  }

  // Once, on load: a finger dims the page along the left edge and brings it back.
  const left = $(".edge--left", pad);
  if (!still) {
    const from = performance.now() + 900, time = 2600;
    const frame = (now) => {
      const t = clamp((now - from) / time);
      if (t > 0) {
        const wave = Math.sin(t * Math.PI) ** 2;
        set(left, 0.75 - wave * 0.3);
        place(left.offsetLeft + left.clientWidth / 2, left.offsetTop + left.clientHeight * (0.36 + wave * 0.26));
        finger.classList.toggle("is-on", t < 1);
      }
      if (t < 1) demo = requestAnimationFrame(frame);
    };
    demo = requestAnimationFrame(frame);
  }
  // The rest of the page is always read at full brightness.
  new IntersectionObserver(([entry]) => {
    if (!entry.isIntersecting && levels.brightness < 0.75) { stopDemo(); set(left, 0.75, true); }
  }, { threshold: 0.15 }).observe(hero);
}

// Drawing a zone
const draw = $(".draw");
if (draw) {
  const zone = $(".mine", draw), size = $(".size"), width = 142.7, height = 85.1;
  let action = "Mission Control", box = { x: 0.52, y: 0.2, w: 0.27, h: 0.34 }, start = null, inside = false;
  const paint = () => {
    Object.assign(zone.style, { left: `${box.x * 100}%`, top: `${box.y * 100}%`, width: `${box.w * 100}%`, height: `${box.h * 100}%` });
    zone.textContent = action;
    zone.setAttribute("aria-label", `Your zone: ${action}. Press Return to try it, arrow keys to move it.`);
    size.textContent = `Your zone: ${Math.round(box.w * width)} × ${Math.round(box.h * height)} mm. Double-click it to try it.`;
  };
  const run = () => {
    zone.classList.add("is-hit");
    setTimeout(() => zone.classList.remove("is-hit"), 260);
    show("spark", null, action);
  };
  const at = (event) => {
    const r = draw.getBoundingClientRect();
    return { x: clamp((event.clientX - r.left) / r.width, 0.09, 0.91), y: clamp((event.clientY - r.top) / r.height, 0.03, 0.86) };
  };
  draw.addEventListener("pointerdown", (event) => {
    inside = event.target === zone;
    if (inside) return;
    event.preventDefault();
    start = at(event);
    draw.setPointerCapture(event.pointerId);
  });
  draw.addEventListener("pointermove", (event) => {
    if (!start) return;
    const p = at(event), w = Math.abs(p.x - start.x), h = Math.abs(p.y - start.y);
    if (w < 0.03 && h < 0.03) return;
    // The app's smallest zone is 6% of the trackpad each way.
    box = { w: Math.max(w, 0.06), h: Math.max(h, 0.1), x: Math.min(p.x, start.x), y: Math.min(p.y, start.y) };
    box.x = Math.min(box.x, 0.91 - box.w);
    box.y = Math.min(box.y, 0.86 - box.h);
    paint();
  });
  for (const type of ["pointerup", "pointercancel"]) draw.addEventListener(type, () => { start = null; });
  zone.addEventListener("dblclick", run);
  zone.addEventListener("keydown", (event) => {
    const step = { ArrowUp: [0, -0.02], ArrowDown: [0, 0.02], ArrowLeft: [-0.02, 0], ArrowRight: [0.02, 0] }[event.key];
    if (event.key === "Enter" || event.key === " ") { event.preventDefault(); run(); }
    if (!step) return;
    event.preventDefault();
    box.x = clamp(box.x + step[0], 0.09, 0.91 - box.w);
    box.y = clamp(box.y + step[1], 0.03, 0.86 - box.h);
    paint();
  });
  for (const chip of document.querySelectorAll(".chip")) {
    chip.addEventListener("click", () => {
      document.querySelectorAll(".chip").forEach((c) => c.setAttribute("aria-pressed", c === chip));
      action = chip.textContent;
      paint();
      run();
    });
  }
  paint();
}

// Profiles, as the app ships them. Brightness, Volume and Scrub come from the main setup.
const tabs = [...document.querySelectorAll(".tab")];
if (tabs.length) {
  const map = $(".map");
  const profiles = {
    browsers: { c: ["Previous tab", "Next tab", "Screenshot", "Reopen tab"], l: "Brightness", r: "Volume", b: "Scrub the video", k: "New tab", own: "k", say: "For Safari, Chrome, Arc, Brave, Edge and Firefox. The side edges stay as they were." },
    vscode: { c: ["Save", "Format", "Terminal", "Commands"], l: "Zoom", r: "Scroll", b: "Scroll sideways", k: "Run tests", own: "lrbk", say: "For VS Code and Cursor. Zoom with your left hand, scroll with your right." },
    terminal: { c: ["Previous tab", "Next tab", "New tab", "Clear"], l: "Brightness", r: "Scrollback", b: "Scrub", k: "git status", own: "rk", say: "For Terminal, iTerm2, Ghostty and Warp. The corner types a command and waits for Return." },
    figma: { c: ["Move", "Frame", "Rectangle", "Text"], l: "Zoom", r: "Scroll", b: "Undo and redo", k: "", own: "lrb", say: "For Figma. Slide back along the bottom to undo, forward to redo." },
    video: { c: ["Undo", "Redo", "Play", "Export"], l: "Zoom", r: "Playback", b: "Frame by frame", k: "", own: "lrb", say: "For Final Cut Pro, iMovie, Premiere Pro and DaVinci Resolve." },
  };
  const pick = (tab, focus) => {
    const p = profiles[tab.dataset.profile];
    tabs.forEach((t) => { t.setAttribute("aria-selected", t === tab); t.tabIndex = t === tab ? 0 : -1; });
    p.c.forEach((label, i) => { $(`.c${i + 1}`, map).textContent = label; });
    for (const side of ["l", "r", "b", "k"]) {
      const part = $(`.${side}`, map);
      (part.firstElementChild ?? part).textContent = p[side];
      part.classList.toggle("own", p.own.includes(side));
      part.classList.toggle("off", !p[side]);
    }
    $(".say", map).textContent = p.say;
    map.parentElement.setAttribute("aria-labelledby", tab.id);
    if (focus) tab.focus();
  };
  tabs.forEach((tab, i) => {
    tab.addEventListener("click", () => pick(tab));
    tab.addEventListener("keydown", (event) => {
      const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[event.key];
      if (!step) return;
      event.preventDefault();
      pick(tabs[(i + step + tabs.length) % tabs.length], true);
    });
  });
}
