/**
 * search.js
 * Handles ROAD Blogger semantic search on static Hugo pages.
 */
(function () {
  'use strict';

  var endpoint = window.ROAD_BLOGGER_SEARCH_ENDPOINT || '/ords/roadblogdev/search';
  var limit = parseInt(window.ROAD_BLOGGER_SEARCH_LIMIT || '10', 10);
  var language = window.ROAD_BLOGGER_SEARCH_LANGUAGE || '';
  var messages = Object.assign({
    submit: 'Search',
    loading: 'Searching...',
    empty: 'No results found.',
    unavailable: 'Search is not available in this browser.',
    failed: 'Search failed. Please try again.',
    resultSingular: '1 result',
    resultPlural: 'results'
  }, window.ROAD_BLOGGER_SEARCH_MESSAGES || {});
  var form = document.getElementById('road-search-form');
  var input = document.getElementById('road-search-query');
  var submit = document.getElementById('road-search-submit');
  var status = document.getElementById('road-search-status');
  var results = document.getElementById('road-search-results');
  var debounceTimer = null;
  var activeController = null;

  if (!form || !input || !status || !results) return;

  if (!Number.isFinite(limit) || limit < 1) {
    limit = 10;
  }
  limit = Math.min(limit, 20);

  function setStatus(message, type) {
    status.textContent = message || '';
    status.className = 'road-search__status road-search__status--' + (type || 'idle');
  }

  function setLoading(loading) {
    if (submit) {
      submit.disabled = loading;
      submit.textContent = loading ? messages.loading : messages.submit;
    }
  }

  function clearResults() {
    results.innerHTML = '';
  }

  function escapeHtml(value) {
    return String(value || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function safePath(value) {
    var url = String(value || '');
    if (!url.startsWith('/') || url.startsWith('//')) {
      return '#';
    }
    return url;
  }

  function resultHtml(item) {
    return [
      '<article class="road-search-result">',
      '<a class="road-search-result__link" href="', escapeHtml(safePath(item.url)), '">',
      '<h2 class="road-search-result__title">', escapeHtml(item.title), '</h2>',
      '</a>',
      item.snippet ? '<p class="road-search-result__snippet">' + escapeHtml(item.snippet) + '</p>' : '',
      '</article>'
    ].join('');
  }

  function renderResults(items) {
    if (!items || items.length === 0) {
      clearResults();
      setStatus(messages.empty, 'empty');
      return;
    }

    results.innerHTML = items.map(resultHtml).join('');
    setStatus(items.length === 1 ? messages.resultSingular : items.length + ' ' + messages.resultPlural, 'success');
  }

  function search(query) {
    if (query.length < 2) {
      clearResults();
      setStatus('', 'idle');
      return;
    }

    if (!window.fetch) {
      setStatus(messages.unavailable, 'error');
      return;
    }

    if (activeController) {
      activeController.abort();
    }

    activeController = window.AbortController ? new AbortController() : null;
    setLoading(true);
    setStatus(messages.loading, 'loading');

    var url = endpoint + '?query=' + encodeURIComponent(query) + '&limit=' + encodeURIComponent(limit);
    if (language) {
      url += '&language=' + encodeURIComponent(language);
    }
    var options = {
      method: 'GET',
      headers: { 'Accept': 'application/json' },
      credentials: 'omit',
      cache: 'no-store'
    };

    if (activeController) {
      options.signal = activeController.signal;
    }

    fetch(url, options)
      .then(function (response) {
        if (!response.ok) {
          throw new Error('Search request failed: ' + response.status);
        }
        return response.json();
      })
      .then(function (data) {
        renderResults(data.items || []);
      })
      .catch(function (err) {
        if (err && err.name === 'AbortError') {
          return;
        }
        clearResults();
        setStatus(messages.failed, 'error');
      })
      .finally(function () {
        setLoading(false);
      });
  }

  function scheduleSearch() {
    var query = input.value.trim();
    window.clearTimeout(debounceTimer);
    debounceTimer = window.setTimeout(function () {
      search(query);
    }, 300);
  }

  form.addEventListener('submit', function (event) {
    event.preventDefault();
    window.clearTimeout(debounceTimer);
    search(input.value.trim());
  });

  input.addEventListener('input', scheduleSearch);
}());
