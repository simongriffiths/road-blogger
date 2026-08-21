// Types for the ROAD identity, roles and permissions model (spec-patch-06 section 4).
//
// FRAMEWORK SURFACE. Nothing in src/admin/ may name an application concept -- no `events.*`, no
// `series.*`, no `calendar_admin`. Every screen renders whatever the server returns, which is what
// makes this directory a copy away from road-kit (ui-authorisation-design-v1.md section 2.3).

export type PrincipalStatus = 'ACTIVE' | 'SUSPENDED' | 'RETIRED';

export const PRINCIPAL_STATUSES: readonly PrincipalStatus[] = [
  'ACTIVE',
  'SUSPENDED',
  'RETIRED'
] as const;

export function isPrincipalStatus(value: unknown): value is PrincipalStatus {
  return typeof value === 'string' && (PRINCIPAL_STATUSES as readonly string[]).includes(value);
}

export interface Role {
  role_name: string;
  display_name: string | null;
  description: string | null;
  /** 'Y' for the framework's own road.* roles. A string, not a boolean -- the column is CHAR(1). */
  is_reserved: string;
  permissions: string[];
}

export interface RoleCollection {
  roles: Role[];
}

/** A role reference as returned inline on a principal row (GET /access/principals/). */
export interface PrincipalRole {
  role_name: string;
  /** 'Y' for the framework's own road.* roles. A string, not a boolean -- the column is CHAR(1). */
  is_reserved: string;
}

export interface Principal {
  principal_id: number;
  issuer: string;
  subject: string;
  email: string | null;
  display_name: string | null;
  status: string;
  created_at: string;
  roles: PrincipalRole[];
}

/** One role grant, as returned by GET /access/principals/:id/roles/. */
export interface RoleGrant {
  role_name: string;
  granted_at: string;
  granted_by: number | null;
}

export interface PrincipalRoles {
  principal_id: number;
  subject: string;
  status: string;
  roles: RoleGrant[];
}

export interface GrantResult {
  principal_id: number;
  role_name: string;
  /** False when the principal already held it -- idempotent, not an error. */
  granted: boolean;
  granted_by: number | null;
}

export interface RevokeResult {
  principal_id: number;
  role_name: string;
  revoked: boolean;
}

export interface PrincipalQuery {
  offset?: number;
  limit?: number;
  query?: string;
  status?: PrincipalStatus | '';
}

export interface DefineRoleRequest {
  role_name: string;
  display_name: string;
  description: string;
}

// The framework permissions this UI gates itself on. Named as constants rather than inlined so
// the backport has one place to look, and so a typo is a compile error at the definition rather
// than a silently-false permission check at every call site.
export const PERMISSION_ROLE_GRANT = 'road.role.grant';
export const PERMISSION_ROLE_REVOKE = 'road.role.revoke';
export const PERMISSION_ROLE_DEFINE = 'road.role.define';
export const PERMISSION_ROLE_COMPOSE = 'road.role.compose';

// Role composition (spec-patch-07 section 7).

export interface Permission {
  permission_name: string;
  description: string | null;
  /**
   * 'Y' when composition is framework- or application-owned and cannot be changed at runtime
   * (spec-patch-07 rule 6). A string, not a boolean -- the column is CHAR(1).
   */
  is_reserved: string;
  /** The roles that currently compose this permission. */
  roles: string[];
}

export interface PermissionCollection {
  permissions: Permission[];
}

export interface AttachResult {
  role_name: string;
  permission_name: string;
  /** False when the role already held it -- idempotent, not an error. */
  attached: boolean;
}

export interface DetachResult {
  role_name: string;
  permission_name: string;
  /** False when the role did not hold it -- idempotent, not an error. */
  detached: boolean;
}
