import { StatsPage } from './pages/StatsPage';
import { useAuth } from './hooks/useAuth';
import { useSession } from './hooks/useSession';
import { Link } from 'react-router-dom';

export function App() {
  const { displayName, signOut, switchAccount } = useAuth();
  const { identity, loading, can } = useSession();

  return (
    <main className="app-shell">
      <header className="topbar">
        <div>
          <p className="eyebrow">ROAD Blogger</p>
          <h1>Admin Workspace</h1>
        </div>

        <div className="topbar-account">
          {displayName ? <span className="status-pill">{displayName}</span> : null}

          {/*
            Which account am I in? With two accounts for one person -- an administrator and an
            ordinary user -- the answer is not obvious from a name, and acting in the wrong one is
            the mistake the two-account model exists to make visible. These roles come from
            /session/me/, so they are the DATABASE's answer, not the token's.
          */}
          {loading ? (
            <span className="status-pill">...</span>
          ) : identity ? (
            identity.roles.map((role) => (
              <span className="status-pill" key={role} title={`Database role: ${role}`}>
                {role}
              </span>
            ))
          ) : null}

          {/*
            Two controls, not one, and the difference matters with two accounts for one person.

            Sign out ends BOTH sessions -- the app's stored token and the Auth0 session cookie. Only
            clearing the local token would leave Auth0 still recognising you, so the next "Sign in"
            would silently return the same account and look like the sign-out had failed.

            Switch account forces Auth0 to ask who you are even though it already knows, which is
            the only way to move between the administrator and ordinary accounts without clearing
            browser data.
          */}
          <button className="tab" type="button" onClick={switchAccount}>
            Switch account
          </button>
          <button className="tab" type="button" onClick={signOut}>
            Sign out
          </button>
        </div>
      </header>

      <nav className="tabs" aria-label="Admin sections">
        <button className="tab tab--active" type="button" aria-current="page">
          Stats
        </button>

        {/*
          Shown only to a principal who can actually use it. This is COURTESY, not a control:
          RequirePermission guards the route, road.admin.rw guards the address at ORDS, and
          require_permission guards each operation in the database. Hiding the link stops someone
          walking into a refusal; it does not stop anything else.
        */}
        {can('road.role.grant') ? (
          <Link className="tab" to="/access/principals">
            Administration
          </Link>
        ) : null}
      </nav>

      <StatsPage />
    </main>
  );
}
