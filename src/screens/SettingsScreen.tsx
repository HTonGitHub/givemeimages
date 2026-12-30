import React, { useMemo, useState } from 'react';
import {
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  View,
  type LayoutChangeEvent,
} from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { AppBackground } from '../components/AppBackground';
import { ColorPickerModal } from '../components/ColorPickerModal';
import { buildColorSlots, hexToCss } from '../core/theme';
import { usePrefs } from '../prefs';

type Props = {
  backgroundUri: string | null;
  onBack: () => void;
  onPickBackground: () => void;
  onClearBackground: () => void;
};

export function SettingsScreen({ backgroundUri, onBack, onPickBackground, onClearBackground }: Props) {
  const { prefs, theme, update, addRecentThemeColor, accentColor } = usePrefs();
  const insets = useSafeAreaInsets();
  const [pickerVisible, setPickerVisible] = useState(false);

  const slots = useMemo(
    () => buildColorSlots(prefs.recentThemeColors, 11),
    [prefs.recentThemeColors]
  );

  const selectColor = (hex: number) => {
    const presetIndex = buildColorSlots([], 11).indexOf(hex);
    if (presetIndex >= 0) {
      update({ customThemeColor: null, themeColorIndex: presetIndex });
    } else {
      update({ customThemeColor: hex });
    }
    addRecentThemeColor(hex);
  };

  return (
    <View style={styles.root}>
      <AppBackground backgroundUri={backgroundUri} />

      <View style={[styles.header, { paddingTop: insets.top + 4 }]}>
        <Pressable onPress={onBack} hitSlop={10} style={styles.backButton}>
          <Text style={[styles.backIcon, { color: theme.textPrimary }]}>‹</Text>
        </Pressable>
        <Text style={[styles.headerTitle, { color: theme.textPrimary }]}>设置</Text>
      </View>

      <ScrollView
        contentContainerStyle={[styles.content, { paddingBottom: insets.bottom + 28 }]}
        showsVerticalScrollIndicator={false}
      >
        <Card>
          <Row title="夜间模式">
            <Switch
              value={prefs.nightMode}
              onValueChange={(value) => update({ nightMode: value })}
              trackColor={{ true: theme.accent, false: undefined }}
            />
          </Row>
        </Card>

        <Card>
          <Text style={[styles.cardTitle, { color: theme.textPrimary }]}>主题色</Text>
          <View style={styles.colorGrid}>
            {slots.map((hex) => {
              const active = accentColor === hex;
              return (
                <Pressable
                  key={hex}
                  onPress={() => selectColor(hex)}
                  style={[
                    styles.colorDot,
                    { backgroundColor: hexToCss(hex) },
                    active ? { borderColor: theme.textPrimary, borderWidth: 2 } : null,
                  ]}
                />
              );
            })}
            <Pressable
              onPress={() => setPickerVisible(true)}
              style={[styles.colorDot, styles.customDot, { borderColor: theme.textSecondary }]}
            >
              <Text style={{ color: theme.textSecondary, fontSize: 16, fontWeight: '600' }}>+</Text>
            </Pressable>
          </View>
          <Text style={[styles.hint, { color: theme.textSecondary }]}>
            最近使用的颜色排在最前，最多 11 个；新颜色会顶掉最后一个。
          </Text>
        </Card>

        <Card>
          <Text style={[styles.cardTitle, { color: theme.textPrimary }]}>自定义背景</Text>
          <View style={styles.backgroundRow}>
            {backgroundUri ? (
              <Pressable
                onPress={onClearBackground}
                style={[styles.ghostButton, { backgroundColor: theme.divider }]}
              >
                <Text style={[styles.ghostText, { color: theme.textSecondary }]}>回到默认</Text>
              </Pressable>
            ) : null}
            <Pressable
              onPress={onPickBackground}
              style={[styles.ghostButton, { backgroundColor: theme.accentSoft }]}
            >
              <Text style={[styles.ghostText, { color: theme.accent }]}>选择图片</Text>
            </Pressable>
          </View>

          {backgroundUri ? (
            <View style={styles.sliderRow}>
              <Text style={[styles.sliderLabel, { color: theme.textSecondary }]}>背景透明度</Text>
              <InlineSlider
                value={prefs.backgroundMask}
                min={10}
                max={90}
                color={theme.accent}
                onChange={(value) => update({ backgroundMask: Math.round(value) })}
              />
            </View>
          ) : null}
        </Card>

        <Card>
          <Row title="过滤 GIF 动图">
            <Switch
              value={prefs.filterGif}
              onValueChange={(value) => update({ filterGif: value })}
              trackColor={{ true: theme.accent, false: undefined }}
            />
          </Row>
          <Row title="过滤小图（头像 / Logo / 二维码）">
            <Switch
              value={prefs.filterSmall}
              onValueChange={(value) => update({ filterSmall: value })}
              trackColor={{ true: theme.accent, false: undefined }}
            />
          </Row>
          <Row title="自动识别剪贴板中的新链接">
            <Switch
              value={prefs.autoCrawlFromClipboard}
              onValueChange={(value) => update({ autoCrawlFromClipboard: value })}
              trackColor={{ true: theme.accent, false: undefined }}
            />
          </Row>
        </Card>

        <Card>
          <Text style={[styles.cardTitle, { color: theme.textPrimary }]}>关于</Text>
          <Text style={[styles.aboutText, { color: theme.textSecondary }]}>
            这一版先做给老婆试用，存图万岁！
          </Text>
        </Card>
      </ScrollView>

      <ColorPickerModal
        visible={pickerVisible}
        initial={prefs.customThemeColor ?? accentColor}
        onCancel={() => setPickerVisible(false)}
        onPick={(hex) => {
          setPickerVisible(false);
          update({ customThemeColor: hex });
          addRecentThemeColor(hex);
        }}
      />
    </View>
  );
}

function Card({ children }: { children: React.ReactNode }) {
  const { theme } = usePrefs();
  return (
    <View style={[styles.card, { backgroundColor: theme.surface }]}>{children}</View>
  );
}

function Row({ title, children }: { title: string; children: React.ReactNode }) {
  const { theme } = usePrefs();
  return (
    <View style={styles.row}>
      <Text style={[styles.rowTitle, { color: theme.textPrimary }]}>{title}</Text>
      {children}
    </View>
  );
}

type SliderProps = {
  value: number;
  min: number;
  max: number;
  color: string;
  onChange: (value: number) => void;
};

function InlineSlider({ value, min, max, color, onChange }: SliderProps) {
  const { theme } = usePrefs();
  const [width, setWidth] = useState(0);
  const ratio = Math.min(1, Math.max(0, (value - min) / (max - min)));

  const update = (x: number) => {
    if (width <= 0) return;
    const clamped = Math.min(1, Math.max(0, x / width));
    onChange(min + clamped * (max - min));
  };

  const gesture = useMemo(
    () =>
      Gesture.Pan()
        .minDistance(0)
        .runOnJS(true)
        .onBegin((event) => update(event.x))
        .onUpdate((event) => update(event.x)),
    [width, min, max]
  );

  return (
    <GestureDetector gesture={gesture}>
      <View
        style={styles.sliderTrack}
        onLayout={(event: LayoutChangeEvent) => setWidth(event.nativeEvent.layout.width)}
      >
        <View style={[styles.sliderRail, { backgroundColor: theme.divider }]} />
        <View style={[styles.sliderFill, { backgroundColor: color, width: width * ratio }]} />
        <View
          style={[
            styles.sliderThumb,
            { backgroundColor: color, left: Math.max(0, width * ratio - 10) },
          ]}
        />
      </View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
  header: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 12,
    paddingVertical: 8,
  },
  backButton: { width: 40, height: 40, alignItems: 'center', justifyContent: 'center' },
  backIcon: { fontSize: 30, lineHeight: 34, marginTop: -4 },
  headerTitle: { fontSize: 20, fontWeight: '700' },
  content: { paddingHorizontal: 16, paddingTop: 6, paddingBottom: 32, gap: 14 },
  card: { borderRadius: 18, padding: 16, gap: 12 },
  cardTitle: { fontSize: 15, fontWeight: '600' },
  row: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  rowTitle: { fontSize: 14 },
  colorGrid: { flexDirection: 'row', flexWrap: 'wrap', gap: 14 },
  colorDot: {
    width: 34,
    height: 34,
    borderRadius: 17,
    borderWidth: 1,
    borderColor: 'rgba(0,0,0,0.08)',
  },
  customDot: {
    backgroundColor: 'transparent',
    borderWidth: 1.5,
    borderStyle: 'dashed',
    alignItems: 'center',
    justifyContent: 'center',
  },
  hint: { fontSize: 11, lineHeight: 16 },
  backgroundRow: { flexDirection: 'row', gap: 12 },
  ghostButton: {
    height: 38,
    borderRadius: 19,
    paddingHorizontal: 16,
    alignItems: 'center',
    justifyContent: 'center',
  },
  ghostText: { fontSize: 14, fontWeight: '500' },
  sliderRow: { flexDirection: 'row', alignItems: 'center', gap: 12 },
  sliderLabel: { fontSize: 13 },
  sliderTrack: { flex: 1, height: 34, justifyContent: 'center' },
  sliderRail: { position: 'absolute', left: 0, right: 0, height: 4, borderRadius: 2 },
  sliderFill: { position: 'absolute', left: 0, height: 4, borderRadius: 2 },
  sliderThumb: { position: 'absolute', width: 20, height: 20, borderRadius: 10 },
  aboutText: { fontSize: 12 },
});
