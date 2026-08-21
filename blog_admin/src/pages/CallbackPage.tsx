import { Navigate } from 'react-router-dom';

import { useAuth } from '../hooks/useAuth';

/**
 * Where Auth0 returns to after a sign-in.
 *
 * The SDK handles the exchange itself on mount, so this page only has to wait and then get out of
 * the way. It needs no ORDS change: the UI module already returns index.html for any path without
 * a file extension, which was confirmed before phase 1 rather than assumed.
 */
export function CallbackPage() {
  const { isLoading, isAuthenticated, error } = useAuth();

  if (isLoading) {
    return <p className="panel muted">Completing sign-in...</p>;
  }

  if (error) {
    return (
      <div className="panel stack">
        <h2>Sign-in failed</h2>
        <p className="muted" role="alert">{error.message}</p>
      </div>
    );
  }

  return <Navigate replace to={isAuthenticated ? '/' : '/login'} />;
}
