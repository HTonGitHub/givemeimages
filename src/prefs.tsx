import AsyncStorage from '@react-native-async-storage/async-storage';
import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { ACCENTS, AppTheme, buildTheme } from './core/theme';

/** 用户偏好：夜间模式、主题色、背景、采集过滤选项。 */
export type PrefsState = {
  nightMode: boolean;
  themeColorIndex: number;
  customThemeColor: number | null;
  recentThemeColors: number[];
  backgroundEnabled: boolean;
  backgroundMask: number;
  filterGif: boolean;
  filterSmall: boolean;
  minImageSize: number;
  autoCrawlFromClipboard: boolean;
};

const DEFAULTS: PrefsState = {
  nightMode: true,
  themeColorIndex: 1,
  customThemeColor: null,
  recentThemeColors: [],
  backgroundEnabled: false,
  backgroundMask: 50,
  filterGif: true,
  filterSmall: true,
  minImageSize: 200,
  autoCrawlFromClipboard: true,
};

export const MAX_RECENT_THEME_COLORS = 11;

const STORAGE_KEY = 'gmi.prefs.v1';

type PrefsApi = {
  prefs: PrefsState;
  theme: AppTheme;
  ready: boolean;
  update: (patch: Partial<PrefsState>) => void;
  addRecentThemeColor: (color: number) => void;
  accentColor: number;
};

const PrefsContext = createContext<PrefsApi | null>(null);

export function PrefsProvider({ children }: { children: React.ReactNode }) {
  const [prefs, setPrefs] = useState<PrefsState>(DEFAULTS);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let mounted = true;
    (async () => {
      try {
        const raw = await AsyncStorage.getItem(STORAGE_KEY);
        if (raw && mounted) {
          const parsed = JSON.parse(raw) as Partial<PrefsState>;
          setPrefs({ ...DEFAULTS, ...parsed });
        }
      } catch {
        // 读取失败时用默认值
      } finally {
        if (mounted) setReady(true);
      }
    })();
    return () => {
      mounted = false;
    };
  }, []);

  useEffect(() => {
    if (!ready) return;
    AsyncStorage.setItem(STORAGE_KEY, JSON.stringify(prefs)).catch(() => undefined);
  }, [prefs, ready]);

  const update = useCallback((patch: Partial<PrefsState>) => {
    setPrefs((prev) => ({ ...prev, ...patch }));
  }, []);

  const addRecentThemeColor = useCallback((color: number) => {
    setPrefs((prev) => {
      const rest = prev.recentThemeColors.filter((item) => item !== color);
      return {
        ...prev,
        recentThemeColors: [color, ...rest].slice(0, MAX_RECENT_THEME_COLORS),
      };
    });
  }, []);

  const accentColor = useMemo(() => {
    if (prefs.customThemeColor !== null) return prefs.customThemeColor;
    const index = Math.min(Math.max(prefs.themeColorIndex, 0), ACCENTS.length - 1);
    return ACCENTS[index].hex;
  }, [prefs.customThemeColor, prefs.themeColorIndex]);

  const theme = useMemo(
    () => buildTheme(accentColor, prefs.nightMode),
    [accentColor, prefs.nightMode]
  );

  const value = useMemo<PrefsApi>(
    () => ({ prefs, theme, ready, update, addRecentThemeColor, accentColor }),
    [prefs, theme, ready, update, addRecentThemeColor, accentColor]
  );

  return <PrefsContext.Provider value={value}>{children}</PrefsContext.Provider>;
}

export function usePrefs(): PrefsApi {
  const context = useContext(PrefsContext);
  if (!context) throw new Error('usePrefs 必须在 PrefsProvider 内使用');
  return context;
}

/** 深色/浅色判断供系统 UI 使用。 */
export function isDarkTheme(theme: AppTheme): boolean {
  return theme.isDark;
}
