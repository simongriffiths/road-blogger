/**
 * subscribe.js
 * Handles the subscribe form submission.
 * Relative URL — same-origin, no CORS required.
 */
(function () {
  'use strict';

  const ORDS_ENDPOINT = window.ROAD_BLOGGER_SUBSCRIBE_ENDPOINT || '/ords/roadblogdev/subscribe';
  const MESSAGES = Object.assign({
    loading: 'Subscribing...',
    submit: 'Subscribe',
    missingEmail: 'Please enter your email address.',
    missingConsent: 'Please confirm you agree to receive emails.',
    success: 'Check your inbox to confirm your subscription.',
    invalidEmail: 'Please enter a valid email address.',
    genericError: 'Something went wrong. Please try again.',
    connectError: 'Could not connect. Please try again.'
  }, window.ROAD_BLOGGER_SUBSCRIBE_MESSAGES || {});

  const form     = document.getElementById('subscribe-form');
  const status   = document.getElementById('sub-status');
  const submit   = document.getElementById('sub-submit');

  if (!form) return;  // Guard — partial may not be on every page

  function setStatus(message, type) {
    status.textContent  = message;
    status.className    = type ? 'sub-status sub-status--' + type : 'sub-status';
  }

  function setLoading(loading) {
    submit.disabled    = loading;
    submit.textContent = loading ? MESSAGES.loading : MESSAGES.submit;
  }

  function showSuccess(message) {
    form.querySelectorAll('.form-field, .form-actions').forEach(function (el) {
      el.style.display = 'none';
    });
    setStatus(message, 'success');
  }

  async function parseResponse(response) {
    const text = await response.text();
    if (!text) return {};

    try {
      return JSON.parse(text);
    } catch (err) {
      console.error('Subscribe response was not JSON:', text);
      return {};
    }
  }

  form.addEventListener('submit', async function (e) {
    e.preventDefault();

    const email    = document.getElementById('sub-email').value.trim();
    const name     = document.getElementById('sub-name').value.trim();
    const honeypot = document.getElementById('sub-website').value;
    const consent  = document.getElementById('sub-consent').checked;

    // Client-side validation
    if (!email) {
      setStatus(MESSAGES.missingEmail, 'error');
      return;
    }
    if (!consent) {
      setStatus(MESSAGES.missingConsent, 'error');
      return;
    }

    setLoading(true);
    setStatus('', '');

    try {
      const response = await fetch(ORDS_ENDPOINT, {
        method:  'POST',
        headers: { 'Content-Type': 'text/plain' },
        body:    JSON.stringify({
          email:      email,
          first_name: name,
          source_url: window.location.href,
          website:    honeypot   // honeypot — bots populate this
        })
      });

      const data = await parseResponse(response);

      if (response.ok && data.status === 'ok') {
        showSuccess(MESSAGES.success);
      } else if (data.status === 'invalid_email') {
        setStatus(MESSAGES.invalidEmail, 'error');
      } else {
        setStatus(MESSAGES.genericError, 'error');
      }

    } catch (err) {
      setStatus(MESSAGES.connectError, 'error');
      console.error('Subscribe error:', err);
    } finally {
      setLoading(false);
    }
  });

}());
