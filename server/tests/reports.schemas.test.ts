import assert from 'node:assert/strict';
import test from 'node:test';
import { ZodError } from 'zod';

import {
  REPORT_MAX_CUSTOM_DAYS,
  REPORT_TIMEZONE,
  addisToday,
  parseLocalDate,
  resolveReportDateRange,
} from '../src/modules/reports/reporting.dates';
import {
  activityReportQuerySchema,
  inventoryLevelsReportQuerySchema,
  ordersReportQuerySchema,
  overviewQuerySchema,
  reportExportParamsSchema,
  reportExportQuerySchema,
  salesReportQuerySchema,
  waitersReportQuerySchema,
} from '../src/modules/reports/reporting.schemas';
import { AppError } from '../src/utils/appError';

const NOW_NEAR_MIDNIGHT = new Date('2026-12-20T21:30:00.000Z');
const NOW_MIDDAY = new Date('2026-12-24T08:00:00.000Z');

function expectValidationError(fn: () => unknown, pattern: RegExp): void {
  assert.throws(fn, (error: unknown) => {
    assert.ok(error instanceof AppError);
    assert.equal(error.statusCode, 400);
    assert.equal(error.code, 'VALIDATION_ERROR');
    assert.match(error.message, pattern);
    return true;
  });
}

test('Addis today is derived from UTC+3, not the server UTC date', () => {
  assert.equal(addisToday(NOW_NEAR_MIDNIGHT), '2026-12-21');
  assert.equal(addisToday(new Date('2026-12-20T20:59:59.000Z')), '2026-12-20');
});

test('today and yesterday presets use Addis calendar dates with half-open UTC bounds', () => {
  const today = resolveReportDateRange({ preset: 'today' }, NOW_NEAR_MIDNIGHT);
  assert.deepEqual(today, {
    timezone: REPORT_TIMEZONE,
    preset: 'today',
    fromDate: '2026-12-21',
    toDate: '2026-12-21',
    from: '2026-12-20T21:00:00.000Z',
    to: '2026-12-21T21:00:00.000Z',
  });

  const yesterday = resolveReportDateRange(
    { preset: 'yesterday' },
    NOW_NEAR_MIDNIGHT,
  );
  assert.equal(yesterday.fromDate, '2026-12-20');
  assert.equal(yesterday.toDate, '2026-12-20');
  assert.equal(yesterday.from, '2026-12-19T21:00:00.000Z');
  assert.equal(yesterday.to, '2026-12-20T21:00:00.000Z');
});

test('this_week starts Monday in Addis and ends today', () => {
  const thursday = resolveReportDateRange({ preset: 'this_week' }, NOW_MIDDAY);
  assert.equal(thursday.fromDate, '2026-12-21');
  assert.equal(thursday.toDate, '2026-12-24');

  const monday = resolveReportDateRange({ preset: 'this_week' }, NOW_NEAR_MIDNIGHT);
  assert.equal(monday.fromDate, '2026-12-21');
  assert.equal(monday.toDate, '2026-12-21');
});

test('this_month and previous_month resolve calendar boundaries', () => {
  const current = resolveReportDateRange({ preset: 'this_month' }, NOW_MIDDAY);
  assert.equal(current.fromDate, '2026-12-01');
  assert.equal(current.toDate, '2026-12-24');

  const previous = resolveReportDateRange(
    { preset: 'previous_month' },
    NOW_MIDDAY,
  );
  assert.equal(previous.fromDate, '2026-11-01');
  assert.equal(previous.toDate, '2026-11-30');

  const january = resolveReportDateRange(
    { preset: 'previous_month' },
    new Date('2026-01-15T08:00:00.000Z'),
  );
  assert.equal(january.fromDate, '2025-12-01');
  assert.equal(january.toDate, '2025-12-31');
});

test('no date filters defaults to this_month', () => {
  const range = resolveReportDateRange({}, NOW_MIDDAY);
  assert.equal(range.preset, 'this_month');
  assert.equal(range.fromDate, '2026-12-01');
  assert.equal(range.toDate, '2026-12-24');
});

test('custom date ranges are inclusive local dates and reject invalid input', () => {
  const custom = resolveReportDateRange(
    { from: '2026-12-01', to: '2026-12-31' },
    NOW_MIDDAY,
  );
  assert.equal(custom.preset, null);
  assert.equal(custom.fromDate, '2026-12-01');
  assert.equal(custom.toDate, '2026-12-31');
  assert.equal(custom.from, '2026-11-30T21:00:00.000Z');
  assert.equal(custom.to, '2026-12-31T21:00:00.000Z');

  const maxSpan = resolveReportDateRange(
    { from: '2026-01-01', to: '2027-01-01' },
    NOW_MIDDAY,
  );
  assert.equal(maxSpan.fromDate, '2026-01-01');
  assert.equal(REPORT_MAX_CUSTOM_DAYS, 366);

  expectValidationError(
    () => resolveReportDateRange({ from: '2026-01-01', to: '2027-01-02' }),
    /cannot exceed 366 days/,
  );
  expectValidationError(
    () => resolveReportDateRange({ from: '2026-12-10' }),
    /Both from and to/,
  );
  expectValidationError(
    () => resolveReportDateRange({ to: '2026-12-10' }),
    /Both from and to/,
  );
  expectValidationError(
    () =>
      resolveReportDateRange({
        preset: 'today',
        from: '2026-12-01',
        to: '2026-12-10',
      }),
    /preset cannot be combined/,
  );
  expectValidationError(
    () => resolveReportDateRange({ from: '2026-12-10', to: '2026-12-01' }),
    /before or equal/,
  );
  expectValidationError(
    () => resolveReportDateRange({ from: '2026-02-30', to: '2026-03-01' }),
    /not a valid calendar date/,
  );
  expectValidationError(
    () => resolveReportDateRange({ from: '12/01/2026', to: '2026-12-02' }),
    /YYYY-MM-DD/,
  );
  assert.equal(parseLocalDate(' 2026-02-28 '), '2026-02-28');
});

test('query schemas apply defaults, coerce paging, and reject unknown filters', () => {
  const sales = salesReportQuerySchema.parse({});
  assert.equal(sales.granularity, 'day');
  assert.equal(sales.preset, undefined);

  const orders = ordersReportQuerySchema.parse({
    page: '2',
    pageSize: '50',
    status: 'served',
    search: '  ORD-1  ',
  });
  assert.equal(orders.page, 2);
  assert.equal(orders.pageSize, 50);
  assert.equal(orders.search, 'ORD-1');

  const waiters = waitersReportQuerySchema.parse({ includeInactive: 'false' });
  assert.equal(waiters.includeInactive, false);
  assert.equal(waiters.page, 1);
  assert.equal(waiters.pageSize, 20);

  const levels = inventoryLevelsReportQuerySchema.parse({});
  assert.equal(levels.stockStatus, 'all');

  const activity = activityReportQuerySchema.parse({ action: 'order.created' });
  assert.equal(activity.action, 'order.created');

  assert.throws(
    () => ordersReportQuerySchema.parse({ pageSize: '101' }),
    ZodError,
  );
  assert.throws(
    () => ordersReportQuerySchema.parse({ page: '0' }),
    ZodError,
  );
  assert.throws(
    () => ordersReportQuerySchema.parse({ status: 'done' }),
    ZodError,
  );
  assert.throws(
    () => ordersReportQuerySchema.parse({ unknown: 'x' }),
    ZodError,
  );
  assert.throws(
    () => ordersReportQuerySchema.parse({ from: '2026-12-01' }),
    ZodError,
  );
  assert.throws(
    () =>
      ordersReportQuerySchema.parse({
        from: '2026-01-01',
        to: '2027-01-02',
      }),
    ZodError,
  );
  assert.throws(
    () =>
      ordersReportQuerySchema.parse({
        preset: 'today',
        from: '2026-12-01',
        to: '2026-12-01',
      }),
    ZodError,
  );
  assert.throws(
    () => inventoryLevelsReportQuerySchema.parse({ preset: 'today' }),
    ZodError,
  );
  assert.throws(() => overviewQuerySchema.parse({ page: '1' }), ZodError);
});

test('export schemas validate report key, formats, and filters without paging', () => {
  assert.deepEqual(reportExportParamsSchema.parse({ report: 'sales' }), {
    report: 'sales',
  });
  assert.throws(
    () => reportExportParamsSchema.parse({ report: 'unknown' }),
    ZodError,
  );

  const shorthand = reportExportQuerySchema.parse({});
  assert.equal(shorthand.format, 'csv');

  const pdf = reportExportQuerySchema.parse({
    format: 'pdf',
    preset: 'previous_month',
    department: 'bakery',
    includeInactive: 'false',
    productId: '11111111-1111-4111-8111-111111111111',
    status: 'completed',
  });
  assert.equal(pdf.format, 'pdf');
  assert.equal(pdf.includeInactive, false);
  assert.equal(pdf.department, 'bakery');

  assert.throws(
    () => reportExportQuerySchema.parse({ format: 'xlsx' }),
    ZodError,
  );
  assert.throws(
    () => reportExportQuerySchema.parse({ page: '2' }),
    ZodError,
  );
  assert.throws(
    () =>
      reportExportQuerySchema.parse({
        from: '2026-12-02',
        to: '2026-12-01',
      }),
    ZodError,
  );
});
