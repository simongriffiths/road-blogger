import { useContext } from 'react';

import { SessionContext, type SessionContextValue } from '../context/SessionContext';

/**
 * Access the signed-in principal's identity, roles and effective permissions.
 *
 * Throws outside a SessionProvider rather than returning a permissive default: a component that
 * silently gets `can() === true` because its provider is missing is exactly the bug this model
 * exists to prevent.
 */
export function useSession(): SessionContextValue {
  const value = useContext(SessionContext);

  if (value === null) {
    throw new Error('useSession must be used within a SessionProvider');
  }

  return value;
}
