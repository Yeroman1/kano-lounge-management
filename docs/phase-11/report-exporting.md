# Phase 11 - Report Exporting

Reports can be downloaded as CSV or PDF from each report detail screen. Exports
reuse the active report filters and date range through
`GET /api/v1/reports/:report/export?format=csv|pdf`.

## Server behaviour

- **Row cap:** exports load at most `REPORT_EXPORT_MAX_ROWS = 5000` rows from
  the report RPC. If more rows match, the export contains the first 5,000 rows
  and is marked truncated (`X-Report-Truncated: true`, CSV/PDF note).
- **CSV:** UTF-8 with BOM (`\uFEFF`) and RFC 4180 quoting. The document contains
  the report title, generated timestamp, date range/timezone metadata, filters,
  summary metrics, exported/total/truncated row counts, notes, a header row, and
  data rows. Date-time values render in Addis Ababa time as
  `YYYY-MM-DD HH:mm:00 (EAT)`, and the exclusive UTC end header is labelled
  `To (UTC, exclusive)`.
- **PDF:** generated with `pdfkit` (A4, automatic page breaks, repeated table
  headers). It includes title, metadata, filters, summary metrics, notes, and a
  paginated table. Empty reports still emit a valid PDF with an empty-state note.
- **Filenames:**
  - Date-ranged reports:
    `kano-lounge-${report}-${fromDate}_to_${toDate}.${format}`
  - Inventory levels:
    `kano-lounge-inventory-levels-${snapshotDate}.${format}`
- **Headers:** `Content-Type`, `Content-Disposition: attachment; filename="..."`,
  `Cache-Control: no-store`, `X-Report-Format`, `X-Report-Row-Count`,
  `X-Report-Truncated`.
- **Rate limiting:** `reportExportLimiter` allows 60 export requests per 15
  minutes per client.
- **Validation errors:** RPC `22023` is mapped to `400 VALIDATION_ERROR`; other
  upstream failures return `502 REPORT_GENERATION_FAILED`.
- **Permissions:** export uses the same admin-only middleware and service check
  as report reads.

## Client behaviour

- `ReportDetailScreen` shows `CSV` and `PDF` buttons. Both are disabled while an
  export is in flight, with a progress indicator on the active button.
- `SupabaseReportRepository.exportReport` calls `GET /reports/:report/export`
  through `SupabaseApi.getBytes`, forwarding:
  - non-paging query parameters (filters + `format`),
  - date parameters only for date-ranged reports (omitted for inventory levels).
- `ApiClient.getBytes` returns bytes, content type, filename parsed from
  `Content-Disposition`, and `X-Report-*` metadata; non-2xx JSON error envelopes
  are converted to `AppException` with the backend message.
- `ReportFileSaver` (implemented with `file_saver` 0.4.0) saves the file with the
  server-provided filename base name and `.csv`/`.pdf` extension; tests override
  the provider with a fake saver.
- Success snackbar: `Exported <filename> (<path>)`, adding
  `first 5000 rows only` when truncated. Failures show the backend error message
  in a snackbar.
