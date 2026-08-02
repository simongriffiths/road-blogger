import { useCallback, useEffect, useMemo, useState } from 'react';

import { fetchAnalyticsReport } from '../api/analytics';
import type {
  AnalyticsReport,
  AnalyticsReportKey,
  DailyViewsRow,
  SourcePageRow,
  TopPageRow
} from '../types/analytics';

type LoadStatus = 'loading' | 'ready' | 'error';
type RangeOption = {
  label: string;
  days: number | null;
  metricLabel: string;
  chartLabel: string;
};

const rangeOptions: RangeOption[] = [
  { label: '7D', days: 7, metricLabel: 'Last 7 days', chartLabel: 'Last 7 UTC days' },
  { label: '30D', days: 30, metricLabel: 'Last 30 days', chartLabel: 'Last 30 UTC days' },
  { label: '90D', days: 90, metricLabel: 'Last 90 days', chartLabel: 'Last 90 UTC days' },
  { label: 'All', days: null, metricLabel: 'All returned days', chartLabel: 'Latest 30 UTC days' }
];

const emptyReport: AnalyticsReport = {
  daily: [],
  topPages: [],
  sourcePages: [],
  sessions: [],
  referrers: [],
  countries: [],
  errors: {},
  fetchedAt: ''
};

const reportKeys: AnalyticsReportKey[] = [
  'daily',
  'topPages',
  'sourcePages',
  'sessions',
  'referrers',
  'countries'
];

const reportLabels: Record<AnalyticsReportKey, string> = {
  daily: 'Daily views',
  topPages: 'Top pages',
  sourcePages: 'Source pages',
  sessions: 'Sessions',
  referrers: 'Referrers',
  countries: 'Countries'
};

const numberFormat = new Intl.NumberFormat('en-GB');
const compactNumberFormat = new Intl.NumberFormat('en-GB', {
  notation: 'compact',
  maximumFractionDigits: 1
});
const utcDateFormat = new Intl.DateTimeFormat('en-GB', {
  day: '2-digit',
  month: 'short',
  timeZone: 'UTC'
});
const timestampFormat = new Intl.DateTimeFormat('en-GB', {
  dateStyle: 'medium',
  timeStyle: 'short'
});

function startOfUtcDay(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
}

function addUtcDays(date: Date, days: number): Date {
  const next = new Date(date);
  next.setUTCDate(next.getUTCDate() + days);
  return next;
}

function utcDateKey(date: Date): string {
  return date.toISOString().slice(0, 10);
}

function toCount(value: number | null | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

function parseUtcTimestamp(value: string | null): Date | null {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function formatNumber(value: number): string {
  return numberFormat.format(value);
}

function formatAverage(value: number): string {
  return value > 0 ? value.toFixed(1) : '0.0';
}

function formatTimestamp(value: string | null): string {
  const date = parseUtcTimestamp(value);
  return date ? timestampFormat.format(date) : '-';
}

function truncateSessionId(value: string): string {
  return value.length > 12 ? `${value.slice(0, 8)}...` : value;
}

function hasTraffic(report: AnalyticsReport): boolean {
  return (
    report.daily.length > 0 ||
    report.topPages.length > 0 ||
    report.sourcePages.length > 0 ||
    report.sessions.length > 0 ||
    report.referrers.length > 0 ||
    report.countries.length > 0
  );
}

function isUnauthorized(report: AnalyticsReport): boolean {
  const errors = Object.values(report.errors);
  return errors.length === reportKeys.length && errors.every((message) => message.includes('401'));
}

function buildChartRows(dailyRows: DailyViewsRow[], days: number | null) {
  const countsByDate = new Map(dailyRows.map((row) => [row.view_date_utc, toCount(row.view_count)]));
  const today = startOfUtcDay(new Date());
  const dayCount = days ?? 30;

  return Array.from({ length: dayCount }, (_, index) => {
    const date = addUtcDays(today, index - (dayCount - 1));
    const key = utcDateKey(date);

    return {
      key,
      label: utcDateFormat.format(date),
      count: countsByDate.get(key) ?? 0
    };
  });
}

function sortByViews<T extends { view_count: number }>(rows: T[]): T[] {
  return [...rows].sort((left, right) => toCount(right.view_count) - toCount(left.view_count));
}

function sourceContexts(report: AnalyticsReport): string[] {
  return Array.from(
    new Set(
      [...report.sourcePages.map((row) => row.source_context), ...report.sessions.map((row) => row.source_context)]
        .filter(Boolean)
        .sort()
    )
  );
}

function pageRows(report: AnalyticsReport, showSourceContext: boolean): Array<TopPageRow | SourcePageRow> {
  if (showSourceContext && report.sourcePages.length > 0) {
    return sortByViews(report.sourcePages).slice(0, 25);
  }

  return sortByViews(report.topPages).slice(0, 25);
}

function pageTitle(row: TopPageRow | SourcePageRow): string {
  return row.latest_title || row.page_path || '(untitled)';
}

function hasSourceContext(row: TopPageRow | SourcePageRow): row is SourcePageRow {
  return 'source_context' in row;
}

export function StatsPage() {
  const [report, setReport] = useState<AnalyticsReport>(emptyReport);
  const [status, setStatus] = useState<LoadStatus>('loading');
  const [selectedDays, setSelectedDays] = useState<number | null>(30);
  const [selectedSource, setSelectedSource] = useState('');

  const loadReport = useCallback(async () => {
    setStatus('loading');

    try {
      const nextReport = await fetchAnalyticsReport({
        days: selectedDays ?? undefined,
        sourceContext: selectedSource || undefined
      });
      setReport(nextReport);
      setStatus(Object.keys(nextReport.errors).length === reportKeys.length ? 'error' : 'ready');
    } catch {
      setReport({
        ...emptyReport,
        errors: {
          daily: 'Unable to load analytics reports',
          topPages: 'Unable to load analytics reports',
          sourcePages: 'Unable to load analytics reports',
          sessions: 'Unable to load analytics reports',
          referrers: 'Unable to load analytics reports',
          countries: 'Unable to load analytics reports'
        },
        fetchedAt: new Date().toISOString()
      });
      setStatus('error');
    }
  }, [selectedDays, selectedSource]);

  useEffect(() => {
    void loadReport();
  }, [loadReport]);

  const selectedRange = rangeOptions.find((option) => option.days === selectedDays) ?? rangeOptions[1];
  const chartRows = useMemo(() => buildChartRows(report.daily, selectedDays), [report.daily, selectedDays]);
  const maxChartCount = Math.max(...chartRows.map((row) => row.count), 1);
  const sources = useMemo(() => sourceContexts(report), [report]);
  const sourceOptions = useMemo(
    () => Array.from(new Set([...sources, selectedSource].filter(Boolean))).sort(),
    [selectedSource, sources]
  );
  const showSourceContext = !selectedSource && sources.length > 1;
  const visiblePageRows = useMemo(() => pageRows(report, showSourceContext), [report, showSourceContext]);
  const referrers = useMemo(() => sortByViews(report.referrers).slice(0, 12), [report.referrers]);
  const countries = useMemo(() => sortByViews(report.countries).slice(0, 12), [report.countries]);
  const sessions = useMemo(() => report.sessions.slice(0, 12), [report.sessions]);
  const selectedRangeViews = selectedDays
    ? chartRows.reduce((sum, row) => sum + row.count, 0)
    : report.daily.reduce((sum, row) => sum + toCount(row.view_count), 0);
  const chartTotal = chartRows.reduce((sum, row) => sum + row.count, 0);
  const returnedDailyTotal = report.daily.reduce((sum, row) => sum + toCount(row.view_count), 0);
  const todayViews = chartRows.at(-1)?.count ?? 0;
  const yesterdayViews = chartRows.at(-2)?.count ?? 0;
  const sessionCount = report.sessions.length;
  const averagePagesPerSession =
    sessionCount > 0 ? report.sessions.reduce((sum, row) => sum + toCount(row.pageview_count), 0) / sessionCount : 0;
  const allErrors = Object.keys(report.errors).length === reportKeys.length;
  const anyErrors = Object.keys(report.errors).length > 0;
  const trafficAvailable = hasTraffic(report);
  const unauthorized = isUnauthorized(report);
  const showReportPanels = !allErrors && trafficAvailable;

  return (
    <section className="stats-page" aria-labelledby="stats-title">
      <div className="page-heading">
        <div>
          <p className="eyebrow">Site Statistics</p>
          <h2 id="stats-title">Traffic Overview</h2>
        </div>
        <div className="heading-actions">
          {report.fetchedAt && <span className="timestamp">Refreshed {timestampFormat.format(new Date(report.fetchedAt))}</span>}
          <button className="primary-action" type="button" onClick={loadReport} disabled={status === 'loading'}>
            {status === 'loading' ? 'Refreshing' : 'Refresh'}
          </button>
        </div>
      </div>

      <div className="filter-bar" aria-label="Statistics filters">
        <fieldset className="segmented-control">
          <legend>Range</legend>
          <div className="segment-group">
            {rangeOptions.map((option) => (
              <button
                className={option.days === selectedDays ? 'segment segment--active' : 'segment'}
                key={option.label}
                type="button"
                aria-pressed={option.days === selectedDays}
                onClick={() => setSelectedDays(option.days)}
              >
                {option.label}
              </button>
            ))}
          </div>
        </fieldset>

        {sourceOptions.length > 0 && (
          <label className="select-control">
            <span>Source</span>
            <select value={selectedSource} onChange={(event) => setSelectedSource(event.target.value)}>
              <option value="">All sources</option>
              {sourceOptions.map((source) => (
                <option value={source} key={source}>
                  {source}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>

      {status === 'loading' && !trafficAvailable && <div className="notice">Loading analytics reports...</div>}

      {status === 'error' && unauthorized && (
        <div className="notice notice--warning">
          Admin authentication is required before protected statistics can be loaded.
        </div>
      )}

      {status === 'error' && !unauthorized && (
        <div className="notice notice--warning">Analytics reports are not available from this browser session.</div>
      )}

      {status === 'ready' && anyErrors && (
        <div className="notice notice--warning">
          Some reports did not load: {Object.entries(report.errors)
            .map(([key]) => reportLabels[key as AnalyticsReportKey])
            .join(', ')}
        </div>
      )}

      {status === 'ready' && !trafficAvailable && (
        <div className="empty-state">
          <h3>No pageview events yet</h3>
          <p>Statistics will appear here once the analytics endpoint has received pageview events.</p>
        </div>
      )}

      {showReportPanels && (
        <>
          <div className="kpi-grid" aria-label="Traffic totals">
            <Metric label="Today" value={formatNumber(todayViews)} />
            <Metric label="Yesterday" value={formatNumber(yesterdayViews)} />
            <Metric label={selectedRange.metricLabel} value={formatNumber(selectedRangeViews)} />
            <Metric label="Returned daily total" value={formatNumber(returnedDailyTotal)} />
            <Metric label="Recent sessions" value={formatNumber(sessionCount)} />
            <Metric label="Avg pages/session" value={formatAverage(averagePagesPerSession)} />
          </div>

          <section className="panel panel--wide" aria-labelledby="daily-chart-title">
            <div className="panel-heading">
              <div>
                <h3 id="daily-chart-title">Daily Pageviews</h3>
                <p>{selectedRange.chartLabel}</p>
              </div>
              <span className="panel-total">{formatNumber(chartTotal)}</span>
            </div>
            <div
              className="bar-chart"
              aria-label="Daily pageview chart"
              style={{ gridTemplateColumns: `repeat(${chartRows.length}, minmax(0, 1fr))` }}
            >
              {chartRows.map((row) => (
                <div className="bar-column" key={row.key}>
                  <div className="bar-value">{row.count > 0 ? compactNumberFormat.format(row.count) : ''}</div>
                  <div
                    className="bar-fill"
                    style={{ height: `${Math.max((row.count / maxChartCount) * 100, row.count > 0 ? 8 : 1)}%` }}
                    title={`${row.label}: ${formatNumber(row.count)} views`}
                  />
                  <div className="bar-label">{row.label}</div>
                </div>
              ))}
            </div>
          </section>

          <div className="report-grid">
            <section className="panel panel--wide" aria-labelledby="top-pages-title">
              <div className="panel-heading">
                <div>
                  <h3 id="top-pages-title">{showSourceContext ? 'Top Pages By Source' : 'Top Pages'}</h3>
                  <p>
                    {selectedSource
                      ? selectedSource
                      : showSourceContext
                        ? `${sources.length} source contexts detected`
                        : 'All returned page rows'}
                  </p>
                </div>
              </div>
              <table>
                <thead>
                  <tr>
                    <th>Page</th>
                    {showSourceContext && <th>Source</th>}
                    <th className="numeric">Views</th>
                    <th>Last View</th>
                  </tr>
                </thead>
                <tbody>
                  {visiblePageRows.map((row) => (
                    <tr key={`${hasSourceContext(row) ? row.source_context : 'global'}:${row.page_path}`}>
                      <td>
                        <div className="primary-text">{pageTitle(row)}</div>
                        <div className="secondary-text">{row.page_path}</div>
                      </td>
                      {showSourceContext && <td>{hasSourceContext(row) ? row.source_context : '-'}</td>}
                      <td className="numeric">{formatNumber(toCount(row.view_count))}</td>
                      <td>{formatTimestamp(row.last_view_ts_utc)}</td>
                    </tr>
                  ))}
                  {visiblePageRows.length === 0 && <EmptyTableRow columns={showSourceContext ? 4 : 3} />}
                </tbody>
              </table>
            </section>

            <section className="panel" aria-labelledby="referrers-title">
              <div className="panel-heading">
                <div>
                  <h3 id="referrers-title">Referrers</h3>
                  <p>{selectedSource || selectedRange.metricLabel}</p>
                </div>
              </div>
              <table>
                <thead>
                  <tr>
                    <th>Referrer</th>
                    <th className="numeric">Views</th>
                  </tr>
                </thead>
                <tbody>
                  {referrers.map((row) => (
                    <tr key={row.referrer}>
                      <td className="truncate-cell">{row.referrer}</td>
                      <td className="numeric">{formatNumber(toCount(row.view_count))}</td>
                    </tr>
                  ))}
                  {referrers.length === 0 && <EmptyTableRow columns={2} />}
                </tbody>
              </table>
            </section>

            <section className="panel" aria-labelledby="countries-title">
              <div className="panel-heading">
                <div>
                  <h3 id="countries-title">Countries</h3>
                  <p>Cloudflare country codes</p>
                </div>
              </div>
              <table>
                <thead>
                  <tr>
                    <th>Country</th>
                    <th className="numeric">Views</th>
                  </tr>
                </thead>
                <tbody>
                  {countries.map((row) => (
                    <tr key={row.country_code}>
                      <td>{row.country_code}</td>
                      <td className="numeric">{formatNumber(toCount(row.view_count))}</td>
                    </tr>
                  ))}
                  {countries.length === 0 && <EmptyTableRow columns={2} />}
                </tbody>
              </table>
            </section>

            <section className="panel panel--wide" aria-labelledby="sessions-title">
              <div className="panel-heading">
                <div>
                  <h3 id="sessions-title">Recent Sessions</h3>
                  <p>{selectedSource ? `Anonymous sessions for ${selectedSource}` : 'Anonymous browser sessions from the report feed'}</p>
                </div>
              </div>
              <table>
                <thead>
                  <tr>
                    <th>Session</th>
                    <th>Source</th>
                    <th className="numeric">Views</th>
                    <th className="numeric">Pages</th>
                    <th>First Event</th>
                    <th>Last Event</th>
                  </tr>
                </thead>
                <tbody>
                  {sessions.map((row) => (
                    <tr key={`${row.source_context}:${row.session_id}`}>
                      <td>{truncateSessionId(row.session_id)}</td>
                      <td>{row.source_context}</td>
                      <td className="numeric">{formatNumber(toCount(row.pageview_count))}</td>
                      <td className="numeric">{formatNumber(toCount(row.distinct_page_count))}</td>
                      <td>{formatTimestamp(row.first_event_ts_utc)}</td>
                      <td>{formatTimestamp(row.last_event_ts_utc)}</td>
                    </tr>
                  ))}
                  {sessions.length === 0 && <EmptyTableRow columns={6} />}
                </tbody>
              </table>
            </section>
          </div>
        </>
      )}
    </section>
  );
}

function Metric({ label, value }: { label: string; value: string }) {
  return (
    <div className="metric">
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}

function EmptyTableRow({ columns }: { columns: number }) {
  return (
    <tr>
      <td className="empty-cell" colSpan={columns}>
        No rows returned
      </td>
    </tr>
  );
}
