import { useCallback, useEffect, useState } from 'react';

import { attachPermission, detachPermission, getPermissions } from '../api';
import { canCompose, composeBlockedReason, isReserved, sortPermissions } from '../permissions';
import type { Permission, Role } from '../types';
import { Dialog } from '../../components/common/Dialog';
import { useSession } from '../../hooks/useSession';
import { isApiError } from '../../types/api';
import styles from './Admin.module.css';

interface RolePermissionsDialogProps {
  role: Role;
  onClose: () => void;
  onChanged: () => void;
}

/**
 * Attach and detach permissions on one role (spec-patch-07 section 8).
 *
 * One call per toggle, applied immediately -- same reasoning as PrincipalRolesDialog: the API is
 * already idempotent per permission, and there is no atomic multi-attach endpoint that would make
 * a staged form honest.
 *
 * A single fetch, unlike PrincipalRolesDialog's two: get_permissions already returns, for every
 * permission, the roles that currently compose it -- so "does this role hold this permission" is a
 * membership test against that response rather than a second request.
 */
export function RolePermissionsDialog({ role, onClose, onChanged }: RolePermissionsDialogProps) {
  const { can } = useSession();

  const [permissions, setPermissions] = useState<Permission[]>([]);
  const [held, setHeld] = useState<Set<string>>(new Set());
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [rowErrors, setRowErrors] = useState<Record<string, string>>({});
  const [busyPermission, setBusyPermission] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const catalogue = sortPermissions(await getPermissions());
      setPermissions(catalogue);
      setHeld(
        new Set(
          catalogue.filter((p) => p.roles.includes(role.role_name)).map((p) => p.permission_name)
        )
      );
      setError(null);
    } catch (caught) {
      setError(isApiError(caught) ? caught.message : 'Could not load permissions.');
    } finally {
      setLoading(false);
    }
  }, [role.role_name]);

  useEffect(() => {
    void load();
  }, [load]);

  async function toggle(permission: Permission, next: boolean) {
    const permissionName = permission.permission_name;

    // Optimistic: a permission toggle that lags a round-trip feels broken, and the revert path has
    // to exist for the refusals below regardless.
    setHeld((current) => {
      const updated = new Set(current);
      if (next) {
        updated.add(permissionName);
      } else {
        updated.delete(permissionName);
      }
      return updated;
    });
    setRowErrors((current) => {
      const { [permissionName]: _removed, ...rest } = current;
      return rest;
    });
    setBusyPermission(permissionName);

    try {
      if (next) {
        await attachPermission(role.role_name, permissionName);
      } else {
        await detachPermission(role.role_name, permissionName);
      }
      onChanged();
    } catch (caught) {
      setHeld((current) => {
        const reverted = new Set(current);
        if (next) {
          reverted.delete(permissionName);
        } else {
          reverted.add(permissionName);
        }
        return reverted;
      });
      setRowErrors((current) => ({ ...current, [permissionName]: describeFailure(caught) }));
    } finally {
      setBusyPermission(null);
    }
  }

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open) onClose();
      }}
      width="32rem"
      title={`Permissions for ${role.role_name}`}
      preventDismiss={busyPermission !== null}
    >
      <h3 className={styles.dialogHeading}>{role.role_name}</h3>

      {error !== null ? (
        <p className="notice notice--error">
          {error}{' '}
          <button className="button ghost" type="button" onClick={() => void load()}>
            Retry
          </button>
        </p>
      ) : null}

      {loading ? (
        <p className={styles.empty}>Loading permissions…</p>
      ) : (
        <div className={styles.grantList}>
          {permissions.map((permission) => {
            const checked = held.has(permission.permission_name);
            const allowed = canCompose(role, permission, can);
            const blockedReason = composeBlockedReason(role, permission, can);
            const busy = busyPermission === permission.permission_name;

            return (
              <div
                key={permission.permission_name}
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
                  id={`permission-${permission.permission_name}`}
                  type="checkbox"
                  checked={checked}
                  disabled={!allowed || busy}
                  onChange={(e) => void toggle(permission, e.target.checked)}
                />
                <span className={styles.grantBody}>
                  <label
                    className={`${styles.grantLabel} ${allowed ? '' : styles.grantLabelBlocked}`}
                    htmlFor={`permission-${permission.permission_name}`}
                  >
                    <span className={styles.mono}>{permission.permission_name}</span>
                    {isReserved(permission) ? (
                      <>
                        {' '}
                        <span className={`${styles.pill} ${styles.pillReserved}`}>Reserved</span>
                      </>
                    ) : null}
                  </label>
                  {permission.description !== null && permission.description !== '' ? (
                    <span className="muted">{permission.description}</span>
                  ) : null}
                  {rowErrors[permission.permission_name] !== undefined ? (
                    <p className={styles.rowError}>{rowErrors[permission.permission_name]}</p>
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
 * Turns a failed attach or detach into a sentence about this model rather than about HTTP.
 *
 * Reserved rows are disabled in the UI, so a 403 reaching this function almost always means the
 * catalogue changed underneath an open dialog (a race, not a click) -- worth naming specifically
 * rather than a generic failure.
 */
function describeFailure(caught: unknown): string {
  if (!isApiError(caught)) {
    return 'The change could not be applied.';
  }

  if (caught.status === 403) {
    return 'This permission cannot be composed at runtime.';
  }

  return caught.message;
}
