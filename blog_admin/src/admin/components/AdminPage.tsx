import { NavLink, Outlet } from 'react-router-dom';

import styles from './Admin.module.css';

/**
 * The shell for the administration screens: a heading and a two-tab row.
 *
 * Routes are /access/... rather than road-cal's /admin/..., matching the API. ROAD Blogger has a
 * separate /admin/ API for GDPR and reports, and two different meanings of /admin/ in one
 * application is a trap for whoever reads this next.
 *
 * Tabs rather than two top-level nav entries, because Principals and Roles are two views of one
 * model and separate nav entries would imply otherwise. The selected tab lives in the route rather
 * than in state, so it survives reload and can be linked -- the same reasoning
 * calendar-ui-design-spec-v1.md section 8.1.1 applied to the calendar's `?view=`.
 */
export function AdminPage() {
  return (
    <div className="panel stack">
      <div className="section-heading">
        <h2>Administration</h2>
        <p className="muted">
          Principals, the roles they hold, and the permissions those roles compose. Every change
          here is checked again on the server.
        </p>
      </div>

      <nav className={styles.tabs}>
        <NavLink
          className={({ isActive }) => `${styles.tab} ${isActive ? styles.tabActive : ''}`}
          to="/access/principals"
        >
          Principals
        </NavLink>
        <NavLink
          className={({ isActive }) => `${styles.tab} ${isActive ? styles.tabActive : ''}`}
          to="/access/roles"
        >
          Roles
        </NavLink>
      </nav>

      <div className={styles.outlet}>
        <Outlet />
      </div>
    </div>
  );
}
