import { useCallback, useEffect, useState } from 'react';

import { getRoles } from '../api';
import { isReserved, roleLabel, sortRoles } from '../permissions';
import { PERMISSION_ROLE_COMPOSE, PERMISSION_ROLE_DEFINE, type Role } from '../types';
import { useSession } from '../../hooks/useSession';
import { isApiError } from '../../types/api';
import { DefineRoleDialog } from './DefineRoleDialog';
import { RolePermissionsDialog } from './RolePermissionsDialog';
import styles from './Admin.module.css';

/**
 * The role catalogue: every role and the permissions it composes.
 *
 * Roles can be defined here, and (spec-patch-07) an unreserved role's permissions can be attached
 * and detached from its card -- composition is a data change now, not a release
 * (spec-patch-07 section 1).
 */
export function RolesPanel() {
  const { can } = useSession();

  const [roles, setRoles] = useState<Role[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [defining, setDefining] = useState(false);
  const [composing, setComposing] = useState<Role | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      setRoles(sortRoles(await getRoles()));
      setError(null);
    } catch (caught) {
      setError(isApiError(caught) ? caught.message : 'Could not load roles.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  const mayDefine = can(PERMISSION_ROLE_DEFINE);

  return (
    <div>
      <div className={styles.toolbar}>
        <span className={styles.spacer} />
        {mayDefine ? (
          <button className="button" type="button" onClick={() => setDefining(true)}>
            Define role
          </button>
        ) : null}
      </div>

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
      ) : roles.length === 0 ? (
        <p className={styles.empty}>No roles are defined.</p>
      ) : (
        <div className={styles.roleGrid}>
          {roles.map((role) => {
            // A reserved role's composition is framework-owned (spec-patch-07 section 7) --
            // hidden here rather than shown disabled, since the whole card renders read-only.
            const mayCompose = can(PERMISSION_ROLE_COMPOSE) && !isReserved(role);

            return (
              <article className={styles.roleCard} key={role.role_name}>
                <div className={styles.roleHead}>
                  <h3 className={styles.roleName}>{roleLabel(role)}</h3>
                  {isReserved(role) ? (
                    <span className={`${styles.pill} ${styles.pillReserved}`}>Reserved</span>
                  ) : null}
                </div>
                <span className={styles.mono}>{role.role_name}</span>
                {role.description !== null && role.description !== '' ? (
                  <p className={styles.roleDescription}>{role.description}</p>
                ) : null}
                {role.permissions.length === 0 ? (
                  <p className={styles.roleDescription}>No permissions attached.</p>
                ) : (
                  <span className={styles.pills}>
                    {role.permissions.map((permission) => (
                      <span key={permission} className={`${styles.pill} ${styles.pillPermission}`}>
                        {permission}
                      </span>
                    ))}
                  </span>
                )}
                {mayCompose ? (
                  <div className={styles.roleActions}>
                    <button
                      className="button secondary"
                      type="button"
                      onClick={() => setComposing(role)}
                    >
                      Edit permissions
                    </button>
                  </div>
                ) : null}
              </article>
            );
          })}
        </div>
      )}

      {defining ? (
        <DefineRoleDialog
          onClose={() => setDefining(false)}
          onDefined={() => {
            setDefining(false);
            void load();
          }}
        />
      ) : null}

      {composing !== null ? (
        <RolePermissionsDialog
          role={composing}
          onClose={() => setComposing(null)}
          onChanged={() => void load()}
        />
      ) : null}
    </div>
  );
}
