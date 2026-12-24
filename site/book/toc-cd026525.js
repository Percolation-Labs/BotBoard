// Populate the sidebar
//
// This is a script, and not included directly in the page, to control the total size of the book.
// The TOC contains an entry for each page, so if each page includes a copy of the TOC,
// the total size of the page becomes O(n**2).
class MDBookSidebarScrollbox extends HTMLElement {
    constructor() {
        super();
    }
    connectedCallback() {
        this.innerHTML = '<ol class="chapter"><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="cover.html">Cover</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="title.html">Title page</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="copyright.html">Copyright</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="contents.html">Contents</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="introduction.html">About this book</a></span></li><li class="chapter-item expanded "><li class="part-title">Part I: Values and functions</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch01-functions-and-types.html"><strong aria-hidden="true">1.</strong> Functions and the types that describe them</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch02-higher-order-functions.html"><strong aria-hidden="true">2.</strong> Higher-order functions and partial application</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch03-recursion-and-lists.html"><strong aria-hidden="true">3.</strong> Recursion and lists</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch04-records-and-tuples.html"><strong aria-hidden="true">4.</strong> Records and tuples</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch05-building-with-dune.html"><strong aria-hidden="true">5.</strong> Building and running a program with dune</a></span></li><li class="chapter-item expanded "><li class="part-title">Part II: Types that model the domain</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch06-variants.html"><strong aria-hidden="true">6.</strong> Using variants to name each state</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch07-option-and-result.html"><strong aria-hidden="true">7.</strong> Option and result</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch08-polymorphism.html"><strong aria-hidden="true">8.</strong> Polymorphism and type parameters</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch09-polymorphic-variants.html"><strong aria-hidden="true">9.</strong> Polymorphic variants and extensible errors</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch10-pure-state-changes.html"><strong aria-hidden="true">10.</strong> Writing state changes as pure functions</a></span></li><li class="chapter-item expanded "><li class="part-title">Part III: Modules and interfaces</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch11-files-as-modules.html"><strong aria-hidden="true">11.</strong> How files become modules</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch12-signatures.html"><strong aria-hidden="true">12.</strong> Writing signatures for modules</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch13-functors.html"><strong aria-hidden="true">13.</strong> Functors</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch14-first-class-modules.html"><strong aria-hidden="true">14.</strong> First-class modules and plugins</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch15-module-dependencies.html"><strong aria-hidden="true">15.</strong> Deciding which modules depend on which</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch16-interface-owners.html"><strong aria-hidden="true">16.</strong> Giving each interface an owner</a></span></li><li class="chapter-item expanded "><li class="part-title">Part IV: Effects, errors and the outside world</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch17-mutable-state.html"><strong aria-hidden="true">17.</strong> Using mutable state carefully</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch18-exceptions.html"><strong aria-hidden="true">18.</strong> Exceptions and where to catch them</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch19-files-processes-git.html"><strong aria-hidden="true">19.</strong> Working with files, processes and Git</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch20-checking-outside-data.html"><strong aria-hidden="true">20.</strong> Checking data that comes from outside the program</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch21-postgres.html"><strong aria-hidden="true">21.</strong> Reading and writing Postgres from OCaml</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch22-time-and-randomness.html"><strong aria-hidden="true">22.</strong> Passing in time and randomness as arguments</a></span></li><li class="chapter-item expanded "><li class="part-title">Part V: Concurrency and time</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch23-lwt.html"><strong aria-hidden="true">23.</strong> Asynchronous code with Lwt</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch24-effect-handlers.html"><strong aria-hidden="true">24.</strong> Effect handlers</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch25-eio.html"><strong aria-hidden="true">25.</strong> Eio and structured concurrency</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch26-domains.html"><strong aria-hidden="true">26.</strong> Parallelism with domains</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch27-streams-backpressure.html"><strong aria-hidden="true">27.</strong> Streams and backpressure</a></span></li><li class="chapter-item expanded "><li class="part-title">Part VI: From functions to infrastructure</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch28-ppx.html"><strong aria-hidden="true">28.</strong> Generating code with PPX</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch29-auth.html"><strong aria-hidden="true">29.</strong> Checking who is calling and what they may do</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch30-rate-limits.html"><strong aria-hidden="true">30.</strong> Rate limits and fair sharing between callers</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch31-durable-state.html"><strong aria-hidden="true">31.</strong> Keeping durable state in Postgres</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch32-idempotency-retries.html"><strong aria-hidden="true">32.</strong> Idempotency and retries</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch33-durable-workflows.html"><strong aria-hidden="true">33.</strong> Jobs and durable workflows</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch34-git-ref-coordination.html"><strong aria-hidden="true">34.</strong> Coordinating agents through a Git ref</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch35-logs-traces-metrics.html"><strong aria-hidden="true">35.</strong> Logs, traces and metrics</a></span></li><li class="chapter-item expanded "><li class="part-title">Part VII: Deployment concerns</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch36-building-and-packaging.html"><strong aria-hidden="true">36.</strong> Building and packaging</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch37-typed-configuration.html"><strong aria-hidden="true">37.</strong> Typed configuration</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch38-interface-evolution.html"><strong aria-hidden="true">38.</strong> Changing an interface without breaking its callers</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch39-running-services.html"><strong aria-hidden="true">39.</strong> Running services in processes, containers and clusters</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch40-releasing-and-rolling-back.html"><strong aria-hidden="true">40.</strong> Releasing, rolling out and rolling back</a></span></li><li class="chapter-item expanded "><li class="part-title">Part VIII: Parallel agentic development and CI</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch41-sharing-a-codebase.html"><strong aria-hidden="true">41.</strong> Sharing one codebase between many agents</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch42-agreeing-interfaces.html"><strong aria-hidden="true">42.</strong> Agreeing interfaces before splitting the work</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch43-session-handoff.html"><strong aria-hidden="true">43.</strong> Handing work from one agent session to the next</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch44-reliable-tests.html"><strong aria-hidden="true">44.</strong> Writing tests that agents can rely on</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch45-ci.html"><strong aria-hidden="true">45.</strong> Running checks in CI at the right moments</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch46-merging-safely.html"><strong aria-hidden="true">46.</strong> Merging to the main branch often and safely</a></span></li><li class="chapter-item expanded "><li class="part-title">Part IX: Building Universal Functions</li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch47-one-function-many-callers.html"><strong aria-hidden="true">47.</strong> Serving one function to several kinds of caller</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch48-http-openapi.html"><strong aria-hidden="true">48.</strong> Serving functions over HTTP with OpenAPI</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch49-offering-functions-mcp.html"><strong aria-hidden="true">49.</strong> Offering functions to agents through MCP</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch50-postgrest.html"><strong aria-hidden="true">50.</strong> Calling Postgres functions through PostgREST</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch51-remote-calls.html"><strong aria-hidden="true">51.</strong> Other ways to call a function remotely</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch52-durable-workflow.html"><strong aria-hidden="true">52.</strong> A durable workflow from start to finish</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="ch53-tracing-execution.html"><strong aria-hidden="true">53.</strong> Following requests with OpenTelemetry</a></span></li><li class="chapter-item expanded "><li class="spacer"></li></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-a-objects.html">A. Objects and classes</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-b-advanced-types.html">B. The advanced type system</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-c-data-formats.html">C. Strings, numbers and formats</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-d-runtime.html">D. The runtime</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-e-elsewhere.html">E. OCaml elsewhere</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-f-tooling.html">F. Tooling reference</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-g-kind-kubernetes.html">G. Deploying to Kind and Kubernetes</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-h-theory.html">H. Programs, effects and workflows: the theory underneath</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-i-syntax-reference.html">I. Syntax at a glance</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="appendix-j-native-libraries.html">J. Calling Rust libraries and sharing Arrow memory</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="glossary.html">Glossary</a></span></li><li class="chapter-item expanded "><span class="chapter-link-wrapper"><a href="notes-on-scale.html">Notes on scale</a></span></li></ol>';
        // Set the current, active page, and reveal it if it's hidden
        let current_page = document.location.href.toString().split('#')[0].split('?')[0];
        if (current_page.endsWith('/')) {
            current_page += 'index.html';
        }
        const links = Array.prototype.slice.call(this.querySelectorAll('a'));
        const l = links.length;
        for (let i = 0; i < l; ++i) {
            const link = links[i];
            const href = link.getAttribute('href');
            if (href && !href.startsWith('#') && !/^(?:[a-z+]+:)?\/\//.test(href)) {
                link.href = path_to_root + href;
            }
            // The 'index' page is supposed to alias the first chapter in the book.
            // Check both with and without the '.html' suffix to be robust against pretty URLs
            if (link.href.replace(/\.html$/, '') === current_page.replace(/\.html$/, '')
                || i === 0
                && path_to_root === ''
                && current_page.endsWith('/index.html')) {
                link.classList.add('active');
                let parent = link.parentElement;
                while (parent) {
                    if (parent.tagName === 'LI' && parent.classList.contains('chapter-item')) {
                        parent.classList.add('expanded');
                    }
                    parent = parent.parentElement;
                }
            }
        }
        // Track and set sidebar scroll position
        this.addEventListener('click', e => {
            if (e.target.tagName === 'A') {
                const clientRect = e.target.getBoundingClientRect();
                const sidebarRect = this.getBoundingClientRect();
                sessionStorage.setItem('sidebar-scroll-offset', clientRect.top - sidebarRect.top);
            }
        }, { passive: true });
        const sidebarScrollOffset = sessionStorage.getItem('sidebar-scroll-offset');
        sessionStorage.removeItem('sidebar-scroll-offset');
        if (sidebarScrollOffset !== null) {
            // preserve sidebar scroll position when navigating via links within sidebar
            const activeSection = this.querySelector('.active');
            if (activeSection) {
                const clientRect = activeSection.getBoundingClientRect();
                const sidebarRect = this.getBoundingClientRect();
                const currentOffset = clientRect.top - sidebarRect.top;
                this.scrollTop += currentOffset - parseFloat(sidebarScrollOffset);
            }
        } else {
            // scroll sidebar to current active section when navigating via
            // 'next/previous chapter' buttons
            const activeSection = document.querySelector('#mdbook-sidebar .active');
            if (activeSection) {
                activeSection.scrollIntoView({ block: 'center' });
            }
        }
        // Toggle buttons
        const sidebarAnchorToggles = document.querySelectorAll('.chapter-fold-toggle');
        function toggleSection(ev) {
            ev.currentTarget.parentElement.parentElement.classList.toggle('expanded');
        }
        Array.from(sidebarAnchorToggles).forEach(el => {
            el.addEventListener('click', toggleSection);
        });
    }
}
window.customElements.define('mdbook-sidebar-scrollbox', MDBookSidebarScrollbox);


// ---------------------------------------------------------------------------
// Support for dynamically adding headers to the sidebar.

(function() {
    // This is used to detect which direction the page has scrolled since the
    // last scroll event.
    let lastKnownScrollPosition = 0;
    // This is the threshold in px from the top of the screen where it will
    // consider a header the "current" header when scrolling down.
    const defaultDownThreshold = 150;
    // Same as defaultDownThreshold, except when scrolling up.
    const defaultUpThreshold = 300;
    // The threshold is a virtual horizontal line on the screen where it
    // considers the "current" header to be above the line. The threshold is
    // modified dynamically to handle headers that are near the bottom of the
    // screen, and to slightly offset the behavior when scrolling up vs down.
    let threshold = defaultDownThreshold;
    // This is used to disable updates while scrolling. This is needed when
    // clicking the header in the sidebar, which triggers a scroll event. It
    // is somewhat finicky to detect when the scroll has finished, so this
    // uses a relatively dumb system of disabling scroll updates for a short
    // time after the click.
    let disableScroll = false;
    // Array of header elements on the page.
    let headers;
    // Array of li elements that are initially collapsed headers in the sidebar.
    // I'm not sure why eslint seems to have a false positive here.
    // eslint-disable-next-line prefer-const
    let headerToggles = [];
    // This is a debugging tool for the threshold which you can enable in the console.
    let thresholdDebug = false;

    // Updates the threshold based on the scroll position.
    function updateThreshold() {
        const scrollTop = window.pageYOffset || document.documentElement.scrollTop;
        const windowHeight = window.innerHeight;
        const documentHeight = document.documentElement.scrollHeight;

        // The number of pixels below the viewport, at most documentHeight.
        // This is used to push the threshold down to the bottom of the page
        // as the user scrolls towards the bottom.
        const pixelsBelow = Math.max(0, documentHeight - (scrollTop + windowHeight));
        // The number of pixels above the viewport, at least defaultDownThreshold.
        // Similar to pixelsBelow, this is used to push the threshold back towards
        // the top when reaching the top of the page.
        const pixelsAbove = Math.max(0, defaultDownThreshold - scrollTop);
        // How much the threshold should be offset once it gets close to the
        // bottom of the page.
        const bottomAdd = Math.max(0, windowHeight - pixelsBelow - defaultDownThreshold);
        let adjustedBottomAdd = bottomAdd;

        // Adjusts bottomAdd for a small document. The calculation above
        // assumes the document is at least twice the windowheight in size. If
        // it is less than that, then bottomAdd needs to be shrunk
        // proportional to the difference in size.
        if (documentHeight < windowHeight * 2) {
            const maxPixelsBelow = documentHeight - windowHeight;
            const t = 1 - pixelsBelow / Math.max(1, maxPixelsBelow);
            const clamp = Math.max(0, Math.min(1, t));
            adjustedBottomAdd *= clamp;
        }

        let scrollingDown = true;
        if (scrollTop < lastKnownScrollPosition) {
            scrollingDown = false;
        }

        if (scrollingDown) {
            // When scrolling down, move the threshold up towards the default
            // downwards threshold position. If near the bottom of the page,
            // adjustedBottomAdd will offset the threshold towards the bottom
            // of the page.
            const amountScrolledDown = scrollTop - lastKnownScrollPosition;
            const adjustedDefault = defaultDownThreshold + adjustedBottomAdd;
            threshold = Math.max(adjustedDefault, threshold - amountScrolledDown);
        } else {
            // When scrolling up, move the threshold down towards the default
            // upwards threshold position. If near the bottom of the page,
            // quickly transition the threshold back up where it normally
            // belongs.
            const amountScrolledUp = lastKnownScrollPosition - scrollTop;
            const adjustedDefault = defaultUpThreshold - pixelsAbove
                + Math.max(0, adjustedBottomAdd - defaultDownThreshold);
            threshold = Math.min(adjustedDefault, threshold + amountScrolledUp);
        }

        if (documentHeight <= windowHeight) {
            threshold = 0;
        }

        if (thresholdDebug) {
            const id = 'mdbook-threshold-debug-data';
            let data = document.getElementById(id);
            if (data === null) {
                data = document.createElement('div');
                data.id = id;
                data.style.cssText = `
                    position: fixed;
                    top: 50px;
                    right: 10px;
                    background-color: 0xeeeeee;
                    z-index: 9999;
                    pointer-events: none;
                `;
                document.body.appendChild(data);
            }
            data.innerHTML = `
                <table>
                  <tr><td>documentHeight</td><td>${documentHeight.toFixed(1)}</td></tr>
                  <tr><td>windowHeight</td><td>${windowHeight.toFixed(1)}</td></tr>
                  <tr><td>scrollTop</td><td>${scrollTop.toFixed(1)}</td></tr>
                  <tr><td>pixelsAbove</td><td>${pixelsAbove.toFixed(1)}</td></tr>
                  <tr><td>pixelsBelow</td><td>${pixelsBelow.toFixed(1)}</td></tr>
                  <tr><td>bottomAdd</td><td>${bottomAdd.toFixed(1)}</td></tr>
                  <tr><td>adjustedBottomAdd</td><td>${adjustedBottomAdd.toFixed(1)}</td></tr>
                  <tr><td>scrollingDown</td><td>${scrollingDown}</td></tr>
                  <tr><td>threshold</td><td>${threshold.toFixed(1)}</td></tr>
                </table>
            `;
            drawDebugLine();
        }

        lastKnownScrollPosition = scrollTop;
    }

    function drawDebugLine() {
        if (!document.body) {
            return;
        }
        const id = 'mdbook-threshold-debug-line';
        const existingLine = document.getElementById(id);
        if (existingLine) {
            existingLine.remove();
        }
        const line = document.createElement('div');
        line.id = id;
        line.style.cssText = `
            position: fixed;
            top: ${threshold}px;
            left: 0;
            width: 100vw;
            height: 2px;
            background-color: red;
            z-index: 9999;
            pointer-events: none;
        `;
        document.body.appendChild(line);
    }

    function mdbookEnableThresholdDebug() {
        thresholdDebug = true;
        updateThreshold();
        drawDebugLine();
    }

    window.mdbookEnableThresholdDebug = mdbookEnableThresholdDebug;

    // Updates which headers in the sidebar should be expanded. If the current
    // header is inside a collapsed group, then it, and all its parents should
    // be expanded.
    function updateHeaderExpanded(currentA) {
        // Add expanded to all header-item li ancestors.
        let current = currentA.parentElement;
        while (current) {
            if (current.tagName === 'LI' && current.classList.contains('header-item')) {
                current.classList.add('expanded');
            }
            current = current.parentElement;
        }
    }

    // Updates which header is marked as the "current" header in the sidebar.
    // This is done with a virtual Y threshold, where headers at or below
    // that line will be considered the current one.
    function updateCurrentHeader() {
        if (!headers || !headers.length) {
            return;
        }

        // Reset the classes, which will be rebuilt below.
        const els = document.getElementsByClassName('current-header');
        for (const el of els) {
            el.classList.remove('current-header');
        }
        for (const toggle of headerToggles) {
            toggle.classList.remove('expanded');
        }

        // Find the last header that is above the threshold.
        let lastHeader = null;
        for (const header of headers) {
            const rect = header.getBoundingClientRect();
            if (rect.top <= threshold) {
                lastHeader = header;
            } else {
                break;
            }
        }
        if (lastHeader === null) {
            lastHeader = headers[0];
            const rect = lastHeader.getBoundingClientRect();
            const windowHeight = window.innerHeight;
            if (rect.top >= windowHeight) {
                return;
            }
        }

        // Get the anchor in the summary.
        const href = '#' + lastHeader.id;
        const a = [...document.querySelectorAll('.header-in-summary')]
            .find(element => element.getAttribute('href') === href);
        if (!a) {
            return;
        }

        a.classList.add('current-header');

        updateHeaderExpanded(a);
    }

    // Updates which header is "current" based on the threshold line.
    function reloadCurrentHeader() {
        if (disableScroll) {
            return;
        }
        updateThreshold();
        updateCurrentHeader();
    }


    // When clicking on a header in the sidebar, this adjusts the threshold so
    // that it is located next to the header. This is so that header becomes
    // "current".
    function headerThresholdClick(event) {
        // See disableScroll description why this is done.
        disableScroll = true;
        setTimeout(() => {
            disableScroll = false;
        }, 100);
        // requestAnimationFrame is used to delay the update of the "current"
        // header until after the scroll is done, and the header is in the new
        // position.
        requestAnimationFrame(() => {
            requestAnimationFrame(() => {
                // Closest is needed because if it has child elements like <code>.
                const a = event.target.closest('a');
                const href = a.getAttribute('href');
                const targetId = href.substring(1);
                const targetElement = document.getElementById(targetId);
                if (targetElement) {
                    threshold = targetElement.getBoundingClientRect().bottom;
                    updateCurrentHeader();
                }
            });
        });
    }

    // Takes the nodes from the given head and copies them over to the
    // destination, along with some filtering.
    function filterHeader(source, dest) {
        const clone = source.cloneNode(true);
        clone.querySelectorAll('mark').forEach(mark => {
            mark.replaceWith(...mark.childNodes);
        });
        dest.append(...clone.childNodes);
    }

    // Scans page for headers and adds them to the sidebar.
    document.addEventListener('DOMContentLoaded', function() {
        const activeSection = document.querySelector('#mdbook-sidebar .active');
        if (activeSection === null) {
            return;
        }

        const main = document.getElementsByTagName('main')[0];
        headers = Array.from(main.querySelectorAll('h2, h3, h4, h5, h6'))
            .filter(h => h.id !== '' && h.children.length && h.children[0].tagName === 'A');

        if (headers.length === 0) {
            return;
        }

        // Build a tree of headers in the sidebar.

        const stack = [];

        const firstLevel = parseInt(headers[0].tagName.charAt(1));
        for (let i = 1; i < firstLevel; i++) {
            const ol = document.createElement('ol');
            ol.classList.add('section');
            if (stack.length > 0) {
                stack[stack.length - 1].ol.appendChild(ol);
            }
            stack.push({level: i + 1, ol: ol});
        }

        // The level where it will start folding deeply nested headers.
        const foldLevel = 3;

        for (let i = 0; i < headers.length; i++) {
            const header = headers[i];
            const level = parseInt(header.tagName.charAt(1));

            const currentLevel = stack[stack.length - 1].level;
            if (level > currentLevel) {
                // Begin nesting to this level.
                for (let nextLevel = currentLevel + 1; nextLevel <= level; nextLevel++) {
                    const ol = document.createElement('ol');
                    ol.classList.add('section');
                    const last = stack[stack.length - 1];
                    const lastChild = last.ol.lastChild;
                    // Handle the case where jumping more than one nesting
                    // level, which doesn't have a list item to place this new
                    // list inside of.
                    if (lastChild) {
                        lastChild.appendChild(ol);
                    } else {
                        last.ol.appendChild(ol);
                    }
                    stack.push({level: nextLevel, ol: ol});
                }
            } else if (level < currentLevel) {
                while (stack.length > 1 && stack[stack.length - 1].level > level) {
                    stack.pop();
                }
            }

            const li = document.createElement('li');
            li.classList.add('header-item');
            li.classList.add('expanded');
            if (level < foldLevel) {
                li.classList.add('expanded');
            }
            const span = document.createElement('span');
            span.classList.add('chapter-link-wrapper');
            const a = document.createElement('a');
            span.appendChild(a);
            a.href = '#' + header.id;
            a.classList.add('header-in-summary');
            filterHeader(header.children[0], a);
            a.addEventListener('click', headerThresholdClick);
            const nextHeader = headers[i + 1];
            if (nextHeader !== undefined) {
                const nextLevel = parseInt(nextHeader.tagName.charAt(1));
                if (nextLevel > level && level >= foldLevel) {
                    const toggle = document.createElement('a');
                    toggle.classList.add('chapter-fold-toggle');
                    toggle.classList.add('header-toggle');
                    toggle.addEventListener('click', () => {
                        li.classList.toggle('expanded');
                    });
                    const toggleDiv = document.createElement('div');
                    toggleDiv.textContent = '❱';
                    toggle.appendChild(toggleDiv);
                    span.appendChild(toggle);
                    headerToggles.push(li);
                }
            }
            li.appendChild(span);

            const currentParent = stack[stack.length - 1];
            currentParent.ol.appendChild(li);
        }

        const onThisPage = document.createElement('div');
        onThisPage.classList.add('on-this-page');
        onThisPage.append(stack[0].ol);
        const activeItemSpan = activeSection.parentElement;
        activeItemSpan.after(onThisPage);
    });

    document.addEventListener('DOMContentLoaded', reloadCurrentHeader);
    document.addEventListener('scroll', reloadCurrentHeader, { passive: true });
})();

