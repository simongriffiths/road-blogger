import { describe, expect, it } from 'vitest';

import {
  canCompose,
  canManageRole,
  composeBlockedReason,
  isReserved,
  manageBlockedReason,
  pageRange,
  principalLabel,
  roleLabel,
  sortPermissions,
  sortRoles,
  validateNewRoleName
} from './permissions';
import { buildPrincipalQuery } from './api';
import type { Permission, Principal, Role } from './types';

function role(overrides: Partial<Role> = {}): Role {
  return {
    role_name: 'clerk',
    display_name: 'Clerk',
    description: null,
    is_reserved: 'N',
    permissions: [],
    ...overrides
  };
}

function permission(overrides: Partial<Permission> = {}): Permission {
  return {
    permission_name: 'events.create',
    description: 'Create a single event',
    is_reserved: 'N',
    roles: [],
    ...overrides
  };
}

function principal(overrides: Partial<Principal> = {}): Principal {
  return {
    principal_id: 1,
    issuer: 'urn:road:test',
    subject: 'ABC123',
    email: null,
    display_name: null,
    status: 'ACTIVE',
    created_at: '2026-08-18T09:00:00+00:00',
    roles: [],
    ...overrides
  };
}

/** A permission oracle built from a held set, matching SessionContext's `can`. */
function holding(...permissions: string[]): (permission: string) => boolean {
  const held = new Set(permissions);
  return (permission: string) => held.has(permission);
}

describe('isReserved', () => {
  it('reads the server flag rather than inferring from the name', () => {
    expect(isReserved(role({ is_reserved: 'Y' }))).toBe(true);
    expect(isReserved(role({ is_reserved: 'N' }))).toBe(false);
  });

  // The prefix and the flag agree today. If a deployment ever makes them disagree, the flag is what
  // assert_may_manage enforces, so the flag is what the UI must follow.
  it('does not treat a road. prefix as reserved on its own', () => {
    expect(isReserved(role({ role_name: 'road.something', is_reserved: 'N' }))).toBe(false);
  });

  // events.purge (spec-patch-07 section 3.1's worked example): reserved, and does not start with
  // road. -- the case a prefix-based rule would get wrong. isReserved works on Permission too,
  // since both Role and Permission are shaped { is_reserved }.
  it('reads the flag on a permission the same way, prefix or not', () => {
    expect(isReserved(permission({ permission_name: 'events.purge', is_reserved: 'Y' }))).toBe(true);
    expect(isReserved(permission({ permission_name: 'events.list', is_reserved: 'N' }))).toBe(false);
  });
});

describe('roleLabel', () => {
  it('prefers display_name, which is data so it can be translated', () => {
    expect(roleLabel(role({ role_name: 'clerk', display_name: 'Clerc' }))).toBe('Clerc');
  });

  it('falls back to the identifier when no label was set', () => {
    expect(roleLabel(role({ role_name: 'clerk', display_name: null }))).toBe('clerk');
    expect(roleLabel(role({ role_name: 'clerk', display_name: '   ' }))).toBe('clerk');
  });
});

describe('principalLabel', () => {
  it('prefers display_name, then email, then the opaque subject', () => {
    expect(principalLabel(principal({ display_name: 'Ada', email: 'ada@example.test' })))
      .toBe('Ada');
    expect(principalLabel(principal({ display_name: null, email: 'ada@example.test' })))
      .toBe('ada@example.test');
    expect(principalLabel(principal({ display_name: null, email: null }))).toBe('ABC123');
  });

  it('never returns an empty label', () => {
    expect(principalLabel(principal({ display_name: '', email: '  ' }))).toBe('ABC123');
  });
});

describe('sortRoles', () => {
  it('puts application roles first and framework roles last', () => {
    const sorted = sortRoles([
      role({ role_name: 'road.user_admin', display_name: 'User admin', is_reserved: 'Y' }),
      role({ role_name: 'clerk', display_name: 'Clerk' }),
      role({ role_name: 'road.system_admin', display_name: 'System admin', is_reserved: 'Y' }),
      role({ role_name: 'auditor', display_name: 'Auditor' })
    ]);

    expect(sorted.map((r) => r.role_name)).toEqual([
      'auditor',
      'clerk',
      'road.system_admin',
      'road.user_admin'
    ]);
  });

  it('does not mutate its argument', () => {
    const input = [role({ role_name: 'b' }), role({ role_name: 'a' })];
    sortRoles(input);
    expect(input.map((r) => r.role_name)).toEqual(['b', 'a']);
  });
});

describe('sortPermissions', () => {
  it('puts composable permissions first and reserved permissions last', () => {
    const sorted = sortPermissions([
      permission({ permission_name: 'road.role.compose', is_reserved: 'Y' }),
      permission({ permission_name: 'events.create', is_reserved: 'N' }),
      permission({ permission_name: 'events.purge', is_reserved: 'Y' }),
      permission({ permission_name: 'events.cancel', is_reserved: 'N' })
    ]);

    expect(sorted.map((p) => p.permission_name)).toEqual([
      'events.cancel',
      'events.create',
      'events.purge',
      'road.role.compose'
    ]);
  });

  it('does not mutate its argument', () => {
    const input = [
      permission({ permission_name: 'b' }),
      permission({ permission_name: 'a' })
    ];
    sortPermissions(input);
    expect(input.map((p) => p.permission_name)).toEqual(['b', 'a']);
  });
});

// These mirror road_admin_api.assert_may_compose. If the server rule changes, these are what
// should fail first.
describe('canCompose', () => {
  it('allows an unreserved permission on an unreserved role, with road.role.compose', () => {
    expect(canCompose(role(), permission(), holding('road.role.compose'))).toBe(true);
  });

  it('refuses without road.role.compose', () => {
    expect(canCompose(role(), permission(), holding())).toBe(false);
  });

  // events.purge is the worked example (spec-patch-07 section 3.1): reserved, and does not start
  // with road. -- a rule derived from the name would let this through.
  it('refuses a reserved permission even with road.role.compose', () => {
    const reserved = permission({ permission_name: 'events.purge', is_reserved: 'Y' });
    expect(canCompose(role(), reserved, holding('road.role.compose'))).toBe(false);
  });

  it('refuses a reserved role even with road.role.compose', () => {
    const reservedRole = role({ role_name: 'road.user_admin', is_reserved: 'Y' });
    expect(canCompose(reservedRole, permission(), holding('road.role.compose'))).toBe(false);
  });
});

describe('composeBlockedReason', () => {
  it('returns null when the row is interactive', () => {
    expect(composeBlockedReason(role(), permission(), holding('road.role.compose'))).toBeNull();
  });

  it('names a reserved permission specifically', () => {
    const reserved = permission({ is_reserved: 'Y' });
    expect(composeBlockedReason(role(), reserved, holding('road.role.compose'))).toBe(
      'This permission is reserved and can only be composed by a deploy.'
    );
  });

  it('names a reserved role specifically', () => {
    const reservedRole = role({ is_reserved: 'Y' });
    expect(composeBlockedReason(reservedRole, permission(), holding('road.role.compose'))).toBe(
      "This role's composition is framework-owned."
    );
  });

  it('falls back to the missing-permission reason', () => {
    expect(composeBlockedReason(role(), permission(), holding())).toBe(
      'You do not hold the permission to compose roles.'
    );
  });
});

// These mirror road_admin_api.assert_may_manage. If the server rule changes, these are what should
// fail first.
describe('canManageRole', () => {
  it('allows an ordinary role with only the base permission', () => {
    expect(canManageRole(role(), holding('road.role.grant'), 'grant')).toBe(true);
    expect(canManageRole(role(), holding('road.role.revoke'), 'revoke')).toBe(true);
  });

  it('refuses a reserved role without road.role.define', () => {
    const reserved = role({ is_reserved: 'Y' });
    expect(canManageRole(reserved, holding('road.role.grant'), 'grant')).toBe(false);
    expect(canManageRole(reserved, holding('road.role.revoke'), 'revoke')).toBe(false);
  });

  it('allows a reserved role with road.role.define', () => {
    const reserved = role({ is_reserved: 'Y' });
    expect(canManageRole(reserved, holding('road.role.grant', 'road.role.define'), 'grant'))
      .toBe(true);
  });

  // The two-tier split: grant and revoke are separate permissions, so holding one must not imply
  // the other.
  it('does not let grant stand in for revoke', () => {
    expect(canManageRole(role(), holding('road.role.grant'), 'revoke')).toBe(false);
  });

  it('refuses everything when nothing is held', () => {
    expect(canManageRole(role(), holding(), 'grant')).toBe(false);
    expect(canManageRole(role({ is_reserved: 'Y' }), holding(), 'revoke')).toBe(false);
  });
});

describe('manageBlockedReason', () => {
  it('returns null when the row is interactive', () => {
    expect(manageBlockedReason(role(), holding('road.role.grant'), 'grant')).toBeNull();
  });

  it('names the reserved-role rule specifically', () => {
    const reason = manageBlockedReason(
      role({ is_reserved: 'Y' }),
      holding('road.role.grant'),
      'grant'
    );
    expect(reason).toBe('Only a system administrator can change reserved roles.');
  });

  it('distinguishes a missing grant from a missing revoke', () => {
    expect(manageBlockedReason(role(), holding(), 'grant'))
      .toBe('You do not hold the permission to grant roles.');
    expect(manageBlockedReason(role(), holding(), 'revoke'))
      .toBe('You do not hold the permission to revoke roles.');
  });
});

describe('validateNewRoleName', () => {
  it('accepts an ordinary name', () => {
    expect(validateNewRoleName('clerk')).toBeNull();
  });

  it('rejects the framework namespace in any case', () => {
    expect(validateNewRoleName('road.admin')).not.toBeNull();
    expect(validateNewRoleName('ROAD.admin')).not.toBeNull();
    expect(validateNewRoleName('  Road.Admin  ')).not.toBeNull();
  });

  it('rejects empty and over-long names', () => {
    expect(validateNewRoleName('')).not.toBeNull();
    expect(validateNewRoleName('   ')).not.toBeNull();
    expect(validateNewRoleName('x'.repeat(65))).not.toBeNull();
    expect(validateNewRoleName('x'.repeat(64))).toBeNull();
  });

  // "roadworks" starts with "road" but not with the reserved "road." namespace.
  it('does not reject a name that merely begins with the letters road', () => {
    expect(validateNewRoleName('roadworks')).toBeNull();
  });
});

describe('pageRange', () => {
  it('describes the current page, since there is no total to count against', () => {
    expect(pageRange(0, 25)).toBe('1–25');
    expect(pageRange(25, 25)).toBe('26–50');
    expect(pageRange(50, 3)).toBe('51–53');
  });

  it('says none for an empty page', () => {
    expect(pageRange(0, 0)).toBe('none');
  });
});

// The parameter name is the assertion that matters here: ORDS reserves `q` globally, so sending it
// would produce a platform-level 400 that looks like a server fault.
describe('buildPrincipalQuery', () => {
  it('sends the free-text term as `query`, never as `q`', () => {
    const qs = buildPrincipalQuery({ query: 'ada' });
    expect(qs).toContain('query=ada');
    expect(qs).not.toMatch(/[?&]q=/);
  });

  it('omits empty values rather than sending them blank', () => {
    expect(buildPrincipalQuery({ query: '   ', status: '' })).toBe('');
    expect(buildPrincipalQuery({})).toBe('');
  });

  it('keeps offset zero, which is meaningful', () => {
    expect(buildPrincipalQuery({ offset: 0, limit: 25 })).toBe('?offset=0&limit=25');
  });

  it('encodes a term containing URL metacharacters', () => {
    expect(buildPrincipalQuery({ query: 'a&b=c' })).toBe('?query=a%26b%3Dc');
  });

  it('trims the term', () => {
    expect(buildPrincipalQuery({ query: '  ada  ' })).toBe('?query=ada');
  });
});
