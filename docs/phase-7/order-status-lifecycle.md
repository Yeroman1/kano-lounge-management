# Phase 7: Order & Fulfillment Status Lifecycle

## 1. Status Alignment With Phase 1 & Phase 3

Phase 7 adheres to the canonical Phase 3 database enum constraints:
- **Main Order (`orders.status`):** `open`, `in_progress`, `ready`, `collected`, `served`, `cancelled`
- **Department Fulfillment (`order_fulfillments.status` & `order_items.item_status`):** `pending`, `preparing`, `ready`, `issued`, `cancelled` *(Phase 7 allows `pending` → `preparing` → `ready`; `issued` is reserved for Phase 8 Cashier issuance).*
- **Partially Ready Representation:** In the Flutter client (`CustomerOrder.displayStatusLabel`), an `open` or `in_progress` order where at least one active department is `ready`/`issued` and at least one is not yet ready displays **`Partially ready`** without mutating the canonical database status.

---

## 2. Independent Fulfillment & Combined Main Order Calculation

```mermaid
flowchart LR
    subgraph Depts["Independent Department Fulfillments"]
        B["Bakery: pending -> preparing -> ready"]
        D["Drinks: pending -> preparing -> ready"]
    end

    B & D -->|"AFTER INSERT/UPDATE/DELETE trigger"| Calc{"sync_order_status_from_fulfillments()"}
    Calc -->|"active_count = 0"| Cancelled["orders.status = cancelled"]
    Calc -->|"ready_count = active_count"| Ready["orders.status = ready"]
    Calc -->|"progress_count > 0"| InProg["orders.status = in_progress"]
    Calc -->|"otherwise"| Open["orders.status = open"]
```

### Main Order State Machine

```mermaid
stateDiagram-v2
    [*] --> open: Order submitted (all depts pending)
    open --> in_progress: Any dept starts preparing or 1 of N is ready
    in_progress --> ready: All active depts ready (or issued)
    open --> ready: Single-dept fast transition to ready (via preparing -> ready)
    ready --> collected: Waiter marks collected
    collected --> served: Waiter marks served
    open --> cancelled: Waiter cancels while all depts pending
    served --> [*]
    cancelled --> [*]
```

---

## 3. Backend Transition Guards

- **Fulfillment Transitions (`advance_department_fulfillment`):**
  - Only `pending` → `preparing` and `preparing` → `ready` are allowed in Phase 7.
  - Repeating the current target status is idempotent; backward transitions (`ready` → `preparing`) or skipped steps (`pending` → `ready`) raise `409 Conflict`.
  - Updates to `order_fulfillments.status` automatically cascade to `order_items.item_status` via `trg_fulfillments_sync_item_status`, keeping item statuses synchronized per department while allowing bakery and drinks items to progress independently.
- **Collection (`collect_customer_order`):** Requires `orders.status = 'ready'` and verifies every non-cancelled department is `ready` or `issued`.
- **Serving (`serve_customer_order`):** Requires `orders.status = 'collected'`.
- **Cancellation (`cancel_customer_order`):** Requires `orders.status = 'open'` and every department fulfillment in `pending` state.
