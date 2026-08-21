import { Navigate } from 'react-router-dom';

import { useAuth } from '../hooks/useAuth';

/**
 * There is deliberately no username or password field here.
 *
 * Under an external identity provider the application never sees a password: the button hands the
 * browser to Auth0, which authenticates the person and sends them back. That is the whole reason
 * this application has no client secret and no credential handling of its own.
 */
export function LoginPage() {
  const { isAuthenticated, isLoading, signIn, error } = useAuth();

  if (isLoading) {
    return <p className="panel muted">Checking your session...</p>;
  }

  if (isAuthenticated) {
    return <Navigate replace to="/" />;
  }

  return (
    <main className="app-shell">
      <header className="topbar">
        <div>
          <p className="eyebrow">ROAD Blogger</p>
          <h1>Admin Workspace</h1>
        </div>
      </header>

      <div className="panel stack">
        <div className="section-heading">
          <h2>Sign in</h2>
          <p className="muted">
            You will be taken to Auth0 to sign in, then returned here.
          </p>
        </div>

        {error ? (
          <p className="muted" role="alert">
            Sign-in failed: {error.message}
          </p>
        ) : null}

        <button className="tab tab--active" type="button" onClick={signIn}>
          Sign in
        </button>
      </div>
    </main>
  );
}
