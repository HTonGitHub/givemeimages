export type AppTheme = {
  accent: string;
  accentSoft: string;
  isDark: boolean;
  background: string;
  surface: string;
  surfaceElevated: string;
  textPrimary: string;
  textSecondary: string;
  divider: string;
  fieldFill: string;
  scrim: string;
  skeleton: string;
};

export type Accent = { name: string; hex: number };

/** 与 Android ThemeManager.accentColors 一致。 */
export const ACCENTS: Accent[] = [
  { name: '蓝', hex: 0x1e88e5 },
  { name: '绿', hex: 0x07c160 },
  { name: '紫', hex: 0x7c4dff },
  { name: '橙', hex: 0xff6d00 },
  { name: '红', hex: 0xe53935 },
  { name: '粉', hex: 0xd81b60 },
  { name: '青', hex: 0x00897b },
  { name: '天青', hex: 0x00838f },
  { name: '靛', hex: 0x3949ab },
  { name: '柠檬', hex: 0x689f38 },
  { name: '琥珀', hex: 0xf9a825 },
  { name: '石板', hex: 0x546e7a },
];

export function hexToRgb(hex: number): { r: number; g: number; b: number } {
  return {
    r: (hex >> 16) & 0xff,
    g: (hex >> 8) & 0xff,
    b: hex & 0xff,
  };
}

export function hexToCss(hex: number): string {
  return `#${(hex & 0xffffff).toString(16).padStart(6, '0').toUpperCase()}`;
}

export function withAlpha(hex: number, alpha: number): string {
  const { r, g, b } = hexToRgb(hex);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

export function cssToHex(css: string): number | null {
  const value = css.trim().replace('#', '');
  if (/^[0-9a-fA-F]{6}$/.test(value)) return parseInt(value, 16);
  if (/^[0-9a-fA-F]{3}$/.test(value)) {
    const expanded = value
      .split('')
      .map((ch) => ch + ch)
      .join('');
    return parseInt(expanded, 16);
  }
  return null;
}

export function buildTheme(accentHex: number, isDark: boolean): AppTheme {
  return {
    accent: hexToCss(accentHex),
    accentSoft: withAlpha(accentHex, isDark ? 0.28 : 0.16),
    isDark,
    background: isDark ? '#303030' : '#F7F7F7',
    surface: isDark ? '#3A3A3A' : '#FFFFFF',
    surfaceElevated: isDark ? '#454545' : '#FFFFFF',
    textPrimary: isDark ? '#FFFFFF' : '#1C1B1F',
    textSecondary: isDark ? 'rgba(255,255,255,0.70)' : '#49454F',
    divider: isDark ? 'rgba(255,255,255,0.12)' : 'rgba(0,0,0,0.08)',
    fieldFill: isDark ? '#3A3A3A' : '#FFFFFF',
    scrim: isDark ? 'rgba(0,0,0,0.55)' : 'rgba(0,0,0,0.35)',
    skeleton: isDark ? '#3A3A3A' : '#EDEDF0',
  };
}

/** 11 个色槽：最近使用的自定义色置前，预设色去重补足。 */
export function buildColorSlots(recent: number[], max = 11): number[] {
  const hexes: number[] = [];
  const seen = new Set<number>();
  for (const color of recent) {
    if (seen.has(color)) continue;
    hexes.push(color);
    seen.add(color);
  }
  for (const accent of ACCENTS) {
    if (hexes.length >= max) break;
    if (seen.has(accent.hex)) continue;
    hexes.push(accent.hex);
    seen.add(accent.hex);
  }
  return hexes.slice(0, max);
}

/** hsv(0~360, 0~1, 0~1) → 0xRRGGBB */
export function hsvToHex(h: number, s: number, v: number): number {
  const c = v * s;
  const hp = (h % 360) / 60;
  const x = c * (1 - Math.abs((hp % 2) - 1));
  let r = 0;
  let g = 0;
  let b = 0;
  if (hp >= 0 && hp < 1) [r, g, b] = [c, x, 0];
  else if (hp < 2) [r, g, b] = [x, c, 0];
  else if (hp < 3) [r, g, b] = [0, c, x];
  else if (hp < 4) [r, g, b] = [0, x, c];
  else if (hp < 5) [r, g, b] = [x, 0, c];
  else [r, g, b] = [c, 0, x];
  const m = v - c;
  const to = (value: number) => Math.round(Math.min(1, Math.max(0, value + m)) * 255);
  return (to(r) << 16) | (to(g) << 8) | to(b);
}
