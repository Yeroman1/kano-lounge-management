# Phase 11 Open Questions and Limitations

1. **Settlement / payment workflow**
   - `paymentsReceived` and the `credit_settlement` entry type are reported, but
     no workflow currently writes settlement entries. Outstanding balances are
     therefore the current ledger state. Confirm the future settlement flow
     (who records payments, allocation to bakery/drinks, receipt/audit output).
   - Phase 11 intentionally does not add payment UI or endpoints.

2. **Definition of "sales" for external reporting**
   - Phase 11 uses issued value (`fulfillment_issue_items.line_total` /
     `debit_issuance`) for sales, with ordered value, payments received, and
     outstanding debt shown separately. Confirm whether management/accounting
     reports need a cash-basis or collected-basis sales view once settlements
     exist.

3. **Settlement and reversal impact on period reports**
   - Waiter transaction reports show immutable ledger entries. Confirm whether
     adjustments/reversals need a dedicated reconciliation report or net-by-order
     view in a later phase.

4. **Activity coverage**
   - Activity reporting is limited to actions that already write audit logs.
     Confirm whether additional audited events (for example exports or report
     views) are required.

5. **Large exports and asynchronous delivery**
   - Exports are synchronous and capped at 5,000 rows with truncation headers
     and notes. Confirm whether larger datasets need background jobs, scheduled
     exports, or emailed reports.

6. **PDF branding and localisation**
   - PDFs include title, metadata, filters, summary, and table with standard
     fonts. Confirm whether a logo, Amharic text/fonts, or company header/footer
     are required (Amharic would require an embedded Unicode font).

7. **Role visibility of reports**
   - All reporting is admin-only. Confirm whether any non-admin role (for example
     baker production summary or cashier sales summary) should receive a
     restricted/scoped report view later, and whether cost data must remain
     hidden from them.

8. **Scheduled/planned quantity semantics**
   - Planned production quantity excludes cancelled batches and uses mixed product
     units only in per-product breakdowns; summary planned/actual figures follow
     SQL aggregation semantics. Confirm if cross-product unit normalisation is
     needed.

Phase 12 (Final Testing & Deployment) is intentionally not started until
Phase 11 is reviewed and approved.
