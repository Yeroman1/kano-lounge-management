import { AppError } from '../../utils/appError';

export type CanonicalInventoryUnit =
  | 'kg'
  | 'g'
  | 'L'
  | 'ml'
  | 'piece'
  | 'pack'
  | 'bottle';

export const STANDARD_INVENTORY_UNITS: readonly CanonicalInventoryUnit[] = [
  'kg',
  'g',
  'L',
  'ml',
  'piece',
  'pack',
  'bottle',
] as const;

const UNIT_ALIASES: Record<string, CanonicalInventoryUnit> = {
  kg: 'kg',
  kilogram: 'kg',
  kilograms: 'kg',
  g: 'g',
  gram: 'g',
  grams: 'g',
  l: 'L',
  liter: 'L',
  liters: 'L',
  litre: 'L',
  litres: 'L',
  ml: 'ml',
  milliliter: 'ml',
  milliliters: 'ml',
  millilitre: 'ml',
  millilitres: 'ml',
  piece: 'piece',
  pieces: 'piece',
  pc: 'piece',
  pcs: 'piece',
  pack: 'pack',
  packs: 'pack',
  packet: 'pack',
  packets: 'pack',
  bottle: 'bottle',
  bottles: 'bottle',
};

type UnitDimension =
  | { family: 'mass'; toBaseFactor: number }
  | { family: 'volume'; toBaseFactor: number };

const CONVERSION_DIMENSIONS: Record<string, UnitDimension> = {
  g: { family: 'mass', toBaseFactor: 1 },
  kg: { family: 'mass', toBaseFactor: 1000 },
  ml: { family: 'volume', toBaseFactor: 1 },
  L: { family: 'volume', toBaseFactor: 1000 },
};

export function normalizeInventoryUnit(unit: string): string {
  const trimmed = unit.trim();
  if (!trimmed) {
    throw new AppError(
      400,
      'INVALID_UNIT_OF_MEASURE',
      'Unit of measure cannot be empty.',
    );
  }

  return UNIT_ALIASES[trimmed.toLowerCase()] ?? trimmed;
}

export function roundInventoryQuantity(value: number): number {
  return Math.round((value + Number.EPSILON) * 1000) / 1000;
}

export function areUnitsCompatible(fromUnit: string, toUnit: string): boolean {
  const from = normalizeInventoryUnit(fromUnit);
  const to = normalizeInventoryUnit(toUnit);
  if (from.toLowerCase() === to.toLowerCase()) {
    return true;
  }

  const fromDim = CONVERSION_DIMENSIONS[from];
  const toDim = CONVERSION_DIMENSIONS[to];
  return Boolean(fromDim && toDim && fromDim.family === toDim.family);
}

export function compatibleUnitsFor(unit: string): string[] {
  const normalized = normalizeInventoryUnit(unit);
  const dim = CONVERSION_DIMENSIONS[normalized];
  if (!dim) {
    return [normalized];
  }
  return dim.family === 'mass' ? ['kg', 'g'] : ['L', 'ml'];
}

export function convertInventoryQuantity(
  quantity: number,
  fromUnit: string,
  toUnit: string,
): number {
  if (!Number.isFinite(quantity) || quantity < 0) {
    throw new AppError(
      400,
      'INVALID_QUANTITY',
      'Quantity must be zero or positive.',
    );
  }

  const from = normalizeInventoryUnit(fromUnit);
  const to = normalizeInventoryUnit(toUnit);

  if (from.toLowerCase() === to.toLowerCase()) {
    return roundInventoryQuantity(quantity);
  }

  const fromDim = CONVERSION_DIMENSIONS[from];
  const toDim = CONVERSION_DIMENSIONS[to];
  if (!fromDim || !toDim || fromDim.family !== toDim.family) {
    throw new AppError(
      400,
      'INCOMPATIBLE_UNIT_CONVERSION',
      `Incompatible unit conversion from "${fromUnit}" to "${toUnit}".`,
    );
  }

  const baseValue = quantity * fromDim.toBaseFactor;
  return roundInventoryQuantity(baseValue / toDim.toBaseFactor);
}
