/**
 * The role administration endpoints.
 *
 * PATHS DIFFER FROM road-cal. Its module is at /api/v1/admin/; ROAD Blogger's is at /access/,
 * because /admin/ was already taken by the GDPR and reporting endpoints. That is not cosmetic:
 * overlapping ORDS privilege patterns would make it ambiguous which gate applies to which address,
 * and /access/ keeps road.admin.rw and blog.api disjoint. See build-plan-01 phase 4.
 */
import { apiRequest } from '../api/client';
import type { OrdsCollection } from '../types/api';
import type {
  AttachResult,
  DefineRoleRequest,
  DetachResult,
  GrantResult,
  Permission,
  PermissionCollection,
  Principal,
  PrincipalQuery,
  PrincipalRoles,
  RevokeResult,
  Role,
  RoleCollection
} from './types';

// The calls behind the administration screens. The only importer of client.ts in this module
// (conventions section 6.5).

/**
 * Builds the principal-list query string.
 *
 * The free-text parameter is `query`, NOT `q`. ORDS reserves `q` globally for its AutoREST JSON
 * filter syntax and answers any non-JSON value with a platform-level 400 -- the same collision the
 * events search endpoint hit and documented first. Renaming it back would break the endpoint in a
 * way that looks like a server fault.
 *
 * Empty values are omitted rather than sent blank, so `?query=` never reaches the server and gets
 * treated as a search for the empty string.
 */
export function buildPrincipalQuery(params: PrincipalQuery): string {
  const search = new URLSearchParams();

  if (typeof params.offset === 'number') {
    search.set('offset', String(params.offset));
  }
  if (typeof params.limit === 'number') {
    search.set('limit', String(params.limit));
  }
  if (params.query !== undefined && params.query.trim() !== '') {
    search.set('query', params.query.trim());
  }
  if (params.status !== undefined && params.status !== '') {
    search.set('status', params.status);
  }

  const qs = search.toString();
  return qs === '' ? '' : `?${qs}`;
}

export async function getPrincipals(
  params: PrincipalQuery = {}
): Promise<OrdsCollection<Principal>> {
  return apiRequest(`/access/principals/${buildPrincipalQuery(params)}`);
}

export async function getRoles(): Promise<Role[]> {
  const response = await apiRequest<RoleCollection>('/access/roles/');
  return response.roles;
}

export async function getPrincipalRoles(principalId: number): Promise<PrincipalRoles> {
  return apiRequest(`/access/principals/${principalId}/roles/`);
}

export async function grantRole(principalId: number, roleName: string): Promise<GrantResult> {
  // granted_by is deliberately not sent. The server takes it from the session and ignores the
  // body -- a caller who could nominate it could forge the record of who authorised an escalation.
  return apiRequest(`/access/principals/${principalId}/roles/`, {
    method: 'POST',
    body: JSON.stringify({ role_name: roleName })
  });
}

export async function revokeRole(principalId: number, roleName: string): Promise<RevokeResult> {
  return apiRequest(
    `/access/principals/${principalId}/roles/${encodeURIComponent(roleName)}/`,
    { method: 'DELETE' }
  );
}

export async function defineRole(request: DefineRoleRequest): Promise<Role> {
  return apiRequest('/access/roles/', {
    method: 'POST',
    body: JSON.stringify(request)
  });
}

export async function getPermissions(): Promise<Permission[]> {
  const response = await apiRequest<PermissionCollection>('/access/permissions/');
  return response.permissions;
}

export async function attachPermission(
  roleName: string,
  permissionName: string
): Promise<AttachResult> {
  // attached_by is deliberately not sent -- the server takes it from the session, same reason
  // grantRole above does not send granted_by.
  return apiRequest(`/access/roles/${encodeURIComponent(roleName)}/permissions/`, {
    method: 'POST',
    body: JSON.stringify({ permission_name: permissionName })
  });
}

export async function detachPermission(
  roleName: string,
  permissionName: string
): Promise<DetachResult> {
  return apiRequest(
    `/access/roles/${encodeURIComponent(roleName)}/permissions/${encodeURIComponent(permissionName)}/`,
    { method: 'DELETE' }
  );
}
