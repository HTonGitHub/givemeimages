import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Dimensions,
  Image as RNImage,
  Modal,
  Pressable,
  StyleSheet,
  StatusBar,
  Text,
  View,
} from 'react-native';
import { ImageManipulator, SaveFormat } from 'expo-image-manipulator';
import { Image } from 'expo-image';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  runOnJS,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

type Props = {
  uri: string;
  onCancel: () => void;
  onDone: (croppedUri: string) => void;
};

/** 背景裁剪：沿用大图页的触摸逻辑，按屏幕比例手动缩放与移动。 */
export function CropScreen({ uri, onCancel, onDone }: Props) {
  const { width: screenWidth, height: screenHeight } = Dimensions.get('window');
  const insets = useSafeAreaInsets();
  const [natural, setNatural] = useState<{ width: number; height: number } | null>(null);
  const [saving, setSaving] = useState(false);

  const scale = useSharedValue(1);
  const savedScale = useSharedValue(1);
  const translateX = useSharedValue(0);
  const translateY = useSharedValue(0);
  const savedX = useSharedValue(0);
  const savedY = useSharedValue(0);

  const baseScale = natural
    ? Math.max(screenWidth / natural.width, screenHeight / natural.height)
    : 1;

  useEffect(() => {
    RNImage.getSize(
      uri,
      (width, height) => setNatural({ width, height }),
      () => setNatural({ width: screenWidth, height: screenHeight })
    );
  }, [uri, screenWidth, screenHeight]);

  const clampOffset = useCallback(
    (value: number, size: number, viewport: number, currentScale: number) => {
      const displayed = size * baseScale * currentScale;
      const limit = Math.max(0, (displayed - viewport) / 2);
      return Math.min(limit, Math.max(-limit, value));
    },
    [baseScale]
  );

  const pinch = useMemo(
    () =>
      Gesture.Pinch()
        .onUpdate((event) => {
          const next = savedScale.value * event.scale;
          scale.value = Math.min(Math.max(next, 1), 6);
        })
        .onEnd(() => {
          savedScale.value = scale.value;
          if (natural) {
            const maxX = Math.max(0, (natural.width * baseScale * scale.value - screenWidth) / 2);
            const maxY = Math.max(0, (natural.height * baseScale * scale.value - screenHeight) / 2);
            translateX.value = withTiming(Math.min(maxX, Math.max(-maxX, translateX.value)), {
              duration: 160,
            });
            translateY.value = withTiming(Math.min(maxY, Math.max(-maxY, translateY.value)), {
              duration: 160,
            });
            savedX.value = translateX.value;
            savedY.value = translateY.value;
          }
        }),
    [baseScale, natural, savedScale, savedX, savedY, scale, screenHeight, screenWidth, translateX, translateY]
  );

  const pan = useMemo(
    () =>
      Gesture.Pan()
        .onUpdate((event) => {
          if (!natural) return;
          const maxX = Math.max(0, (natural.width * baseScale * scale.value - screenWidth) / 2);
          const maxY = Math.max(0, (natural.height * baseScale * scale.value - screenHeight) / 2);
          translateX.value = Math.min(maxX, Math.max(-maxX, savedX.value + event.translationX));
          translateY.value = Math.min(maxY, Math.max(-maxY, savedY.value + event.translationY));
        })
        .onEnd(() => {
          savedX.value = translateX.value;
          savedY.value = translateY.value;
        }),
    [baseScale, natural, savedX, savedY, scale, screenHeight, screenWidth, translateX, translateY]
  );

  const gesture = useMemo(() => Gesture.Simultaneous(pinch, pan), [pan, pinch]);

  const animatedStyle = useAnimatedStyle(() => ({
    transform: [
      { translateX: translateX.value },
      { translateY: translateY.value },
      { scale: scale.value },
    ],
  }));

  const confirm = useCallback(async () => {
    if (!natural || saving) return;
    setSaving(true);
    try {
      const currentScale = baseScale * scale.value;
      const displayedWidth = natural.width * currentScale;
      const displayedHeight = natural.height * currentScale;
      const left = (screenWidth - displayedWidth) / 2 + translateX.value;
      const top = (screenHeight - displayedHeight) / 2 + translateY.value;
      const originX = Math.max(0, -left / currentScale);
      const originY = Math.max(0, -top / currentScale);
      const width = Math.min(natural.width - originX, screenWidth / currentScale);
      const height = Math.min(natural.height - originY, screenHeight / currentScale);
      const context = ImageManipulator.manipulate(uri);
      context.crop({
        originX: Math.round(originX),
        originY: Math.round(originY),
        width: Math.max(1, Math.round(width)),
        height: Math.max(1, Math.round(height)),
      });
      const rendered = await context.renderAsync();
      const result = await rendered.saveAsync({ format: SaveFormat.JPEG, compress: 0.9 });
      onDone(result.uri);
    } catch {
      setSaving(false);
    }
  }, [
    baseScale,
    natural,
    onDone,
    saving,
    screenHeight,
    screenWidth,
    scale,
    translateX,
    translateY,
    uri,
  ]);

  return (
    <Modal visible animationType="fade" onRequestClose={onCancel} statusBarTranslucent>
      <View style={styles.root}>
        <StatusBar barStyle="light-content" />
        <GestureDetector gesture={gesture}>
          <View style={styles.stage}>
            {natural ? (
              <Animated.View
                style={[
                  {
                    width: natural.width * baseScale,
                    height: natural.height * baseScale,
                  },
                  animatedStyle,
                ]}
              >
                <Image
                  source={{ uri }}
                  style={StyleSheet.absoluteFill}
                  contentFit="fill"
                  cachePolicy="memory-disk"
                />
              </Animated.View>
            ) : (
              <ActivityIndicator color="#FFFFFF" />
            )}
          </View>
        </GestureDetector>

        <View style={[styles.actions, { paddingBottom: insets.bottom + 18 }]}>
          <Pressable onPress={onCancel} style={[styles.button, styles.cancelButton]}>
            <Text style={styles.cancelText}>取消</Text>
          </Pressable>
          <Pressable
            onPress={() => void confirm()}
            disabled={!natural || saving}
            style={[styles.button, styles.doneButton, { opacity: natural ? 1 : 0.5 }]}
          >
            {saving ? <ActivityIndicator size="small" color="#FFFFFF" /> : null}
            <Text style={styles.doneText}>{saving ? '处理中' : '完成'}</Text>
          </Pressable>
        </View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#000000' },
  stage: { flex: 1, alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  actions: {
    flexDirection: 'row',
    gap: 12,
    paddingHorizontal: 24,
    paddingTop: 16,
    backgroundColor: 'rgba(0,0,0,0.55)',
  },
  button: {
    flex: 1,
    height: 46,
    borderRadius: 23,
    alignItems: 'center',
    justifyContent: 'center',
    flexDirection: 'row',
    gap: 8,
  },
  cancelButton: { backgroundColor: 'rgba(255,255,255,0.16)' },
  cancelText: { color: '#FFFFFF', fontSize: 15, fontWeight: '500' },
  doneButton: { backgroundColor: '#1E88E5' },
  doneText: { color: '#FFFFFF', fontSize: 15, fontWeight: '600' },
});
