/**
 * The shape of GET /session/me/.
 *
 * Ported from road-cal's types/api.ts. One field differs and it is deliberate: `scope` is always
 * null here. Under the scaffold it was a stored configuration value the server could read back;
 * under Auth0 it is a per-token claim that ORDS does not expose to PL/SQL, so the server cannot
 * know it. See db/package_bodies/session_api.pkb.
 */
export interface SessionIdentity {
  principal: string;
  issuer: string;
  audience: string;
  scope: string | null;
  authenticated: string;
  current_user: string;
  db_user: string;

  principal_id: number;
  roles: string[];

  /**
   * The effective union across the principal's roles, already flattened by the server.
   *
   * A client gating on this needs no knowledge of roles at all, which is the point of the model.
   * **Never union `roles` yourself** — duplicating the composition rule in TypeScript is how the
   * two drift, and the drift would show up as the UI offering something the server refuses.
   */
  permissions: string[];
}
