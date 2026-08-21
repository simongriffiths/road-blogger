import { Outlet } from 'react-router-dom';

import { useSession } from '../hooks/useSession';

interface RequirePermissionProps {
  permission: string;
}

/**
 * Route guard for a permission, layered inside RequireAuth rather than replacing it.
 *
 * RequireAuth answers "is there a signed-in person"; this answers "may this principal". They are
 * separate questions with separate outcomes — no session means sign in, no permission means you are
 * signed in as the wrong person — and collapsing them would bounce an authorised user to the
 * sign-in page for a problem signing in again cannot fix.
 *
 * This is convenience, not a control. Every endpoint behind these routes is protected by ORDS, and
 * from phase 9 by require_permission in the database, whatever this component decides.
 */
export function RequirePermission({ permission }: RequirePermissionProps) {
  const { can, loading, identity } = useSession();

  // The session is still in flight on first paint. Rendering the denial here would flash "not
  // authorised" at every administrator on every load; redirecting would send them elsewhere
  // entirely before the answer arrives.
  if (loading || identity === null) {
    return <p className="panel muted">Checking your permissions...</p>;
  }

  if (!can(permission)) {
    return (
      <div className="panel stack">
        <div className="section-heading">
          <h2>Not authorised</h2>
          <p className="muted">
            This area needs the <code>{permission}</code> permission, which your account does not
            hold. An administrator can grant it.
          </p>
        </div>
      </div>
    );
  }

  return <Outlet />;
}
