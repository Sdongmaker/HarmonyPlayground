export class AppColors {
  static readonly primary: string = '#007AFF';
  static readonly primaryStrong: string = '#0057B8';
  static readonly primarySoft: string = '#EAF3FF';
  static readonly surface: string = '#FFFFFF';
  static readonly background: string = '#F2F2F7';
  static readonly border: string = '#DADAE0';
  static readonly textPrimary: string = '#111827';
  static readonly textSecondary: string = '#6B7280';
  static readonly textTertiary: string = '#8E8E93';
  static readonly disabledSurface: string = '#F3F4F6';
  static readonly disabledText: string = '#A1A1AA';
  static readonly blue: string = '#007AFF';
  static readonly green: string = '#34C759';
  static readonly orange: string = '#FF9500';
  static readonly purple: string = '#AF52DE';
}

export class AppRadius {
  static readonly sm: number = 14;
  static readonly md: number = 18;
  static readonly lg: number = 22;
  static readonly xl: number = 28;
}

export class AppSpacing {
  static readonly xs: number = 4;
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly xl: number = 20;
}

export function getScoreTint(color: string): string {
  if (color === AppColors.green) {
    return '#E5F7EE';
  }
  if (color === AppColors.blue) {
    return '#E8F1FE';
  }
  if (color === AppColors.orange) {
    return '#FFF3DA';
  }
  return '#F0EEFA';
}
