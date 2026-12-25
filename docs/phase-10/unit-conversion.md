# Phase 10 Unit Conversion

Supported canonical units (`normalizeInventoryUnit`):

| Family | Units | Base factor |
| --- | --- | --- |
| Mass | `kg` (1000 g), `g` (1 g) | grams |
| Volume | `L` (1000 ml), `ml` (1 ml) | milliliters |
| Count/package | `piece`, `pack`, `bottle` | not convertible across families |

Common aliases such as `kilogram`, `litre`, `l`, `pcs`, and `bottles` normalize
to the canonical unit (for example `l`/`litre` -> `L`).

## Behavior

- Receiving may specify an input unit different from the ingredient's base unit
  when both belong to the same convertible family. The RPC stores the entered
  quantity/unit and converts to the ingredient base unit for stock.
- Mass units convert only to mass units; volume units convert only to volume
  units; count/package units are not convertible to mass or volume. Incompatible
  conversions raise an error mapped to `INCOMPATIBLE_UNIT_CONVERSION`.
- Ingredient creation/update accepts only the standard canonical units.
- Changing an ingredient's unit of measure is blocked when stock is on hand or
  any movement exists for that ingredient (`INGREDIENT_UNIT_CHANGE_BLOCKED`) to
  avoid corrupting historical balances.
- Quantities are rounded to three decimal places; monetary values use two
  decimal places in API validation/display.

## Examples

- Receiving 500 `g` for an ingredient tracked in `kg` increases stock by
  `0.5 kg`.
- Receiving 2 `L` for an ingredient tracked in `ml` increases stock by
  `2000 ml`.
- Receiving `kg` for a `piece`-tracked ingredient is rejected.
