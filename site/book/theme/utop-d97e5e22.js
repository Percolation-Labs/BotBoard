// Mark utop transcripts after highlighting. A "# " line starts input, which
// continues until a line ends with ";;". Everything else is OCaml's answer.
(function () {
  function mark(code) {
    if (!/^# /m.test(code.textContent)) return;
    var html = code.innerHTML.split("\n");
    var text = code.textContent.split("\n");
    var typing = false;
    code.innerHTML = html.map(function (h, i) {
      var t = text[i] || "";
      var out;
      if (/^# /.test(t)) {
        typing = true;
        out = h.replace(/^#(\s)/, '<span class="utop-prompt">#</span>$1');
      } else if (typing) {
        out = h;
      } else if (t.trim() === "") {
        out = h;
      } else if (/^(Error|Exception|Fatal error|Warning)/.test(t)) {
        out = '<span class="utop-err">' + h + "</span>";
      } else {
        out = '<span class="utop-out">' + h + "</span>";
      }
      if (typing && /;;\s*$/.test(t)) typing = false;
      return out;
    }).join("\n");
  }
  document.querySelectorAll("pre code.language-ocaml").forEach(mark);
})();
