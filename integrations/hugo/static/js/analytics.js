/**
 * analytics.js
 * Best-effort public pageview analytics.
 * No cookies, no local storage, no personal identity.
 */
(function () {
  'use strict';

  var endpoint = window.ROAD_BLOGGER_ANALYTICS_ENDPOINT || '/ords/roadblogdev/analytics/pageview';

  function timezone() {
    try {
      return Intl.DateTimeFormat().resolvedOptions().timeZone || '';
    } catch (err) {
      return '';
    }
  }

  function send() {
    var payload = JSON.stringify({
      path: window.location.pathname + window.location.search,
      title: document.title || '',
      referrer: document.referrer || '',
      language: navigator.language || '',
      screen_width: window.screen ? window.screen.width : null,
      screen_height: window.screen ? window.screen.height : null,
      timezone: timezone(),
      event_ts: new Date().toISOString()
    });

    if (navigator.sendBeacon) {
      var blob = new Blob([payload], { type: 'text/plain' });
      if (navigator.sendBeacon(endpoint, blob)) {
        return;
      }
    }

    if (window.fetch) {
      fetch(endpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'text/plain' },
        body: payload,
        keepalive: true,
        credentials: 'omit',
        cache: 'no-store'
      }).catch(function () {});
    }
  }

  if (document.readyState === 'complete') {
    setTimeout(send, 0);
  } else {
    window.addEventListener('load', function () {
      setTimeout(send, 0);
    }, { once: true });
  }
}());
