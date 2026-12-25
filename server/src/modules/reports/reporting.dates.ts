import { AppError } from '../../utils/appError';

export const REPORT_TIMEZONE = 'Africa/Addis_Ababa';
export const REPORT_CURRENCY = 'ETB' as const;
export const REPORT_MAX_CUSTOM_DAYS = 366;

export const REPORT_PRESETS = [
  'today',
  'yesterday',
  'this_week',
  'this_month',
  'previous_month',
] as const;

export type ReportPreset = (typeof REPORT_PRESETS)[number];

export interface ReportRangeInput {
  preset?: ReportPreset;
  from?: string;
  to?: string;
}

export interface ReportDateRange {
  timezone: typeof REPORT_TIMEZONE;
  preset: ReportPreset | null;
  fromDate: string;
  toDate: string;
  from: string;
  to: string;
}

/** Addis Ababa is UTC+3 year-round (Ethiopia does not observe DST). */
const ADDIS_OFFSET_MINUTES = 180;
const DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;

function validationError(message: string): AppError {
  return new AppError(400, 'VALIDATION_ERROR', message);
}

export function parseLocalDate(value: string, field = 'date'): string {
  const trimmed = value.trim();
  const match = DATE_PATTERN.exec(trimmed);
  if (!match) {
    throw validationError(`The ${field} must use the YYYY-MM-DD format.`);
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const probe = new Date(Date.UTC(year, month - 1, day));
  if (
    probe.getUTCFullYear() !== year ||
    probe.getUTCMonth() !== month - 1 ||
    probe.getUTCDate() !== day
  ) {
    throw validationError(`The ${field} is not a valid calendar date.`);
  }
  return trimmed;
}

export function addDays(date: string, days: number): string {
  const [year, month, day] = date.split('-').map(Number);
  const shifted = new Date(Date.UTC(year, month - 1, day + days));
  return shifted.toISOString().slice(0, 10);
}

export function addisToday(now: Date = new Date()): string {
  const shifted = new Date(now.getTime() + ADDIS_OFFSET_MINUTES * 60_000);
  return shifted.toISOString().slice(0, 10);
}

function localMidnightUtc(date: string): string {
  return new Date(`${date}T00:00:00+03:00`).toISOString();
}

function dayOfWeek(date: string): number {
  const [year, month, day] = date.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1, day)).getUTCDay();
}

function daysBetweenInclusive(from: string, to: string): number {
  const start = Date.parse(`${from}T00:00:00Z`);
  const end = Date.parse(`${to}T00:00:00Z`);
  return Math.round((end - start) / 86_400_000) + 1;
}

function buildRange(
  preset: ReportPreset | null,
  fromDate: string,
  toDate: string,
): ReportDateRange {
  return {
    timezone: REPORT_TIMEZONE,
    preset,
    fromDate,
    toDate,
    from: localMidnightUtc(fromDate),
    to: localMidnightUtc(addDays(toDate, 1)),
  };
}

/**
 * Resolves API date filters into half-open UTC instants using Addis local
 * calendar dates. `from`/`to` are inclusive local dates; `this_week` runs
 * Monday through today; `this_month` runs from the 1st through today;
 * `previous_month` covers the full previous calendar month.
 */
export function resolveReportDateRange(
  input: ReportRangeInput,
  now: Date = new Date(),
): ReportDateRange {
  const hasFrom = input.from !== undefined && input.from !== '';
  const hasTo = input.to !== undefined && input.to !== '';

  if (hasFrom !== hasTo) {
    throw validationError('Both from and to dates are required for a custom range.');
  }

  if (hasFrom && hasTo) {
    if (input.preset !== undefined) {
      throw validationError('A preset cannot be combined with from and to dates.');
    }
    const fromDate = parseLocalDate(input.from as string, 'from date');
    const toDate = parseLocalDate(input.to as string, 'to date');
    if (fromDate > toDate) {
      throw validationError('The from date must be before or equal to the to date.');
    }
    if (daysBetweenInclusive(fromDate, toDate) > REPORT_MAX_CUSTOM_DAYS) {
      throw validationError(
        `A custom date range cannot exceed ${REPORT_MAX_CUSTOM_DAYS} days.`,
      );
    }
    return buildRange(null, fromDate, toDate);
  }

  const preset = input.preset ?? 'this_month';
  const today = addisToday(now);

  if (preset === 'today') {
    return buildRange(preset, today, today);
  }

  if (preset === 'yesterday') {
    const yesterday = addDays(today, -1);
    return buildRange(preset, yesterday, yesterday);
  }

  if (preset === 'this_week') {
    const mondayOffset = (dayOfWeek(today) + 6) % 7;
    return buildRange(preset, addDays(today, -mondayOffset), today);
  }

  if (preset === 'this_month') {
    return buildRange(preset, `${today.slice(0, 7)}-01`, today);
  }

  const [year, month] = today.split('-').map(Number);
  const previousStart = new Date(Date.UTC(year, month - 2, 1));
  const previousEnd = new Date(Date.UTC(year, month - 1, 0));
  return buildRange(
    preset,
    previousStart.toISOString().slice(0, 10),
    previousEnd.toISOString().slice(0, 10),
  );
}

export function formatAddisDate(date: Date): string {
  return new Date(date.getTime() + ADDIS_OFFSET_MINUTES * 60_000)
    .toISOString()
    .slice(0, 10);
}

export function formatAddisDateTime(iso: string | Date): string {
  const date = typeof iso === 'string' ? new Date(iso) : iso;
  const shifted = new Date(date.getTime() + ADDIS_OFFSET_MINUTES * 60_000);
  return `${shifted.toISOString().slice(0, 19).replace('T', ' ')} (EAT)`;
}
