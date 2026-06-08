/**
 * analytics.js
 * Best-effort public pageview analytics.
 * No cookies, no localStorage, no personal identity.
 */
(function () {
  'use strict';

  var endpoint = window.ROAD_BLOGGER_ANALYTICS_ENDPOINT || '/ords/roadblogdev/analytics/pageview';
  var sessionIdKey = 'road_blogger_session_id';
  var sessionStartedKey = 'road_blogger_session_started_at';
  var sessionPageSeqKey = 'road_blogger_session_page_seq';

  function timezone() {
    try {
      return Intl.DateTimeFormat().resolvedOptions().timeZone || '';
    } catch (err) {
      return '';
    }
  }

  function randomSessionId() {
    var bytes;
    var values = [];

    if (window.crypto && window.crypto.getRandomValues) {
      bytes = new Uint8Array(16);
      window.crypto.getRandomValues(bytes);
      for (var i = 0; i < bytes.length; i += 1) {
        values.push(bytes[i].toString(16).padStart(2, '0'));
      }
      return values.join('');
    }

    return String(Date.now()) + Math.random().toString(16).slice(2);
  }

  function sessionContext() {
    var storage;
    var id;
    var startedAt;
    var seq;

    try {
      storage = window.sessionStorage;
      if (!storage) {
        return {};
      }

      id = storage.getItem(sessionIdKey);
      startedAt = storage.getItem(sessionStartedKey);

      if (!id || !startedAt) {
        id = randomSessionId();
        startedAt = new Date().toISOString();
        storage.setItem(sessionIdKey, id);
        storage.setItem(sessionStartedKey, startedAt);
        storage.setItem(sessionPageSeqKey, '0');
      }

      seq = parseInt(storage.getItem(sessionPageSeqKey) || '0', 10);
      if (!Number.isFinite(seq) || seq < 0) {
        seq = 0;
      }
      seq += 1;
      storage.setItem(sessionPageSeqKey, String(seq));

      return {
        session_id: id,
        session_started_at: startedAt,
        session_page_seq: seq
      };
    } catch (err) {
      return {};
    }
  }

  function send() {
    var session = sessionContext();
    var payload = JSON.stringify({
      path: window.location.pathname + window.location.search,
      title: document.title || '',
      referrer: document.referrer || '',
      language: navigator.language || '',
      screen_width: window.screen ? window.screen.width : null,
      screen_height: window.screen ? window.screen.height : null,
      timezone: timezone(),
      event_ts: new Date().toISOString(),
      session_id: session.session_id || null,
      session_started_at: session.session_started_at || null,
      session_page_seq: session.session_page_seq || null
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
