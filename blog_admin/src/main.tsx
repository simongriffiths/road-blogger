import React from 'react';
import ReactDOM from 'react-dom/client';
import { createBrowserRouter, RouterProvider } from 'react-router-dom';
import { Auth0Provider } from '@auth0/auth0-react';

import { App } from './App';
import { AuthProvider } from './context/AuthContext';
import { SessionProvider } from './context/SessionContext';
import { RequireAuth } from './components/RequireAuth';
import { LoginPage } from './pages/LoginPage';
import { CallbackPage } from './pages/CallbackPage';
import { RequirePermission } from './components/RequirePermission';
import { AdminPage } from './admin/components/AdminPage';
import { PrincipalsPanel } from './admin/components/PrincipalsPanel';
import { RolesPanel } from './admin/components/RolesPanel';
import { auth0Config } from './config/auth0';
import { ROUTER_BASENAME } from './config/runtime';
import { setTokenProvider } from './api/client';
import { useAuth } from './hooks/useAuth';
import './styles.css';

/**
 * Bridges the React auth context to the plain-function API client.
 *
 * api/client.ts is not a component and cannot call a hook, but it needs a token for every request.
 * This registers the getter once, inside the provider tree, so the client stays a plain module and
 * knows nothing about React or about Auth0.
 */
function TokenBridge({ children }: { children: React.ReactNode }) {
  const { getToken } = useAuth();

  // Registered DURING RENDER, deliberately, not in an effect.
  //
  // React runs child effects BEFORE parent effects. With this in a useEffect, SessionProvider --
  // a child -- fired its /session/me/ request before this parent had registered the getter, so the
  // request went out with no Authorization header, came back 401, and the client's 401 handler
  // reloaded the page. Which remounted everything and did it again: a refresh loop, observed
  // 2026-08-21.
  //
  // Render runs parent-before-child, so doing it here guarantees the getter exists before any
  // child can render, let alone fetch. Assigning a module variable during render is a side effect,
  // but an idempotent one with no state and no subscription -- and correctness here depends on
  // ordering that effects invert.
  setTokenProvider(getToken);

  return <>{children}</>;
}

const router = createBrowserRouter(
  [
    { path: '/login', element: <LoginPage /> },
    { path: '/callback', element: <CallbackPage /> },
    {
      // Everything else needs a signed-in person. RequireAuth renders an Outlet, so App and its
      // pages sit underneath it.
      element: <RequireAuth />,
      children: [
        {
          // Administration sits behind a SECOND guard, asking a different question. RequireAuth
          // asks "is anyone signed in"; RequirePermission asks "may this principal". Collapsing
          // them would bounce an authorised person to the sign-in page for a problem that signing
          // in again cannot fix.
          //
          // road.role.grant, not road.admin.rw: the latter is the Auth0 scope that gets the request
          // past ORDS, the former is the database permission the endpoints actually check. Gating
          // the UI on the scope would show the screens to someone the server then refuses.
          element: <RequirePermission permission="road.role.grant" />,
          children: [
            {
              path: '/access',
              element: <AdminPage />,
              children: [
                { index: true, element: <PrincipalsPanel /> },
                { path: 'principals', element: <PrincipalsPanel /> },
                { path: 'roles', element: <RolesPanel /> }
              ]
            }
          ]
        },
        { path: '*', element: <App /> }
      ]
    }
  ],
  { basename: ROUTER_BASENAME }
);

ReactDOM.createRoot(document.getElementById('root') as HTMLElement).render(
  <React.StrictMode>
    <Auth0Provider
      {...auth0Config}
      onRedirectCallback={(appState) => {
        // Return the person to wherever they were headed before being sent to sign in, without
        // leaving the callback address in browser history.
        const target = (appState?.returnTo as string | undefined) ?? '/';
        window.history.replaceState({}, '', `${ROUTER_BASENAME}${target}`);
      }}
    >
      <AuthProvider>
        <TokenBridge>
          {/* Inside TokenBridge: SessionProvider calls the API, which needs a token. */}
          <SessionProvider>
            <RouterProvider router={router} />
          </SessionProvider>
        </TokenBridge>
      </AuthProvider>
    </Auth0Provider>
  </React.StrictMode>
);
