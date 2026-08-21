import { getOrdsRootUrl, ROUTER_BASENAME } from '../config/runtime';

export type ApiError = {
  status: number;
  message: string;
};

/**
 * How the client obtains a bearer token.
 *
 * Registered once at start-up by the bridge in main.tsx. This module stays a plain function module
 * -- it knows nothing about React and nothing about Auth0, which is what lets the identity provider
 * change without touching any caller. Before registration, and when signed out, the provider
 * returns null and requests simply go without a token, which the server answers with 401.
 */
type TokenProvider = () => Promise<string | null>;

let tokenProvider: TokenProvider = async () => null;

export function setTokenProvider(provider: TokenProvider): void {
  tokenProvider = provider;
}


/**
 * Sends the caller to the sign-in page after a 401, at most once in any short window.
 *
 * The guard is not paranoia. A full-page redirect that itself provokes another 401 is an infinite
 * refresh loop, and the browser will happily run it forever -- which is exactly what happened on
 * 2026-08-21 when a request went out before the token getter was registered. That specific cause is
 * fixed in main.tsx, but the failure mode is bad enough to be worth making structurally impossible:
 * any future reason for an early 401 produces one redirect and then a visible error, instead of a
 * page that thrashes and tells the user nothing.
 *
 * Recorded in sessionStorage rather than a module variable, because a full page load resets module
 * state and it is precisely across reloads that the loop happens.
 */
const REDIRECT_MARKER = 'road_blogger.last_401_redirect';
const REDIRECT_COOLDOWN_MS = 5000;

function redirectToSignIn(): void {
  const loginPath = `${ROUTER_BASENAME}/login`;

  if (window.location.pathname === loginPath) {
    return;
  }

  const last = Number(window.sessionStorage.getItem(REDIRECT_MARKER) ?? '0');
  if (Number.isFinite(last) && Date.now() - last < REDIRECT_COOLDOWN_MS) {
    // Already tried very recently and we are back here, so redirecting again would loop. Let the
    // error surface to the caller instead: a broken screen with a message beats a spinning one.
    return;
  }

  window.sessionStorage.setItem(REDIRECT_MARKER, String(Date.now()));
  window.location.assign(loginPath);
}

export async function apiRequest<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token = await tokenProvider();
  const headers = new Headers(options.headers);

  if (token) {
    headers.set('Authorization', `Bearer ${token}`);
  }

  if (options.body && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json');
  }

  const response = await fetch(`${getOrdsRootUrl()}${path}`, {
    ...options,
    headers
  });

  const payload = await response.json().catch(() => null);

  // authentication-spec-v1.md §4.6: on a 401 the caller is treated as signed out and sent to the
  // sign-in page, with NO banner for the 401 itself. Handled centrally so every endpoint behaves
  // the same -- road-cal's note records that having it in one page only left an expired session
  // showing error banners over empty screens instead of asking the person to sign in again.
  //
  // Deliberately does not clear any stored token: the Auth0 SDK owns that, and clearing it here
  // would fight the refresh it may be part-way through.
  if (response.status === 401) {
    redirectToSignIn();
  }

  if (!response.ok) {
    throw {
      status: response.status,
      message:
        payload?.message ??
        payload?.error ??
        `Request failed with status ${response.status}`
    } satisfies ApiError;
  }

  return payload as T;
}
