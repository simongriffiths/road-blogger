export type OrdsCollection<T> = {
  items?: T[];
  count?: number;
  hasMore?: boolean;
  limit?: number;
  offset?: number;
  links?: unknown[];
};

export type DailyViewsRow = {
  view_date_utc: string;
  view_count: number;
};

export type TopPageRow = {
  page_path: string;
  latest_title: string | null;
  view_count: number;
  last_view_ts_utc: string | null;
};

export type SourcePageRow = TopPageRow & {
  source_context: string;
};

export type SessionRow = {
  source_context: string;
  session_id: string;
  session_started_at: string | null;
  pageview_count: number;
  distinct_page_count: number;
  max_session_page_seq: number | null;
  first_event_ts_utc: string | null;
  last_event_ts_utc: string | null;
};

export type ReferrerRow = {
  referrer: string;
  view_count: number;
  last_view_ts_utc: string | null;
};

export type CountryRow = {
  country_code: string;
  view_count: number;
  last_view_ts_utc: string | null;
};

export type AnalyticsReportKey =
  | 'daily'
  | 'topPages'
  | 'sourcePages'
  | 'sessions'
  | 'referrers'
  | 'countries';

export type AnalyticsFilters = {
  days?: number;
  sourceContext?: string;
};

export type AnalyticsReport = {
  daily: DailyViewsRow[];
  topPages: TopPageRow[];
  sourcePages: SourcePageRow[];
  sessions: SessionRow[];
  referrers: ReferrerRow[];
  countries: CountryRow[];
  errors: Partial<Record<AnalyticsReportKey, string>>;
  fetchedAt: string;
};
