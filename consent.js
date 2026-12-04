/* Fewer Lines: Google Analytics, only with permission.
   Nothing from Google loads until a visitor taps Allow. The choice is kept in
   this browser (localStorage "fewerlines_consent": "yes" or "no") and can be
   changed on Your Privacy Choices. A Global Privacy Control signal counts as "no". */
(function () {
  var GTM = 'GTM-WC55XCCF', KEY = 'fewerlines_consent';
  function get() { try { return localStorage.getItem(KEY); } catch (_) { return null; } }
  function put(v) { try { localStorage.setItem(KEY, v); } catch (_) {} }

  function loadGoogle() {
    if (window.__flGtm) return; window.__flGtm = true;
    window.dataLayer = window.dataLayer || [];
    function gtag() { dataLayer.push(arguments); }
    window.gtag = gtag;
    // analytics only: no advertising features, ever
    gtag('consent', 'default', { analytics_storage: 'granted', ad_storage: 'denied',
      ad_user_data: 'denied', ad_personalization: 'denied' });
    dataLayer.push({ 'gtm.start': new Date().getTime(), event: 'gtm.js' });
    var s = document.createElement('script');
    s.async = true; s.src = 'https://www.googletagmanager.com/gtm.js?id=' + GTM;
    document.head.appendChild(s);
  }

  function dropGoogleCookies() {
    var host = location.hostname, doms = ['', host, '.' + host, '.' + host.replace(/^www\./, '')];
    document.cookie.split(';').forEach(function (c) {
      var n = c.split('=')[0].trim();
      if (/^_ga|^_gid|^_gat/.test(n)) doms.forEach(function (d) {
        document.cookie = n + '=; Max-Age=0; path=/' + (d ? '; domain=' + d : '');
      });
    });
  }

  function hideBar() { var b = document.getElementById('flConsent'); if (b) b.remove(); }

  function choose(yes) {
    put(yes ? 'yes' : 'no'); hideBar();
    if (yes) loadGoogle();
    else if (window.__flGtm) { dropGoogleCookies(); location.reload(); }
    else dropGoogleCookies();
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
      'padding:16px 18px;font:15px/1.5 "Times New Roman",Times,serif;display:flex;gap:12px 16px;flex-wrap:wrap;align-items:center';
    b.innerHTML =
      '<p style="margin:0;flex:1 1 260px">May we count your visit with Google Analytics? It uses cookies to tell us how many people come and from where. ' +
      'No ads, ever. <a href="cookies.html" style="color:inherit">Cookie Policy</a></p>' +
      '<span style="display:flex;gap:8px">' +
      '<button type="button" data-c="no" style="min-height:44px;padding:8px 16px;border:1px solid #0a0a0a;background:#fff;color:#0a0a0a;font:inherit;font-size:.75rem;letter-spacing:2px;text-transform:uppercase;cursor:pointer">No thanks</button>' +
      '<button type="button" data-c="yes" style="min-height:44px;padding:8px 16px;border:1px solid #0a0a0a;background:#0a0a0a;color:#fff;font:inherit;font-size:.75rem;letter-spacing:2px;text-transform:uppercase;cursor:pointer">Allow</button></span>';
    b.addEventListener('click', function (e) {
      var t = e.target.closest('[data-c]'); if (t) choose(t.getAttribute('data-c') === 'yes');
    });
    document.body.appendChild(b);
  }

  var c = get();
  if (c === 'yes') loadGoogle();
  else if (c === null) {
    if (navigator.globalPrivacyControl) put('no');
    else if (document.body) showBar(); else document.addEventListener('DOMContentLoaded', showBar);
  }
})();
