/// <reference types="vite/client" />

// Typed so a missing or misspelled variable is a build error rather than `undefined` reaching
// Auth0 at run time, where it surfaces as a generic 401 from ORDS with nothing pointing at the
// cause.
interface ImportMetaEnv {
  readonly VITE_APP_NAME: string;
  readonly VITE_UI_BASE_PATH: string;
  readonly VITE_ORDS_ROOT_URL: string;
  readonly VITE_AUTH0_DOMAIN: string;
  readonly VITE_AUTH0_CLIENT_ID: string;
  readonly VITE_AUTH0_AUDIENCE: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
