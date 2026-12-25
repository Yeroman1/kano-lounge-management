# Phase 10 Open Questions and Limitations

1. **Weighted-average cost after reversal**
   - Reversal creates a compensating movement and restores quantity, but does
     not reconstruct historical weighted-average cost. Confirm whether cost
     recalculation/revaluation is required or whether reversals should be
     restricted for costed receipts.
2. **Finished-product valuation**
   - Phase 10 values ingredient stock only. Confirm whether finished goods need
     valuation (for example recipe cost roll-up) in a later phase.
3. **Recipe ownership and drinks permissions**
   - Migration 0019 permits drinks recipes and the admin UI now supports Bakery
     and Drinks selection. Confirm whether drinks cashiers or another role
     should ever manage/view drinks recipes or whether management stays
     admin-only.
4. **Role-filtered alerts and cost visibility**
   - Current implementation hides cost fields from all non-admin roles and
     limits baker/bakery cashier/drinks cashier alert scope by department.
     Confirm if any non-admin role needs restricted cost visibility.
5. **Reversal policy**
   - Current reversible movement types are `purchase_in`, `wastage`, and
     `adjustment`. Confirm whether reversal should expire after a period, require
     dual approval, or be restricted to same-day movements.
6. **Low-stock notification delivery**
   - Alerts are persisted and displayed in-app; email/SMS/push delivery is not
     part of Phase 10.
7. **Inventory categories scope compatibility**
   - Categories are scoped and the UI filters compatible categories when
     assigning ingredients. Confirm final business rules for shared ingredients
     in department-specific categories.

Phase 11 (Admin Dashboard & Reports) and Phase 12 (Testing & Deployment) are
intentionally not started.
