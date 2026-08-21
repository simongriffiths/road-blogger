import { PERMISSION_ROLE_COMPOSE, type Permission, type Principal, type Role } from './types';

// Pure helpers, kept out of the components so they can be tested without rendering anything.
// Nothing here knows a role name or a permission name -- they are all arguments.

/**
 * True for anything the server marks reserved -- the framework's own `road.*` roles, and any
 * permission (`Role` or `Permission`, both shaped `{ is_reserved }`) whose composition is
 * framework- or application-owned (spec-patch-07 rule 6).
 *
 * Reads `is_reserved` rather than testing a name. The flag is the server's answer; a prefix is a
 * convention the flag happens to follow today -- events.purge is reserved and does not start with
 * road. (spec-patch-07 section 3.1) -- and a screen that inferred it from the string would
 * disagree with the server the moment they diverged.
 */
export function isReserved(item: { is_reserved: string }): boolean {
  return item.is_reserved === 'Y';
}

/**
 * The label to show for a role: its display_name where the deployer set one, otherwise the
 * identifier.
 *
 * display_name is data precisely so a bilingual deployment can render `clerk` as Clerk or Clerc
 * without either string appearing in code (patch section 4.4). Falling back to role_name means a
 * role defined without a label still renders as something a human can act on.
 */
export function roleLabel(role: Role): string {
  const trimmed = role.display_name?.trim();
  return trimmed !== undefined && trimmed !== '' ? trimmed : role.role_name;
}

/**
 * The label to show for a principal.
 *
 * display_name first, then email, then subject. Subject is opaque by design (patch section 4.2) so
 * it is the last resort, but it is always present -- there is no state in which a principal has no
 * label at all.
 */
export function principalLabel(principal: Principal): string {
  const name = principal.display_name?.trim();
  if (name !== undefined && name !== '') {
    return name;
  }
  const email = principal.email?.trim();
  if (email !== undefined && email !== '') {
    return email;
  }
  return principal.subject;
}

/**
 * Application roles first, framework roles last, each block alphabetical by label.
 *
 * An administrator is nearly always looking for one of their own roles; the four `road.*` roles are
 * fixed furniture that would otherwise sort into the middle of the list by name.
 */
export function sortRoles(roles: Role[]): Role[] {
  return [...roles].sort((a, b) => {
    const reservedDiff = Number(isReserved(a)) - Number(isReserved(b));
    if (reservedDiff !== 0) {
      return reservedDiff;
    }
    return roleLabel(a).localeCompare(roleLabel(b));
  });
}

/**
 * Composable permissions first, reserved (locked) permissions last, each block alphabetical.
 *
 * Mirrors sortRoles's reasoning exactly: an administrator opening the dialog is looking for
 * something they can act on, and the framework's fixed, always-disabled rows are furniture that
 * would otherwise sort into the middle of the list by name.
 */
export function sortPermissions(permissions: Permission[]): Permission[] {
  return [...permissions].sort((a, b) => {
    const reservedDiff = Number(isReserved(a)) - Number(isReserved(b));
    if (reservedDiff !== 0) {
      return reservedDiff;
    }
    return a.permission_name.localeCompare(b.permission_name);
  });
}

/**
 * Whether the signed-in principal may attach or detach this permission on this role.
 *
 * Mirrors `road_admin_api.assert_may_compose`: road.role.compose is required, and BOTH the
 * permission and the role must be unreserved -- composing the framework's own authority stays
 * deploy-time only, enforced in the database by road_reserved_composition (spec-patch-07
 * section 5, section 7).
 */
export function canCompose(
  role: Role,
  permission: Permission,
  held: (permission: string) => boolean
): boolean {
  if (!held(PERMISSION_ROLE_COMPOSE)) {
    return false;
  }
  return !isReserved(role) && !isReserved(permission);
}

/**
 * The reason a permission row in the composition dialog is not interactive, for the row's title
 * attribute. Returns null when it is interactive -- see manageBlockedReason's rationale below for
 * why a disabled control always carries a stated reason.
 */
export function composeBlockedReason(
  role: Role,
  permission: Permission,
  held: (permission: string) => boolean
): string | null {
  if (canCompose(role, permission, held)) {
    return null;
  }
  if (isReserved(permission)) {
    return 'This permission is reserved and can only be composed by a deploy.';
  }
  if (isReserved(role)) {
    return "This role's composition is framework-owned.";
  }
  return 'You do not hold the permission to compose roles.';
}

/**
 * Whether the signed-in principal may toggle this role on someone.
 *
 * Mirrors `road_admin_api.assert_may_manage` exactly: an ordinary role needs road.role.grant (or
 * road.role.revoke to remove it), and a reserved role additionally needs road.role.define. Mirrors
 * is the operative word -- the server check is the control, this only decides whether to render the
 * row as interactive.
 */
export function canManageRole(
  role: Role,
  held: (permission: string) => boolean,
  action: 'grant' | 'revoke'
): boolean {
  const base = action === 'grant' ? 'road.role.grant' : 'road.role.revoke';
  if (!held(base)) {
    return false;
  }
  return isReserved(role) ? held('road.role.define') : true;
}

/**
 * The reason a role row is not interactive, for the row's title attribute.
 *
 * Returns null when it is interactive. A control that is grey for no stated reason is a support
 * ticket, so every disabled state here has a sentence attached.
 */
export function manageBlockedReason(
  role: Role,
  held: (permission: string) => boolean,
  action: 'grant' | 'revoke'
): string | null {
  if (canManageRole(role, held, action)) {
    return null;
  }
  if (isReserved(role) && !held('road.role.define')) {
    return 'Only a system administrator can change reserved roles.';
  }
  return action === 'grant'
    ? 'You do not hold the permission to grant roles.'
    : 'You do not hold the permission to revoke roles.';
}

/**
 * Client-side rejection of the reserved namespace, ahead of the server's own refusal.
 *
 * The server refuses it too (patch rule 5) and that refusal is the control. This is the convenience
 * layer catching it a round-trip earlier, using wording close to the server's so the two do not
 * read as different rules.
 */
export function validateNewRoleName(roleName: string): string | null {
  const trimmed = roleName.trim();

  if (trimmed === '') {
    return 'A role name is required.';
  }
  if (trimmed.toLowerCase().startsWith('road.')) {
    return 'The road. namespace is reserved for the framework.';
  }
  if (trimmed.length > 64) {
    return 'A role name may be at most 64 characters.';
  }
  return null;
}

/**
 * The human range readout for an offset-based pager ("1-25").
 *
 * There is no total to count against -- the endpoint deliberately returns none, because a total is
 * a second full scan for a number nothing needs -- so this describes the current page only.
 */
export function pageRange(offset: number, count: number): string {
  if (count === 0) {
    return 'none';
  }
  return `${offset + 1}–${offset + count}`;
}
