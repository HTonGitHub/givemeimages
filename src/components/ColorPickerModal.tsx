import React, { useMemo, useRef, useState } from 'react';
import { Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import { hexToCss, hsvToHex, withAlpha } from '../core/theme';
import { usePrefs } from '../prefs';

type Props = {
  visible: boolean;
  initial: number;
  onCancel: () => void;
  onPick: (hex: number) => void;
};

function hexToHsv(hex: number): { h: number; s: number; v: number } {
  const r = ((hex >> 16) & 0xff) / 255;
  const g = ((hex >> 8) & 0xff) / 255;
  const b = (hex & 0xff) / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const delta = max - min;
  let h = 0;
  if (delta > 0) {
    if (max === r) h = 60 * (((g - b) / delta) % 6);
    else if (max === g) h = 60 * ((b - r) / delta + 2);
    else h = 60 * ((r - g) / delta + 4);
  }
  if (h < 0) h += 360;
  return { h, s: max === 0 ? 0 : delta / max, v: max };
}

/** 取色浮窗：色相条 + 明度/饱和度面板。 */
export function ColorPickerModal({ visible, initial, onCancel, onPick }: Props) {
  const { theme } = usePrefs();
  const initialHsv = useMemo(() => hexToHsv(initial), [initial]);
  const [hue, setHue] = useState(initialHsv.h);
  const [sat, setSat] = useState(initialHsv.s);
  const [val, setVal] = useState(initialHsv.v);

  const areaSize = useRef({ width: 1, height: 1 });
  const hueSize = useRef({ width: 1 });
  const [areaLayout, setAreaLayout] = useState({ width: 0, height: 0 });
  const [hueWidth, setHueWidth] = useState(0);

  const current = hsvToHex(hue, sat, val);

  const areaGesture = useMemo(
    () =>
      Gesture.Pan()
        .minDistance(0)
        .runOnJS(true)
        .onBegin((event) => updateArea(event.x, event.y))
        .onUpdate((event) => updateArea(event.x, event.y)),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    []
  );

  const hueGesture = useMemo(
    () =>
      Gesture.Pan()
        .minDistance(0)
        .runOnJS(true)
        .onBegin((event) => updateHue(event.x))
        .onUpdate((event) => updateHue(event.x)),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    []
  );

  function updateArea(x: number, y: number) {
    setSat(Math.min(1, Math.max(0, x / areaSize.current.width)));
    setVal(Math.min(1, Math.max(0, 1 - y / areaSize.current.height)));
  }

  function updateHue(x: number) {
    setHue(Math.min(360, Math.max(0, (x / hueSize.current.width) * 360)));
  }

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={onCancel}>
      <Pressable style={styles.backdrop} onPress={onCancel}>
        <Pressable
          style={[styles.sheet, { backgroundColor: theme.surface }]}
          onPress={(event) => event.stopPropagation()}
        >
          <Text style={[styles.title, { color: theme.textPrimary }]}>自定义主题色</Text>

          <GestureDetector gesture={areaGesture}>
            <View
              style={styles.area}
              onLayout={(event) => {
                const { width, height } = event.nativeEvent.layout;
                setAreaLayout({ width, height });
                areaSize.current = { width, height };
              }}
            >
              <View style={[StyleSheet.absoluteFill, { backgroundColor: `hsl(${Math.round(hue)}, 100%, 50%)` }]} />
              <LinearGradient
                colors={['rgba(255,255,255,1)', 'rgba(255,255,255,0)']}
                start={{ x: 0, y: 0.5 }}
                end={{ x: 1, y: 0.5 }}
                style={StyleSheet.absoluteFill}
              />
              <LinearGradient
                colors={['rgba(0,0,0,0)', 'rgba(0,0,0,1)']}
                start={{ x: 0.5, y: 0 }}
                end={{ x: 0.5, y: 1 }}
                style={StyleSheet.absoluteFill}
              />
              <View
                pointerEvents="none"
                style={[
                  styles.areaThumb,
                  {
                    left: sat * (areaLayout.width || 0) - 9,
                    top: (1 - val) * (areaLayout.height || 0) - 9,
                    borderColor: '#FFFFFF',
                  },
                ]}
              />
            </View>
          </GestureDetector>

          <GestureDetector gesture={hueGesture}>
            <View
              style={styles.hueBar}
              onLayout={(event) => {
                const { width } = event.nativeEvent.layout;
                hueSize.current = { width };
                setHueWidth(width);
              }}
            >
              <LinearGradient
                colors={['#FF0000', '#FFFF00', '#00FF00', '#00FFFF', '#0000FF', '#FF00FF', '#FF0000']}
                start={{ x: 0, y: 0.5 }}
                end={{ x: 1, y: 0.5 }}
                style={StyleSheet.absoluteFill}
              />
              <View
                pointerEvents="none"
                style={[
                  styles.hueThumb,
                  { left: (hue / 360) * hueWidth - 8, backgroundColor: hexToCss(current) },
                ]}
              />
            </View>
          </GestureDetector>

          <View style={styles.previewRow}>
            <View style={[styles.preview, { backgroundColor: hexToCss(current) }]} />
            <Text style={[styles.hex, { color: theme.textSecondary }]}>
              {hexToCss(current)}
            </Text>
          </View>

          <View style={styles.buttonRow}>
            <Pressable
              onPress={onCancel}
              style={[styles.button, { backgroundColor: theme.divider }]}
            >
              <Text style={[styles.buttonText, { color: theme.textSecondary }]}>取消</Text>
            </Pressable>
            <Pressable
              onPress={() => onPick(current)}
              style={[styles.button, { backgroundColor: withAlpha(current, 0.9) }]}
            >
              <Text style={[styles.buttonText, { color: '#FFFFFF' }]}>使用</Text>
            </Pressable>
          </View>
        </Pressable>
      </Pressable>
    </Modal>
  );
}

const styles = StyleSheet.create({
  backdrop: {
    flex: 1,
    backgroundColor: 'rgba(0,0,0,0.35)',
    justifyContent: 'flex-end',
  },
  sheet: {
    borderTopLeftRadius: 24,
    borderTopRightRadius: 24,
    padding: 20,
    paddingBottom: 34,
    gap: 14,
  },
  title: { fontSize: 16, fontWeight: '600' },
  area: { height: 200, borderRadius: 14, overflow: 'hidden' },
  areaThumb: {
    position: 'absolute',
    width: 18,
    height: 18,
    borderRadius: 9,
    borderWidth: 2,
  },
  hueBar: { height: 22, borderRadius: 11, overflow: 'hidden', justifyContent: 'center' },
  hueThumb: {
    position: 'absolute',
    width: 16,
    height: 16,
    borderRadius: 8,
    borderWidth: 2,
    borderColor: '#FFFFFF',
  },
  previewRow: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  preview: { width: 32, height: 32, borderRadius: 16 },
  hex: { fontSize: 13, fontWeight: '500' },
  buttonRow: { flexDirection: 'row', gap: 12 },
  button: { flex: 1, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center' },
  buttonText: { fontSize: 15, fontWeight: '600' },
});
