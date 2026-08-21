import { createContext, useCallback, useMemo } from 'react';
import type { ReactNode } from 'react';
import { useAuth0 } from '@auth0/auth0-react';

import { ROUTER_BASENAME } from '../config/runtime';

/**
 * The provider-agnostic authentication shell.
 *
 * This exists so that **no feature component imports Auth0 directly**, which is what
 * authentication-spec-v1.md §5.5 requires and what makes the identity provider swappable at all.
 * road-blogger is the demonstration that ROAD supports two providers behind one application
 * contract; a StatsPage that called `useAuth0()` would quietly undo that.
 *
 * Everything Auth0-shaped stops here. Components see isAuthenticated, a display name, a way in and
 * a way out, and a token getter that says nothing about who issued the token.
 */

export interface AuthContextValue {
  isAuthenticated: boolean;
  isLoading: boolean;
  /** Display name for the signed-in person, or null. Never used for authorisation. */
  displayName: string | null;
  error: Error | null;
  signIn: () => void;
  signOut: () => void;
  /**
   * Sign in as somebody else.
   *
   * Auth0 keeps its own session cookie, separate from this application's stored token, so an
   * ordinary signIn() after a signOut() would silently return whoever Auth0 still recognises. This
   * asks Auth0 to prompt even when it already knows the answer -- the only way to move between the
   * administrator and ordinary accounts without clearing browser data.
   */
  switchAccount: () => void;
  /**
   * Returns a bearer token, refreshing it if needed, or null when not signed in.
   *
   * Returns null rather than throwing on failure: the API client treats a missing token the same
   * as a rejected one, so a refresh that fails becomes a 401 and the ordinary signed-out path,
   * rather than an unhandled rejection somewhere in a data hook.
   */
  getToken: () => Promise<string | null>;
}

export const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const {
    isAuthenticated,
    isLoading,
    user,
    error,
    loginWithRedirect,
    logout,
    getAccessTokenSilently
  } = useAuth0();

  const getToken = useCallback(async (): Promise<string | null> => {
    if (!isAuthenticated) {
      return null;
    }
    try {
      return await getAccessTokenSilently();
    } catch {
      return null;
    }
  }, [isAuthenticated, getAccessTokenSilently]);

  const signIn = useCallback(() => {
    void loginWithRedirect();
  }, [loginWithRedirect]);

  const switchAccount = useCallback(() => {
    void loginWithRedirect({ authorizationParams: { prompt: 'login' } });
  }, [loginWithRedirect]);

  const signOut = useCallback(() => {
    // Ends BOTH sessions. The SDK's logout redirects to Auth0's /v2/logout, which clears the Auth0
    // session cookie as well as the locally stored token -- without that, Auth0 would still
    // recognise the person and the next sign-in would silently return the same account.
    //
    // Return to the admin page rather than to Auth0's own screen. This address must be listed in
    // the application's Allowed Logout URLs, or Auth0 refuses the request outright.
    logout({ logoutParams: { returnTo: `${window.location.origin}${ROUTER_BASENAME}/` } });
  }, [logout]);

  const value = useMemo<AuthContextValue>(
    () => ({
      isAuthenticated,
      isLoading,
      displayName: user?.name ?? user?.email ?? null,
      error: error ?? null,
      signIn,
      signOut,
      switchAccount,
      getToken
    }),
    [isAuthenticated, isLoading, user, error, signIn, signOut, switchAccount, getToken]
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
