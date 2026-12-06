/* ==========================================================================
 * xfrost showcase site — vanilla JavaScript
 * - live theme preview (CSS variables via body[data-theme])
 * - copy-to-clipboard with a file:// friendly fallback
 * - mobile navigation
 * No dependencies, no network requests.
 * ========================================================================== */
(function () {
    "use strict";

    var THEME_NAMES = {
        "nord-frost": "Nord Frost",
        "catppuccin-mocha": "Catppuccin Mocha",
        "tokyo-night": "Tokyo Night"
    };

    var body = document.body;
    var themeButtons = Array.prototype.slice.call(
        document.querySelectorAll("[data-theme-set]")
    );
    var themeLabels = Array.prototype.slice.call(
        document.querySelectorAll("[data-theme-label]")
    );

    function applyTheme(name, persist) {
        if (!name || (name !== "nord-frost" && name !== "catppuccin-mocha" && name !== "tokyo-night")) {
            return;
        }

        body.setAttribute("data-theme", name);

        themeButtons.forEach(function (button) {
            button.setAttribute(
                "aria-pressed",
                String(button.getAttribute("data-theme-set") === name)
            );
        });

        themeLabels.forEach(function (label) {
            label.textContent = THEME_NAMES[name] || name;
        });

        if (persist) {
            try {
                window.localStorage.setItem("xfrost-site-theme", name);
            } catch (error) {
                /* file:// or privacy mode: preview still works for this page. */
            }
        }
    }

    themeButtons.forEach(function (button) {
        button.addEventListener("click", function () {
            applyTheme(button.getAttribute("data-theme-set"), true);
        });
    });

    try {
        var savedTheme = window.localStorage.getItem("xfrost-site-theme");
        if (savedTheme) {
            applyTheme(savedTheme, false);
        }
    } catch (error) {
        /* ignore unavailable storage */
    }

    /* --- Clipboard ------------------------------------------------------- */
    function fallbackCopy(text) {
        var textarea = document.createElement("textarea");
        textarea.value = text;
        textarea.setAttribute("readonly", "");
        textarea.style.position = "fixed";
        textarea.style.top = "-1000px";
        textarea.style.opacity = "0";
        document.body.appendChild(textarea);
        textarea.select();

        var ok = false;
        try {
            ok = document.execCommand("copy");
        } catch (error) {
            ok = false;
        }

        document.body.removeChild(textarea);
        return ok;
    }

    function copyText(text) {
        if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
            return navigator.clipboard.writeText(text).then(
                function () {
                    return true;
                },
                function () {
                    return fallbackCopy(text);
                }
            );
        }
        return Promise.resolve(fallbackCopy(text));
    }

    Array.prototype.slice
        .call(document.querySelectorAll("[data-copy]"))
        .forEach(function (button) {
            button.addEventListener("click", function () {
                var selector = button.getAttribute("data-copy");
                var target = selector ? document.querySelector(selector) : null;
                if (!target) {
                    return;
                }

                var text = target.textContent.replace(/\u00a0/g, " ").trim();
                var original = button.textContent;

                copyText(text).then(function (ok) {
                    button.textContent = ok ? "Copied" : "Copy failed";
                    button.classList.toggle("copied", ok);
                    window.setTimeout(function () {
                        button.textContent = original;
                        button.classList.remove("copied");
                    }, 1600);
                });
            });
        });

    /* --- Mobile navigation ----------------------------------------------- */
    var toggle = document.querySelector(".nav-toggle");
    var links = document.getElementById("nav-links");

    if (toggle && links) {
        function setNavOpen(open) {
            toggle.setAttribute("aria-expanded", String(open));
            links.classList.toggle("open", open);
        }

        toggle.addEventListener("click", function () {
            setNavOpen(toggle.getAttribute("aria-expanded") !== "true");
        });

        links.addEventListener("click", function (event) {
            if (event.target && event.target.closest("a")) {
                setNavOpen(false);
            }
        });

        document.addEventListener("keydown", function (event) {
            if (event.key === "Escape") {
                setNavOpen(false);
            }
        });

        document.addEventListener("click", function (event) {
            if (!links.classList.contains("open")) {
                return;
            }
            if (links.contains(event.target) || toggle.contains(event.target)) {
                return;
            }
            setNavOpen(false);
        });
    }
})();
