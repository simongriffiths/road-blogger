import { createContext, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';

import { getSessionIdentity } from '../api/session';
import type { SessionIdentity } from '../types/session';
import { useAuth } from '../hooks/useAuth';

/**
 * One fetch of /session/me/, shared.
 *
 * Ported from road-cal. Two things changed for ROAD Blogger:
 *
 *   1. It waits on `isAuthenticated` from AuthContext rather than checking for a stored token.
 *      Under Auth0 the SDK owns the token and there is nothing in sessionStorage to look at.
 *   2. It reloads when the signed-in person changes. road-cal could not switch accounts, so its
 *      version loads once; ROAD Blogger has two accounts for one person and a Switch account
 *      control, and a stale identity after switching would show the wrong permissions.
 *
 * Distinct from AuthContext, and the split is the point. AuthContext answers "is somebody signed
 * in" from Auth0. This answers "what may they do" from the database. The second is the one that
 * decides anything.
 */

export interface SessionContextValue {
  identity: SessionIdentity | null;
  loading: boolean;

  /**
   * True only when the signed-in principal holds the named permission.
   *
   * Fails closed on every uncertain state — no identity yet, a failed fetch, a response without a
   * permissions array. Hiding a control someone could have used is a usability bug; showing one
   * they cannot use is a refusal they did not expect. Neither is a security event: the server
   * checks regardless.
   */
  can: (permission: string) => boolean;

  /** Re-reads /session/me/. Used after a grant or revoke affecting the signed-in principal. */
  refresh: () => Promise<void>;
}

export const SessionContext = createContext<SessionContextValue | null>(null);

export function SessionProvider({ children }: { children: ReactNode }) {
  const { isAuthenticated, isLoading: authLoading } = useAuth();
  const [identity, setIdentity] = useState<SessionIdentity | null>(null);
  const [loading, setLoading] = useState(false);

  // Survives the effect's cleanup so a refresh racing an unmount cannot set state afterwards.
  const mounted = useRef(true);

  const load = useCallback(async () => {
    if (!isAuthenticated) {
      setIdentity(null);
      return;
    }

    setLoading(true);
    try {
      const next = await getSessionIdentity();
      if (mounted.current) {
        setIdentity(next);
      }
    } catch {
      // Swallowed deliberately. A 401 is already handled centrally by the API client, which sends
      // the person to sign in; anything else leaves identity null, can() false, and the screens
      // showing their own error state. A banner here would fire on every load of a signed-out
      // browser.
      if (mounted.current) {
        setIdentity(null);
      }
    } finally {
      if (mounted.current) {
        setLoading(false);
      }
    }
  }, [isAuthenticated]);

  useEffect(() => {
    mounted.current = true;
    if (!authLoading) {
      void load();
    }
    return () => {
      mounted.current = false;
    };
  }, [load, authLoading]);

  const value = useMemo<SessionContextValue>(() => {
    const held = new Set(identity?.permissions ?? []);
    return {
      identity,
      loading: loading || authLoading,
      can: (permission: string) => held.has(permission),
      refresh: load
    };
  }, [identity, loading, authLoading, load]);

  return <SessionContext.Provider value={value}>{children}</SessionContext.Provider>;
}
