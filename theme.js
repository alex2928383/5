/* Fewer Lines: the Aa (larger text) and moon/sun (dark mode) buttons. */
(function () {
  var root = document.documentElement;
  function get(k) { try { return localStorage.getItem(k); } catch (_) { return null; } }
  function put(k, v) { try { if (v) localStorage.setItem(k, v); else localStorage.removeItem(k); } catch (_) {} }
  function isDark() { return root.getAttribute('data-theme') === 'dark'; }
  var SUN = '<svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><circle cx="12" cy="12" r="4.5"/><path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M4.9 4.9l1.8 1.8M17.3 17.3l1.8 1.8M4.9 19.1l1.8-1.8M17.3 6.7l1.8-1.8"/></svg>';
  var MOON = '<svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/></svg>';
  function build() {
    if (document.querySelector('.displaybar')) return;
    var bar = document.createElement('div'); bar.className = 'displaybar';
    var aa = document.createElement('button'); aa.type = 'button'; aa.textContent = 'Aa';
    var th = document.createElement('button'); th.type = 'button';
    function paint() {
      var big = root.getAttribute('data-text') === 'large', dark = isDark();
      aa.setAttribute('aria-pressed', big ? 'true' : 'false');
      aa.setAttribute('aria-label', big ? 'Use regular text size' : 'Use larger text');
      th.innerHTML = dark ? SUN : MOON;
      th.setAttribute('aria-label', dark ? 'Switch to light mode' : 'Switch to dark mode');
      var m = document.querySelector('meta[name=theme-color]:not([media])'); if (m) m.setAttribute('content', dark ? '#0e0e0f' : '#ffffff');
    }
    aa.addEventListener('click', function () {
      var big = root.getAttribute('data-text') !== 'large';
      if (big) root.setAttribute('data-text', 'large'); else root.removeAttribute('data-text');
      put('fewerlines_text', big ? 'large' : ''); paint();
    });
    th.addEventListener('click', function () {
      var next = isDark() ? 'light' : 'dark';
      root.setAttribute('data-theme', next); put('fewerlines_theme', next); paint();
    });
    bar.appendChild(aa); bar.appendChild(th); document.body.appendChild(bar); paint();
  }
  if (document.body) build(); else document.addEventListener('DOMContentLoaded', build);
})();

/* Copyright year follows the calendar: any element marked data-year shows the current year */
(function(){function y(){var n=String(new Date().getFullYear());document.querySelectorAll('[data-year]').forEach(function(e){e.textContent=n})}if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',y);else y();})();
