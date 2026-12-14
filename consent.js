/* Fewer Lines: Google Analytics cookies, only with permission.
   Google's tag sits in every public page's <head> with Consent Mode set to
   "denied", so it sets no cookies until a visitor taps Allow. The choice is kept in
   this browser (localStorage "fewerlines_consent": "yes" or "no") and can be
   changed on Your Privacy Choices. A Global Privacy Control signal counts as "no". */
(function () {
  var KEY = 'fewerlines_consent';
  function get() { try { return localStorage.getItem(KEY); } catch (_) { return null; } }
  function put(v) { try { localStorage.setItem(KEY, v); } catch (_) {} }

  // Google's tag is on every page (see <head>), with cookies off by default.
  // These only switch Google Analytics cookies on or off.
  function gtagSafe() { window.dataLayer = window.dataLayer || []; window.dataLayer.push(arguments); }
  function grant() { gtagSafe('consent', 'update', { analytics_storage: 'granted' }); }
  function deny() { gtagSafe('consent', 'update', { analytics_storage: 'denied' }); }

  function dropGoogleCookies() {
    var host = location.hostname, doms = ['', host, '.' + host, '.' + host.replace(/^www\./, '')];
    document.cookie.split(';').forEach(function (c) {
      var n = c.split('=')[0].trim();
      if (/^_ga|^_gid|^_gat/.test(n)) doms.forEach(function (d) {
        document.cookie = n + '=; Max-Age=0; path=/' + (d ? '; domain=' + d : '');
      });
    });
  }

  function hideBar() { var b = document.getElementById('flConsent'); if (b) { b.remove(); document.body.style.paddingBottom = ''; }; }

  function choose(yes) {
    put(yes ? 'yes' : 'no'); hideBar();
    if (yes) grant(); else { deny(); dropGoogleCookies(); }
    document.dispatchEvent(new CustomEvent('fl-consent', { detail: yes }));
  }
  window.flConsent = { get: get, set: choose, dropCookies: dropGoogleCookies };

  function showBar() {
    if (document.getElementById('flConsent')) return;
    // wait until the welcome note (or any open dialog) is closed
    if (document.querySelector('.veil.on')) { setTimeout(showBar, 700); return; }
    var b = document.createElement('section');
    b.id = 'flConsent'; b.setAttribute('aria-label', 'Cookie choice');
    b.style.cssText = 'position:fixed;left:12px;right:12px;bottom:12px;z-index:60;max-width:560px;margin:0 auto;' +
      'background:#fff;color:#0a0a0a;border:1px solid #0a0a0a;box-shadow:0 10px 30px rgba(0,0,0,.14);' +
      (innerWidth < 700 ? 'padding:10px 12px;font:14px/1.45 "Times New Roman",Times,serif;' : 'padding:16px 18px;font:15px/1.5 "Times New Roman",Times,serif;') +
      'display:flex;gap:10px 16px;flex-wrap:wrap;align-items:center';
    b.innerHTML =
      (innerWidth < 700
        ? '<p style="margin:0;flex:1 1 260px">May we count your visit with Google Analytics? No ads, ever. <a href="cookies.html" style="color:inherit">Cookie Policy</a></p>'
        : '<p style="margin:0;flex:1 1 260px">May we count your visit with Google Analytics? It uses cookies to tell us how many people come and from where. ' +
          'No ads, ever. <a href="cookies.html" style="color:inherit">Cookie Policy</a></p>') +
      '<span style="display:flex;gap:8px">' +
      '<button type="button" data-c="no" style="min-height:44px;padding:8px 16px;border:1px solid #0a0a0a;background:#fff;color:#0a0a0a;font:inherit;font-size:.75rem;letter-spacing:2px;text-transform:uppercase;cursor:pointer">No thanks</button>' +
      '<button type="button" data-c="yes" style="min-height:44px;padding:8px 16px;border:1px solid #0a0a0a;background:#0a0a0a;color:#fff;font:inherit;font-size:.75rem;letter-spacing:2px;text-transform:uppercase;cursor:pointer">Allow</button></span>';
    b.addEventListener('click', function (e) {
      var t = e.target.closest('[data-c]'); if (t) choose(t.getAttribute('data-c') === 'yes');
    });
    document.body.appendChild(b);
    // let the page make room, so the banner never sits on top of the game
    document.body.style.paddingBottom = (b.offsetHeight + 24) + 'px';
    try { window.dispatchEvent(new Event('fl-consent-shown')); } catch (_) {}
  }

  // keep other open tabs in step when the choice changes
  window.addEventListener('storage', function (e) {
    if (e.key !== KEY) return;
    if (e.newValue === 'yes') { grant(); hideBar(); }
    else { deny(); dropGoogleCookies(); if (e.newValue === 'no') hideBar(); }
  });

  var c = get();
  if (c === null) {
    if (navigator.globalPrivacyControl) put('no');
    else if (document.body) showBar(); else document.addEventListener('DOMContentLoaded', showBar);
  }
})();
