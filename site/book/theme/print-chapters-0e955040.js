// Give each print chapter a named page so Chromium can repeat its heading.
// Named pages avoid relying on unsupported CSS running-string features.
(() => {
  if (!/\/print\.html$/.test(location.pathname)) return;
  const main = document.querySelector("main");
  if (!main) return;
  // mdBook inserts empty page-break divs between chapters. The named-page
  // sections replace them; retaining both would create blank trailing pages.
  for (const node of Array.from(main.children)) {
    if (node.matches("div[style]") && !node.textContent.trim() &&
        node.style.breakBefore === "page") node.remove();
  }
  const rules = [];
  let section;
  let index = 0;
  for (const node of Array.from(main.childNodes)) {
    if (node.nodeType === Node.ELEMENT_NODE && node.matches("h1")) {
      section = document.createElement("section");
      section.className = "print-chapter";
      const page = node.id === "cover" ? "book-cover" : `book-section-${index++}`;
      section.style.page = page;
      main.insertBefore(section, node);
      const heading = node.cloneNode(true);
      heading.querySelectorAll(".chapter-number").forEach(n => n.remove());
      const title = heading.textContent.replace(/\s+/g, " ").trim();
      const front = ["cover", "title-page", "copyright"].includes(node.id);
      const label = front ? "none" : JSON.stringify(`Learning OCaml: ${title}`);
      rules.push(`@page ${page}:left {
        @top-left { content: ${label}; }
        @top-right { content: none; }
      }
      @page ${page}:right {
        @top-left { content: none; }
        @top-right { content: ${label}; }
      }`);
    }
    if (section) section.appendChild(node);
  }
  const style = document.createElement("style");
  style.textContent = rules.join("\n");
  document.head.appendChild(style);
})();
