// Standalone syntax needs no inline-code pill. Keep highlighting when the cell
// contains explanatory prose, including prose alongside a single code span.
(function () {
  document.querySelectorAll("main th, main td").forEach(function (cell) {
    if (!cell.querySelector("code") || cell.querySelector("pre")) return;
    var prose = cell.cloneNode(true);
    prose.querySelectorAll("code").forEach(function (code) { code.remove(); });
    if (/^[\s/,;|()[\]–—-]*$/.test(prose.textContent)) {
      cell.classList.add("syntax-only");
    }
  });
})();
