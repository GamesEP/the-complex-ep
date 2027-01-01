/*
  The viewport simulator. Reproduces src/client/ui/ScreenMetrics.luau:

    scale   = clamp(floor(min(w/1280, h/720) / 0.05) * 0.05, 0.70, 1)
    compact = w < 900 or h < 500
    room    = viewport / scale          (design units: what every panel is written in)
    inset   = 58 / scale                (Roblox's top bar, Layout.inset())
    band    = touch ? 2*26 + 2*74 : 0   (Layout.band(): thumbstick strip)

  A page is a set of <section data-state="id" data-label="Label" data-backdrop="run"> blocks.
  Each one is a full `Scaled.Frame`: position its children absolutely, in design units.

  URL hash: #device=phone&input=touch&state=boss&bare=1
*/
(function () {
  "use strict";

  var REFERENCE = { w: 1280, h: 720 };
  var MIN_SCALE = 0.7;
  var SCALE_STEP = 0.05;
  var COMPACT_W = 900;
  var COMPACT_H = 500;
  var GUI_INSET_PX = 58;
  var THUMBSTICK_RADIUS = 74;
  var TOUCH_MARGIN = 26;
  var JUMP_PX = 102;
  var JUMP_TABLET_PX = 148;

  var DEVICES = {
    pc: { label: "PC · 1280×720", w: 1280, h: 720, input: "kbm" },
    hd: { label: "PC · 1920×1080", w: 1920, h: 1080, input: "kbm" },
    tablet: { label: "Tablet · 1024×768", w: 1024, h: 768, input: "touch" },
    phone: { label: "Móvil · 667×375", w: 667, h: 375, input: "touch" },
    phonexl: { label: "Móvil · 844×390", w: 844, h: 390, input: "touch" },
    portrait: { label: "Móvil vertical · 375×667", w: 375, h: 667, input: "touch" },
  };
  var INPUTS = { kbm: "Teclado y ratón", gamepad: "Mando", touch: "Táctil" };

  function metrics(w, h) {
    var fit = Math.min(w / REFERENCE.w, h / REFERENCE.h);
    var scale = Math.floor(fit / SCALE_STEP + 1e-9) * SCALE_STEP;
    scale = Math.max(MIN_SCALE, Math.min(1, scale));
    return { scale: scale, compact: w < COMPACT_W || h < COMPACT_H, roomW: w / scale, roomH: h / scale };
  }

  // Read before the hash is rewritten without it.
  var MEASURE = /[#&]measure=1/.test(location.hash);
  var ASKED_STATE = (/[#&]state=([^&]*)/.exec(location.hash) || [])[1];

  // tools/measure.sh: where the active state puts every element tagged data-m, in design units from
  // the room's top-left. The Luau names its instances the same (tools/measure-studio.luau).
  function writeMeasure(room, scale, problem) {
    var origin = room.getBoundingClientRect();
    var seen = {}, lines = [];
    if (problem) lines.push("ERROR " + problem);
    Array.prototype.forEach.call(room.querySelectorAll("section.is-active [data-m]"), function (node) {
      var name = node.getAttribute("data-m");
      var r = node.getBoundingClientRect();
      // Not drawn in this state or on this device: the game does not mount it either.
      if (r.width === 0 && r.height === 0) return;
      if (seen[name]) { lines.push("ERROR duplicate data-m " + name); return; }
      seen[name] = true;
      lines.push(name + " " + ((r.left - origin.left) / scale).toFixed(1) + " " + ((r.top - origin.top) / scale).toFixed(1) +
        " " + (r.width / scale).toFixed(1) + " " + (r.height / scale).toFixed(1));
    });
    lines.sort();
    var old = document.getElementById("mk-measure");
    if (old) old.remove();
    var pre = document.createElement("pre");
    pre.id = "mk-measure";
    pre.hidden = true;
    pre.textContent = "\n" + lines.join("\n") + "\n";
    document.body.appendChild(pre);
  }

  function readHash() {
    var out = {};
    location.hash.replace(/^#/, "").split("&").forEach(function (pair) {
      var kv = pair.split("=");
      if (kv[0]) out[decodeURIComponent(kv[0])] = decodeURIComponent(kv[1] || "");
    });
    return out;
  }

  function el(tag, cls, html) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (html != null) node.innerHTML = html;
    return node;
  }

  // ---- ornaments: expand the short <i> tags into the frames GothicOrnaments.luau builds
  var RUNE_L = '<svg width="12" height="18" viewBox="0 0 12 18" fill="none" stroke-width="2"><path d="M4 1v16M4 4l6 4M4 12l6-4"/></svg>';
  var RUNE_R = '<svg width="12" height="18" viewBox="0 0 12 18" fill="none" stroke-width="2"><path d="M4 1v16M4 4l6 4M4 12l6-4M4 10l7 7"/></svg>';

  function expandOrnaments(root) {
    root.querySelectorAll("i.spikes:empty").forEach(function (node) {
      if (node.dataset.size) node.style.setProperty("--sz", node.dataset.size + "px");
      var html = "";
      ["tl", "tr", "bl", "br"].forEach(function (corner) {
        html += '<b class="' + corner + '"></b>';
        if (node.hasAttribute("data-spiky")) html += '<s class="' + corner + '"></s>';
      });
      if (node.hasAttribute("data-winged")) html += '<u class="tl"></u><u class="tr"></u>';
      node.innerHTML = html;
    });
    root.querySelectorAll("i.skull-crest:empty").forEach(function (node) {
      node.innerHTML = '<span class="wing l"></span><span class="wing r"></span><span class="crown"></span><span class="skull"></span><span class="jaw"></span>';
    });
    root.querySelectorAll("i.medallion:empty").forEach(function (node) {
      node.innerHTML = "<b></b>";
    });
    root.querySelectorAll("i.chain-flanks:empty").forEach(function (node) {
      node.innerHTML =
        '<span class="flank l"><span class="ember"></span><span class="link"></span><span class="tablet">' + RUNE_L + "</span></span>" +
        '<span class="flank r"><span class="ember"></span><span class="link"></span><span class="tablet">' + RUNE_R + "</span></span>";
    });
    root.querySelectorAll("i.watermark:empty").forEach(function (node) {
      node.innerHTML = '<span class="top"></span><span class="tip"></span><span class="staff"></span><span class="dia"></span><span class="w l"></span><span class="w r"></span>';
    });
  }

  function start() {
    var body = document.body;
    var sections = Array.prototype.slice.call(document.querySelectorAll("body > section[data-state]"));
    var hash = readHash();
    var state = {
      device: DEVICES[hash.device] ? hash.device : body.dataset.device || "pc",
      input: INPUTS[hash.input] ? hash.input : null,
      state: hash.state || (sections[0] && sections[0].dataset.state),
      bare: hash.bare === "1",
    };
    if (!sections.some(function (s) { return s.dataset.state === state.state; })) {
      // tools/shot.sh reads this: a picture of another state would pass for the one asked for.
      if (hash.state) console.error("mockup: no state " + hash.state);
      state.state = sections[0] && sections[0].dataset.state;
    }

    // ---- chrome
    var toolbar = el("div", "mk-toolbar");
    var home = el("a", "mk-home", "◂ Pantallas");
    home.href = body.dataset.home || "index.html";
    toolbar.appendChild(home);
    toolbar.appendChild(el("span", "mk-title", body.dataset.screen || document.title));
    toolbar.appendChild(el("span", "mk-src", body.dataset.source || ""));
    toolbar.appendChild(el("span", "mk-spacer"));

    var deviceSelect = el("select");
    Object.keys(DEVICES).forEach(function (key) {
      var option = el("option", null, DEVICES[key].label);
      option.value = key;
      deviceSelect.appendChild(option);
    });
    var deviceLabel = el("label", null, "Pantalla ");
    deviceLabel.appendChild(deviceSelect);
    toolbar.appendChild(deviceLabel);

    var inputSelect = el("select");
    Object.keys(INPUTS).forEach(function (key) {
      var option = el("option", null, INPUTS[key]);
      option.value = key;
      inputSelect.appendChild(option);
    });
    var inputLabel = el("label", null, "Entrada ");
    inputLabel.appendChild(inputSelect);
    toolbar.appendChild(inputLabel);

    var notesButton = el("button", null, "Notas");
    notesButton.title = "Mostrar u ocultar las anotaciones del mockup";
    toolbar.appendChild(notesButton);

    var statesBar = el("div", "mk-states");
    var status = el("div", "mk-status");
    var wrap = el("div", "mk-stagewrap");
    var viewport = el("div", "mk-viewport");
    var world = el("div", "mk-world");
    var room = el("div", "room");
    var chrome = el("div", "mk-chrome",
      '<span class="rbx-btn menu">≡</span><span class="rbx-btn chat">…</span><span class="thumbstick"></span><span class="jump">↑</span>');

    viewport.appendChild(world);
    viewport.appendChild(room);
    viewport.appendChild(chrome);
    wrap.appendChild(viewport);
    sections.forEach(function (section) { room.appendChild(section); });
    body.appendChild(toolbar);
    body.appendChild(statesBar);
    body.appendChild(wrap);
    body.appendChild(status);
    expandOrnaments(room);

    sections.forEach(function (section) {
      var button = el("button", null, section.dataset.label || section.dataset.state);
      button.dataset.state = section.dataset.state;
      button.addEventListener("click", function () { state.state = section.dataset.state; render(); });
      statesBar.appendChild(button);
    });

    function render() {
      var device = DEVICES[state.device];
      var input = state.input || device.input;
      var m = metrics(device.w, device.h);
      var touch = input === "touch";
      var inset = GUI_INSET_PX / m.scale;
      var jumpPx = Math.min(device.w, device.h) <= 500 ? JUMP_PX : JUMP_TABLET_PX;

      body.classList.toggle("mk-bare", state.bare);
      body.classList.toggle("is-compact", m.compact);
      body.classList.toggle("is-wide", !m.compact);
      body.classList.toggle("is-touch", touch);
      body.classList.toggle("is-portrait", m.compact && m.roomW < m.roomH);
      ["kbm", "gamepad", "touch"].forEach(function (mode) { body.classList.toggle("in-" + mode, input === mode); });
      chrome.classList.toggle("tablet", Math.min(device.w, device.h) > 500);

      viewport.style.width = device.w + "px";
      viewport.style.height = device.h + "px";
      room.style.setProperty("--room-w", m.roomW + "px");
      room.style.setProperty("--room-h", m.roomH + "px");
      room.style.setProperty("--scale", m.scale);
      room.style.setProperty("--inset", inset + "px");
      room.style.setProperty("--margin", (m.compact ? 12 : 20) + "px");
      room.style.setProperty("--band", (touch ? 2 * TOUCH_MARGIN + 2 * THUMBSTICK_RADIUS : 0) + "px");
      room.style.setProperty("--jump", Math.ceil(jumpPx / m.scale) + "px");
      room.style.transform = "scale(" + m.scale + ")";

      var active = null;
      sections.forEach(function (section) {
        var on = section.dataset.state === state.state;
        section.classList.toggle("is-active", on);
        if (on) active = section;
      });
      // data-touch-controls="off" on a section: what it shows is a sheet over Roblox's thumbstick and jump
      // button, and the game puts them away (ui/kit/TouchControls). A tablet's window leaves them; a modal
      // or a moment puts them away on any touch device, and says so by being there.
      var dialog = active && active.querySelector(".k-modal, .k-moment");
      var hidden = dialog || (m.compact && active && active.dataset.touchControls === "off");
      chrome.querySelector(".thumbstick").style.display = chrome.querySelector(".jump").style.display = hidden ? "none" : "";
      world.dataset.backdrop = (active && active.dataset.backdrop) || body.dataset.backdrop || "run";
      Array.prototype.forEach.call(statesBar.children, function (button) {
        button.setAttribute("aria-pressed", String(button.dataset.state === state.state));
      });

      deviceSelect.value = state.device;
      inputSelect.value = input;
      status.innerHTML =
        "viewport <b>" + device.w + "×" + device.h + "</b>" +
        " · UIScale <b>" + m.scale.toFixed(2) + "</b>" +
        " · room <b>" + Math.round(m.roomW) + "×" + Math.round(m.roomH) + "</b> u" +
        " · <b>" + (m.compact ? "compact" : "wide") + "</b>" +
        " · inset <b>" + Math.round(inset) + "</b> u" +
        (touch ? " · band <b>" + (2 * TOUCH_MARGIN + 2 * THUMBSTICK_RADIUS) + "</b> u" : "") +
        (active && active.dataset.note ? " · " + active.dataset.note : "");

      fit();
      var next = "device=" + state.device + "&input=" + input + "&state=" + state.state + (state.bare ? "&bare=1" : "");
      if (location.hash.replace(/^#/, "") !== next) history.replaceState(null, "", "#" + next);
      document.dispatchEvent(new CustomEvent("mk:render", { detail: { metrics: m, input: input, touch: touch, state: state.state } }));
      if (MEASURE) setTimeout(function () { writeMeasure(room, m.scale, ASKED_STATE && ASKED_STATE !== state.state ? "no state " + ASKED_STATE : null); }, 400);
    }

    function fit() {
      if (state.bare) { viewport.style.transform = "none"; return; }
      var device = DEVICES[state.device];
      var box = wrap.getBoundingClientRect();
      var zoom = Math.min((box.width - 24) / device.w, (box.height - 24) / device.h, 1.5);
      viewport.style.transform = "scale(" + Math.max(zoom, 0.1) + ")";
      // A transform does not change the layout box; negative margins keep the grid centring honest.
      viewport.style.margin = (device.h * (zoom - 1)) / 2 + "px " + (device.w * (zoom - 1)) / 2 + "px";
    }

    deviceSelect.addEventListener("change", function () { state.device = deviceSelect.value; state.input = null; render(); });
    inputSelect.addEventListener("change", function () { state.input = inputSelect.value; render(); });
    notesButton.addEventListener("click", function () { body.classList.toggle("mk-hide-notes"); });
    window.addEventListener("resize", fit);
    window.addEventListener("hashchange", function () {
      var next = readHash();
      if (DEVICES[next.device]) state.device = next.device;
      if (INPUTS[next.input]) state.input = next.input;
      if (next.state) state.state = next.state;
      state.bare = next.bare === "1";
      render();
    });
    document.addEventListener("keydown", function (event) {
      if (event.target.tagName === "SELECT" || event.target.tagName === "INPUT") return;
      var index = sections.findIndex(function (s) { return s.dataset.state === state.state; });
      if (event.key === "ArrowRight" && index < sections.length - 1) { state.state = sections[index + 1].dataset.state; render(); }
      if (event.key === "ArrowLeft" && index > 0) { state.state = sections[index - 1].dataset.state; render(); }
    });

    render();
  }

  window.Mockup = { metrics: metrics, DEVICES: DEVICES };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
