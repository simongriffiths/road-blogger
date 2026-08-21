/**
 * Shared API types. Ported from road-cal's types/api.ts, carrying only what ROAD Blogger uses:
 * its LoginResponse belongs to the JWT scaffold, which is never installed here.
 */
export interface ApiError {
  status: number;
  error: string;
  message: string;
  ora_code?: string;
}

/** The ORDS collection envelope, as returned by the paged administration endpoints. */
export interface OrdsCollection<T> {
  items: T[];
  hasMore: boolean;
  limit: number;
  offset: number;
  count: number;
}

export function isApiError(value: unknown): value is ApiError {
  return (
    typeof value === 'object' &&
    value !== null &&
    'status' in value &&
    typeof (value as ApiError).status === 'number'
  );
}
