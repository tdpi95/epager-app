// Light is the default. The toggle flips to dark and remembers the choice in localStorage
// (this browser only; nothing is sent anywhere).
(function () {
  var root = document.documentElement;
  var KEY = "epager-theme";
  function get() { try { return localStorage.getItem(KEY); } catch (e) { return null; } }
  function set(v) { try { localStorage.setItem(KEY, v); } catch (e) {} }
  function apply(t) {
    if (t === "dark") root.setAttribute("data-theme", "dark");
    else root.removeAttribute("data-theme");
  }
  apply(get());

  document.addEventListener("DOMContentLoaded", function () {
    var nav = document.querySelector(".nav");
    if (!nav) return;
    var vi = (root.lang || "").indexOf("vi") === 0;
    var toDark = vi ? "Chuyển sang giao diện tối" : "Switch to dark mode";
    var toLight = vi ? "Chuyển sang giao diện sáng" : "Switch to light mode";
    var b = document.createElement("button");
    b.type = "button";
    b.className = "theme-toggle";
    b.innerHTML =
      '<svg class="sun" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4"/>' +
      '<path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>' +
      '<svg class="moon" viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/></svg>';
    function label() {
      var l = root.getAttribute("data-theme") === "dark" ? toLight : toDark;
      b.setAttribute("aria-label", l);
      b.title = l;
    }
    b.addEventListener("click", function () {
      var next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      apply(next);
      set(next);
      label();
    });
    label();
    nav.appendChild(b);
  });
})();
