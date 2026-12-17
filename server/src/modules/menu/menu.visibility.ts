import { UserRole } from '../auth/auth.service';
import { Department } from './menu.types';

export interface ProductVisibility {
  requireActive: boolean;
  requireAvailable: boolean;
  departments: Department[] | null;
}

export interface CategoryVisibility {
  requireActive: boolean;
  departments: Department[] | null;
}

/**
 * Centralized role visibility rules. Every menu read uses the same product ids;
 * this only scopes which subset of the central catalog a role may see.
 */
export function productVisibilityForRole(role: UserRole): ProductVisibility {
  switch (role) {
    case 'admin':
      return { requireActive: false, requireAvailable: false, departments: null };
    case 'waiter':
      return { requireActive: true, requireAvailable: true, departments: null };
    case 'baker':
    case 'bakery_cashier':
      return {
        requireActive: true,
        requireAvailable: false,
        departments: ['bakery'],
      };
    case 'drinks_cashier':
      return {
        requireActive: true,
        requireAvailable: false,
        departments: ['drinks'],
      };
  }
}

export function categoryVisibilityForRole(role: UserRole): CategoryVisibility {
  switch (role) {
    case 'admin':
      return { requireActive: false, departments: null };
    case 'waiter':
      return { requireActive: true, departments: null };
    case 'baker':
    case 'bakery_cashier':
      return { requireActive: true, departments: ['bakery'] };
    case 'drinks_cashier':
      return { requireActive: true, departments: ['drinks'] };
  }
}

/** Escapes LIKE/ILIKE wildcard characters so user search input is literal. */
export function escapeLikePattern(value: string): string {
  return value.replace(/[\\%_]/g, (match) => `\\${match}`);
}
