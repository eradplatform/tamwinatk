export interface DefaultGroceryUnit {
  code: string;
  name: string;
  nameAr: string;
  symbol: string;
  isFractional: boolean;
}

/**
 * 7 canonical grocery units of measure seeded for every tenant company.
 */
export const DEFAULT_GROCERY_UNITS: DefaultGroceryUnit[] = [
  { code: 'PCS', name: 'Piece', nameAr: 'قطعة', symbol: 'pcs', isFractional: false },
  { code: 'BOX', name: 'Box', nameAr: 'علبة', symbol: 'box', isFractional: false },
  { code: 'CTN', name: 'Carton', nameAr: 'كرتون', symbol: 'ctn', isFractional: false },
  { code: 'KG', name: 'Kilogram', nameAr: 'كيلوجرام', symbol: 'kg', isFractional: true },
  { code: 'G', name: 'Gram', nameAr: 'جرام', symbol: 'g', isFractional: true },
  { code: 'L', name: 'Liter', nameAr: 'لتر', symbol: 'L', isFractional: true },
  { code: 'ML', name: 'Milliliter', nameAr: 'ملليلتر', symbol: 'ml', isFractional: true },
];
