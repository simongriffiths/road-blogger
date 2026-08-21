import { useContext } from 'react';

import { AuthContext, type AuthContextValue } from '../context/AuthContext';

/**
 * Access authentication state.
 *
 * Throws outside an AuthProvider rather than returning a permissive default. A component that
 * silently believes it is authenticated because its provider is missing is exactly the bug this
 * layer exists to prevent.
 */
export function useAuth(): AuthContextValue {
  const value = useContext(AuthContext);

  if (value === null) {
    throw new Error('useAuth must be used within an AuthProvider');
  }

  return value;
}
