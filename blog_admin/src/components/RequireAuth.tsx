import { Navigate, Outlet, useLocation } from 'react-router-dom';

import { useAuth } from '../hooks/useAuth';

/**
 * Route guard: is there a signed-in person at all?
 *
 * Ported from road-cal, with the token check replaced by the provider-agnostic isAuthenticated.
 *
 * This is convenience, not a control. Every endpoint behind these routes is protected by ORDS and,
 * from phase 9, by require_permission in the database. Removing this component would make the
 * application rude, not insecure.
 */
export function RequireAuth() {
  const { isAuthenticated, isLoading } = useAuth();
  const location = useLocation();

  // The SDK reads its stored session on first paint. Redirecting during that window would bounce a
  // signed-in person to the sign-in page on every reload.
  if (isLoading) {
    return <p className="panel muted">Checking your session...</p>;
  }

  if (!isAuthenticated) {
    return (
      <Navigate
        replace
        to="/login"
        state={{ from: `${location.pathname}${location.search}` }}
      />
    );
  }

  return <Outlet />;
}
