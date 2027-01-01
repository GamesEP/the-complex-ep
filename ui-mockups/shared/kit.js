/*
  Draws the two things of kit.css that are data and not markup: emblems and input glyphs. Their
  shapes and their keys come from kit-data.js, which `make ui-tokens` writes from the game's modules.

    <span class="k-emblem" data-emblem="spin" data-size="card" style="--tone: var(--ember)"></span>
    <span class="k-glyph" data-action="reroll"></span>

  `data-emblem` is an ability or card id, a sculpted kind, or an id of EmblemParts.luau or of a
  feature's *Emblems.luau. `data-size` is an icon token (glyph-s, glyph, chip, button, actuator, card).
  A page that assembles its sections in a script does it before this file runs (it is deferred); one
  that adds markup later calls `Kit.expand(node)`.
*/
(function () {
  "use strict";

  function pct(n) { return Math.round(n * 1e4) / 100 + "%"; }

  function flat(parts) {
    return parts.map(function (p) {
      var turn = p[5] != null && p[5] !== 0 ? p[5] : p[0] === "diamond" ? 45 : 0;
      return '<i class="' + p[0] + (p[6] ? " ink" : "") + '" style="left:' + pct(p[1] - p[3] / 2) + ";top:" + pct(p[2] - p[4] / 2) +
        ";width:" + pct(p[3]) + ";height:" + pct(p[4]) + (turn ? ";transform:rotate(" + turn + "deg)" : "") + '"></i>';
    }).join("");
  }

  function sculpted(parts) {
    return parts.map(function (p) {
      return '<b style="left:' + pct(p[0] - p[2] / 2) + ";top:" + pct(p[1] - p[3] / 2) + ";width:" + pct(p[2]) + ";height:" + pct(p[3]) +
        (p[4] ? ";transform:rotate(" + p[4] + "deg)" : "") + ";border-radius:calc(var(--e) * " + p[5] + ");background:" + (p[6] || "none") +
        (p[7] ? ";box-shadow:0 0 0 calc(var(--e) * " + p[7] + ") " + p[8] : "") + '"></b>';
    }).join("");
  }

  function key(text) {
    if (/^MouseButton/.test(text)) return '<i class="mouse' + (text === "MouseButton2" ? " right" : "") + '"></i>';
    return '<kbd class="key' + (text.length > 1 ? " long" : "") + '">' + text + "</kbd>";
  }

  function pad(label) {
    var cls = /^[ABXY]$/.test(label) ? label.toLowerCase() : label.length > 1 ? "wide" : "";
    return '<i class="pad ' + cls + '">' + label + "</i>";
  }

  function expand(root) {
    var data = window.KitData;
    // Kit.Window: an enabled primary shows the Enter that presses it. data-enter="off" is isEnterBound = false.
    root.querySelectorAll(".k-window-footer > .k-btn.primary:not(.is-disabled, .is-busy, [data-enter=off])").forEach(function (node) {
      if (!node.querySelector(".k-glyph")) node.insertAdjacentHTML("beforeend", '<span class="k-glyph" data-action="confirm" data-keyboard-only></span>');
    });
    root.querySelectorAll(".k-emblem[data-emblem]:empty").forEach(function (node) {
      var id = node.dataset.emblem;
      if (node.dataset.size) node.style.setProperty("--e", "var(--icon-" + node.dataset.size + ")");
      var parts = data.flat[id];
      var kind = data.ids[id] || id;
      if (!parts && !data.sculpted[kind]) { console.error("no emblem " + id); node.textContent = "?"; node.classList.add("is-unknown"); return; }
      node.innerHTML = parts ? flat(parts) : sculpted(data.sculpted[kind]);
    });
    root.querySelectorAll(".k-glyph[data-action]:empty").forEach(function (node) {
      var prompt = data.prompts[node.dataset.action];
      if (!prompt) { console.error("no action " + node.dataset.action); return; }
      node.innerHTML = (prompt[0] && !node.hasAttribute("data-gamepad-only") ? '<span class="only-kbm">' + key(prompt[0]) + "</span>" : "") +
        (prompt[1] && !node.hasAttribute("data-keyboard-only") ? '<span class="only-gamepad">' + pad(prompt[1]) + "</span>" : "");
    });
  }

  window.Kit = { expand: expand };
  expand(document);
})();
