import { useCallback, useEffect, useState } from 'react';

import { getPrincipals } from '../api';
import { isReserved, pageRange, principalLabel } from '../permissions';
import { PRINCIPAL_STATUSES, type Principal, type PrincipalStatus } from '../types';
import { isApiError } from '../../types/api';
import { PrincipalRolesDialog } from './PrincipalRolesDialog';
import styles from './Admin.module.css';

const PAGE_SIZE = 25;
const SEARCH_DEBOUNCE_MS = 300;

export function PrincipalsPanel() {
  const [term, setTerm] = useState('');
  const [debouncedTerm, setDebouncedTerm] = useState('');
  const [status, setStatus] = useState<PrincipalStatus | ''>('');
  const [offset, setOffset] = useState(0);

  const [principals, setPrincipals] = useState<Principal[]>([]);
  const [hasMore, setHasMore] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [managing, setManaging] = useState<Principal | null>(null);

  // Debounced so typing a name is one request, not one per keystroke.
  useEffect(() => {
    const timer = window.setTimeout(() => setDebouncedTerm(term), SEARCH_DEBOUNCE_MS);
    return () => window.clearTimeout(timer);
  }, [term]);

  // A changed filter must reset to the first page. Without this, filtering while on page 3 shows an
  // empty table and reads as "no results" when the results are simply on page 1.
  useEffect(() => {
    setOffset(0);
  }, [debouncedTerm, status]);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const collection = await getPrincipals({
        offset,
        limit: PAGE_SIZE,
        query: debouncedTerm,
        status
      });
      setPrincipals(collection.items);
      setHasMore(collection.hasMore);
      setError(null);
    } catch (caught) {
      // Design spec section 9: keep the last good data on screen and show the failure beside it,
      // rather than blanking the table. A cleared table is indistinguishable from an empty one.
      setError(
        isApiError(caught) ? caught.message : 'Could not load principals.'
      );
    } finally {
      setLoading(false);
    }
  }, [offset, debouncedTerm, status]);

  useEffect(() => {
    void load();
  }, [load]);

  const filtered = debouncedTerm.trim() !== '' || status !== '';

  function clearFilters() {
    setTerm('');
    setDebouncedTerm('');
    setStatus('');
  }

  return (
    <div>
      <div className={styles.toolbar}>
        <div className={styles.search}>
          <input
            type="search"
            value={term}
            onChange={(e) => setTerm(e.target.value)}
            placeholder="Search name, email or subject"
            aria-label="Search principals"
          />
        </div>
        <select
          value={status}
          onChange={(e) => setStatus(e.target.value as PrincipalStatus | '')}
          aria-label="Filter by status"
        >
          <option value="">Any status</option>
          {PRINCIPAL_STATUSES.map((s) => (
            <option key={s} value={s}>
              {s.charAt(0) + s.slice(1).toLowerCase()}
            </option>
          ))}
        </select>
        {loading ? <span className={styles.busy}>Loading…</span> : null}
      </div>

      {error !== null ? (
        <p className="notice notice--error">
          {error}{' '}
          <button className="button ghost" type="button" onClick={() => void load()}>
            Retry
          </button>
        </p>
      ) : null}

      {principals.length === 0 && !loading ? (
        <p className={styles.empty}>
          {filtered ? (
            <>
              No principals match.{' '}
              <button className="button ghost" type="button" onClick={clearFilters}>
                Clear filters
              </button>
            </>
          ) : (
            // Reachable on a fresh deployment, before anyone has authenticated: auto-provisioning
            // creates a principal on first sign-in, so an empty directory means nobody has yet.
            'No principals yet. One is created the first time somebody signs in.'
          )}
        </p>
      ) : (
        <div className={styles.tableWrap}>
          <table className={styles.table}>
            <thead>
              <tr>
                <th>Principal</th>
                <th>Email</th>
                <th>Status</th>
                <th>Roles</th>
                <th aria-label="Actions" />
              </tr>
            </thead>
            <tbody>
              {principals.map((principal) => (
                <PrincipalRow
                  key={principal.principal_id}
                  principal={principal}
                  onManage={() => setManaging(principal)}
                />
              ))}
            </tbody>
          </table>
        </div>
      )}

      <div className={styles.pager}>
        <button
          className="button secondary"
          type="button"
          disabled={offset === 0 || loading}
          onClick={() => setOffset(Math.max(0, offset - PAGE_SIZE))}
        >
          Previous
        </button>
        <span>{pageRange(offset, principals.length)}</span>
        <button
          className="button secondary"
          type="button"
          disabled={!hasMore || loading}
          onClick={() => setOffset(offset + PAGE_SIZE)}
        >
          Next
        </button>
      </div>

      {managing !== null ? (
        <PrincipalRolesDialog
          principal={managing}
          onClose={() => setManaging(null)}
          onChanged={() => void load()}
        />
      ) : null}
    </div>
  );
}

function PrincipalRow({
  principal,
  onManage
}: {
  principal: Principal;
  onManage: () => void;
}) {
  const label = principalLabel(principal);

  return (
    <tr>
      <td>
        <span className={styles.identity}>
          <span className={styles.identityName}>{label}</span>
          {/* The subject is what the token carries and what every audit row keys on, so it is
              shown whenever it is not already the label. */}
          {label !== principal.subject ? (
            <span className={styles.mono}>{principal.subject}</span>
          ) : null}
        </span>
      </td>
      <td>{principal.email ?? <span className="muted">—</span>}</td>
      <td>
        {/* A pill only when the status is not ACTIVE. An identical green badge on every row is
            noise; the two rare values are what an administrator is scanning for. */}
        {principal.status === 'ACTIVE' ? (
          <span className="muted">Active</span>
        ) : (
          <span className={`${styles.pill} ${styles.pillStatus}`}>{principal.status}</span>
        )}
      </td>
      <td>
        {principal.roles.length === 0 ? (
          // Not an empty cell: an empty cell reads as a rendering fault rather than as a fact.
          <span className="muted">none</span>
        ) : (
          /* The server's is_reserved flag, not a role.startsWith('road.') guess (spec-patch-07
             section 8.1) -- GET /access/principals/ used to return bare names, which made the
             prefix the only signal available here. Now it returns the flag directly, the same one
             assert_may_manage enforces, so this reads it like PrincipalRolesDialog already does. */
          <span className={styles.pills}>
            {principal.roles.map((role) => (
              <span
                key={role.role_name}
                className={`${styles.pill} ${isReserved(role) ? styles.pillReserved : ''}`}
              >
                {role.role_name}
              </span>
            ))}
          </span>
        )}
      </td>
      <td className={styles.actionCell}>
        <button className="button secondary" type="button" onClick={onManage}>
          Manage roles
        </button>
      </td>
    </tr>
  );
}
