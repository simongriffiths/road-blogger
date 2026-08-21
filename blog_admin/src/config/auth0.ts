import type { Auth0ProviderOptions } from '@auth0/auth0-react';

import { ROUTER_BASENAME } from './runtime';

/**
 * Auth0 configuration for the ROAD Blogger admin page.
 *
 * Every value here is public. The domain, client id and audience all travel inside the built
 * bundle and inside every token, so they belong in .env files and in git. The application has no
 * client secret and must never be given one: a browser cannot keep a password hidden, which is
 * precisely why it signs people in by redirecting them to Auth0 instead.
 */

function required(name: string, value: string | undefined): string {
  if (!value) {
    // Fail at startup rather than at the first sign-in attempt. A missing audience produces a token
    // for the wrong resource, which ORDS rejects with a generic 401 that says nothing about
    // configuration -- the failure mode spec-patch-01 §5.2 exists to avoid.
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

export const auth0Config: Auth0ProviderOptions = {
  domain: required('VITE_AUTH0_DOMAIN', import.meta.env.VITE_AUTH0_DOMAIN),
  clientId: required('VITE_AUTH0_CLIENT_ID', import.meta.env.VITE_AUTH0_CLIENT_ID),

  authorizationParams: {
    redirect_uri: `${window.location.origin}${ROUTER_BASENAME}/callback`,

    // The API being called. Without it Auth0 issues an opaque token for its own userinfo endpoint
    // rather than a signed JWT for ROAD Blogger, and ORDS cannot validate it.
    audience: required('VITE_AUTH0_AUDIENCE', import.meta.env.VITE_AUTH0_AUDIENCE),

    // Ask for all three. Auth0 returns only the ones this person's role actually grants -- verified
    // 2026-08-21, where the same request yielded road.admin.rw for the ADMIN and not for the USER.
    // Asking for more than you hold is normal and is how the filtering works; it is not an error.
    scope: 'openid profile email session.me.read blog.api road.admin.rw'
  },

  // Sessions survive a page refresh. This is a deliberate, recorded deviation from
  // authentication-spec-v1.md §4.4, which forbids localStorage -- see spec-patch-01 §12.1. The
  // condition it rests on: nothing untrusted executes on this origin. The admin page is a closed
  // build with no third-party scripts and no user-authored HTML, and that must stay true.
  //
  // Rotation is what makes it acceptable: each refresh token is used once and replaced, and reuse
  // is detected. Without rotation this would be a long-lived credential sitting at rest.
  cacheLocation: 'localstorage',
  useRefreshTokens: true
};
