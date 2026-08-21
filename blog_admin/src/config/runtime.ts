/**
 * The React Router basename, shared so the router, the Auth0 callback address and the 401 redirect
 * in api/client.ts cannot drift apart. Mirrors Vite's `base` (minus its trailing slash), which is
 * built from the same two variables in vite.config.ts.
 *
 * Ported from road-cal's config/runtime.ts, where the same three consumers exist.
 */
export const ROUTER_BASENAME =
  `/ords/${import.meta.env.VITE_UI_BASE_PATH}/ui/${import.meta.env.VITE_APP_NAME}`;

export function getOrdsRootUrl(): string {
  const configuredUrl = import.meta.env.VITE_ORDS_ROOT_URL;

  if (configuredUrl.includes('<host>')) {
    return configuredUrl.replace('https://<host>', window.location.origin);
  }

  if (configuredUrl.startsWith('/')) {
    return `${window.location.origin}${configuredUrl}`;
  }

  return configuredUrl;
}
