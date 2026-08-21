import { apiRequest } from './client';
import type { SessionIdentity } from '../types/session';

// The per-resource module for /session/. No component imports client.ts directly, so every reader
// of the session comes through here.

export async function getSessionIdentity(): Promise<SessionIdentity> {
  return apiRequest<SessionIdentity>('/session/me/');
}
