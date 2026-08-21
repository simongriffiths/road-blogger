import { useCallback, useEffect, useState } from 'react';

import { getPrincipalRoles, getRoles, grantRole, revokeRole } from '../api';
import { canManageRole, isReserved, manageBlockedReason, principalLabel, roleLabel, sortRoles } from '../permissions';
import type { Principal, Role } from '../types';
import { Dialog } from '../../components/common/Dialog';
import { useSession } from '../../hooks/useSession';
import { isApiError } from '../../types/api';
import styles from './Admin.module.css';

interface PrincipalRolesDialogProps {
  principal: Principal;
  onClose: () => void;
  onChanged: () => void;
}

/**
 * Grant and revoke roles on one principal.
 *
 * Grants apply immediately, one call per toggle, rather than through a staged form with a Save
 * button. The API is already idempotent per role, a staged form would have to reconcile a partial
 * failure across several calls, and there is no atomic multi-grant endpoint that would make the
 * batch honest (ui-authorisation-design-v1.md section 6.3).
 */
export function PrincipalRolesDialog({
  principal,
  onClose,
  onChanged
}: PrincipalRolesDialogProps) {
  const { can, identity, refresh } = useSession();

  const [roles, setRoles] = useState<Role[]>([]);
  const [held, setHeld] = useState<Set<string>>(new Set());
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [rowErrors, setRowErrors] = useState<Record<string, string>>({});
  const [busyRole, setBusyRole] = useState<string | null>(null);

  const isSelf = identity?.principal_id === principal.principal_id;

  const load = useCallback(async () => {
    setLoading(true);
    try {
      // Both in parallel: the catalogue and this principal's grants are independent reads, and
      // sequencing them would double the time the dialog spends empty.
      const [catalogue, grants] = await Promise.all([
        getRoles(),
        getPrincipalRoles(principal.principal_id)
      ]);
      setRoles(sortRoles(catalogue));
      setHeld(new Set(grants.roles.map((g) => g.role_name)));
      setError(null);
    } catch (caught) {
      setError(isApiError(caught) ? caught.message : 'Could not load roles.');
    } finally {
      setLoading(false);
    }
  }, [principal.principal_id]);

  useEffect(() => {
    void load();
  }, [load]);

  async function toggle(role: Role, next: boolean) {
    const roleName = role.role_name;

    // Revoking your own ability to reach this screen is permitted -- the server allows it and
    // blocking it here would be inventing a rule the model does not have -- but it is confirmed,
    // because the consequence is immediate and not obviously reversible by the person causing it.
    if (isSelf && !next && (roleName === 'road.system_admin' || role.permissions.includes('road.role.grant'))) {
      const confirmed = window.confirm(
        `Removing ${roleLabel(role)} from your own account may end your access to this screen. Continue?`
      );
      if (!confirmed) {
        return;
      }
    }

    // Optimistic: a permission toggle that lags a round-trip feels broken, and the revert path has
    // to exist for the two specific refusals below regardless.
    setHeld((current) => {
      const updated = new Set(current);
      if (next) {
        updated.add(roleName);
      } else {
        updated.delete(roleName);
      }
      return updated;
    });
    setRowErrors((current) => {
      const { [roleName]: _removed, ...rest } = current;
      return rest;
    });
    setBusyRole(roleName);

    try {
      if (next) {
        await grantRole(principal.principal_id, roleName);
      } else {
        await revokeRole(principal.principal_id, roleName);
      }
      onChanged();
      if (isSelf) {
        // The one case where a stale permission cache is immediately visible to the person who
        // caused it (ui-authorisation-design-v1.md section 4, question 4).
        await refresh();
      }
    } catch (caught) {
      setHeld((current) => {
        const reverted = new Set(current);
        if (next) {
          reverted.delete(roleName);
        } else {
          reverted.add(roleName);
        }
        return reverted;
      });
      setRowErrors((current) => ({ ...current, [roleName]: describeFailure(caught) }));
    } finally {
      setBusyRole(null);
    }
  }

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open) onClose();
      }}
      width="32rem"
      title={`Roles for ${principalLabel(principal)}`}
      preventDismiss={busyRole !== null}
    >
      <h3 className={styles.dialogHeading}>{principalLabel(principal)}</h3>
      <p className={`${styles.mono} ${styles.dialogSub}`}>
        {/* principal_id is shown because it is the identifier every API call and audit row uses,
            and an administrator reading a log needs to be able to match one to the other. */}
        {principal.subject} · principal {principal.principal_id}
      </p>

      {error !== null ? (
        <p className="notice notice--error">
          {error}{' '}
          <button className="button ghost" type="button" onClick={() => void load()}>
            Retry
          </button>
        </p>
      ) : null}

      {loading ? (
        <p className={styles.empty}>Loading roles…</p>
      ) : (
        <div className={styles.grantList}>
          {roles.map((role) => {
            const checked = held.has(role.role_name);
            const action = checked ? 'revoke' : 'grant';
            const allowed = canManageRole(role, can, action);
            const blockedReason = manageBlockedReason(role, can, action);
            const busy = busyRole === role.role_name;

            return (
              <div
                key={role.role_name}
                className={[
                  styles.grantRow,
                  busy ? styles.grantRowBusy : '',
                  allowed ? '' : styles.grantRowBlocked
                ]
                  .filter(Boolean)
                  .join(' ')}
                title={blockedReason ?? undefined}
              >
                <input
                  id={`role-${role.role_name}`}
                  type="checkbox"
                  checked={checked}
                  disabled={!allowed || busy}
                  onChange={(e) => void toggle(role, e.target.checked)}
                />
                <span className={styles.grantBody}>
                  <label
                    className={`${styles.grantLabel} ${allowed ? '' : styles.grantLabelBlocked}`}
                    htmlFor={`role-${role.role_name}`}
                  >
                    {roleLabel(role)}
                    {isReserved(role) ? (
                      <>
                        {' '}
                        <span className={`${styles.pill} ${styles.pillReserved}`}>Reserved</span>
                      </>
                    ) : null}
                  </label>
                  <span className={styles.mono}>{role.role_name}</span>
                  {/* The permissions a grant confers, at the moment of granting. The consequence
                      of the action should not be a screen away from the action. */}
                  {role.permissions.length === 0 ? (
                    <span className="muted">No permissions attached</span>
                  ) : (
                    <span className={styles.pills}>
                      {role.permissions.map((permission) => (
                        <span
                          key={permission}
                          className={`${styles.pill} ${styles.pillPermission}`}
                        >
                          {permission}
                        </span>
                      ))}
                    </span>
                  )}
                  {rowErrors[role.role_name] !== undefined ? (
                    <p className={styles.rowError}>{rowErrors[role.role_name]}</p>
                  ) : null}
                </span>
              </div>
            );
          })}
        </div>
      )}
    </Dialog>
  );
}

/**
 * Turns a failed grant or revoke into a sentence about this model rather than about HTTP.
 *
 * The two refusals the server makes deliberately each get their own wording. A generic "request
 * failed" would leave an administrator unable to tell "you may not do this" from "this would lock
 * everyone out", which are different problems with different fixes.
 */
function describeFailure(caught: unknown): string {
  if (!isApiError(caught)) {
    return 'The change could not be applied.';
  }

  if (caught.status === 403) {
    return 'Only a system administrator can change reserved roles.';
  }

  // The last-system_admin refusal arrives as a 400 with the server's own explanation, which is
  // more specific than anything worth writing here.
  return caught.message;
}
