import { apiRequest } from './client';
import type {
  AnalyticsFilters,
  AnalyticsReport,
  AnalyticsReportKey,
  CountryRow,
  DailyViewsRow,
  OrdsCollection,
  ReferrerRow,
  SessionRow,
  SourcePageRow,
  TopPageRow
} from '../types/analytics';

type ReportDefinition<T> = {
  key: AnalyticsReportKey;
  path: string;
  includeDays?: boolean;
  includeSourceContext?: boolean;
  limit?: number;
  assign: (report: AnalyticsReport, rows: T[]) => void;
};

const reportDefinitions: ReportDefinition<unknown>[] = [
  {
    key: 'daily',
    path: '/admin/reports/analytics/daily',
    includeDays: true,
    includeSourceContext: true,
    assign: (report, rows) => {
      report.daily = rows as DailyViewsRow[];
    }
  },
  {
    key: 'topPages',
    path: '/admin/reports/analytics/top-pages',
    includeDays: true,
    includeSourceContext: true,
    limit: 100,
    assign: (report, rows) => {
      report.topPages = rows as TopPageRow[];
    }
  },
  {
    key: 'sourcePages',
    path: '/admin/reports/analytics/source-pages',
    includeDays: true,
    limit: 500,
    assign: (report, rows) => {
      report.sourcePages = rows as SourcePageRow[];
    }
  },
  {
    key: 'sessions',
    path: '/admin/reports/analytics/sessions',
    includeDays: true,
    includeSourceContext: true,
    limit: 200,
    assign: (report, rows) => {
      report.sessions = rows as SessionRow[];
    }
  },
  {
    key: 'referrers',
    path: '/admin/reports/analytics/referrers',
    includeDays: true,
    includeSourceContext: true,
    limit: 100,
    assign: (report, rows) => {
      report.referrers = rows as ReferrerRow[];
    }
  },
  {
    key: 'countries',
    path: '/admin/reports/analytics/countries',
    includeDays: true,
    includeSourceContext: true,
    limit: 100,
    assign: (report, rows) => {
      report.countries = rows as CountryRow[];
    }
  }
];

function collectionItems<T>(collection: OrdsCollection<T> | null): T[] {
  return Array.isArray(collection?.items) ? collection.items : [];
}

function errorMessage(error: unknown): string {
  if (error && typeof error === 'object' && 'message' in error) {
    return String(error.message);
  }

  return 'Request failed';
}

function reportUrl(definition: ReportDefinition<unknown>, filters: AnalyticsFilters): string {
  const params = new URLSearchParams();

  if (definition.includeDays && filters.days) {
    params.set('days', String(filters.days));
  }

  if (definition.includeSourceContext && filters.sourceContext) {
    params.set('source_context', filters.sourceContext);
  }

  if (definition.limit) {
    params.set('limit', String(definition.limit));
  }

  const query = params.toString();
  return query ? `${definition.path}?${query}` : definition.path;
}

export async function fetchAnalyticsReport(filters: AnalyticsFilters = {}): Promise<AnalyticsReport> {
  const report: AnalyticsReport = {
    daily: [],
    topPages: [],
    sourcePages: [],
    sessions: [],
    referrers: [],
    countries: [],
    errors: {},
    fetchedAt: new Date().toISOString()
  };

  const responses = await Promise.allSettled(
    reportDefinitions.map(async (definition) => {
      const collection = await apiRequest<OrdsCollection<unknown> | null>(reportUrl(definition, filters));
      return {
        definition,
        rows: collectionItems(collection)
      };
    })
  );

  responses.forEach((response, index) => {
    const definition = reportDefinitions[index];

    if (response.status === 'fulfilled') {
      response.value.definition.assign(report, response.value.rows);
      return;
    }

    report.errors[definition.key] = errorMessage(response.reason);
  });

  return report;
}
