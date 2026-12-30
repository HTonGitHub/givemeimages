import React, { useCallback, useMemo, useState } from 'react';
import {
  Dimensions,
  FlatList,
  Modal,
  Pressable,
  StyleSheet,
  Text,
  View,
  type NativeScrollEvent,
  type NativeSyntheticEvent,
} from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  runOnJS,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { Image } from 'expo-image';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { imageHeaders } from '../core/http';
import type { ImageItem } from '../useHomeModel';

type Props = {
  items: ImageItem[];
  startIndex: number;
  onClose: () => void;
};

export function ViewerScreen({ items, startIndex, onClose }: Props) {
  const { width } = Dimensions.get('window');
  const insets = useSafeAreaInsets();
  const [index, setIndex] = useState(Math.max(0, Math.min(startIndex, items.length - 1)));
  const [zoomed, setZoomed] = useState(false);

  const handleMomentumEnd = useCallback(
    (event: NativeSyntheticEvent<NativeScrollEvent>) => {
      const next = Math.round(event.nativeEvent.contentOffset.x / width);
      setIndex(Math.max(0, Math.min(next, items.length - 1)));
    },
    [items.length, width]
  );

  const data = useMemo(() => items, [items]);

  return (
    <Modal visible animationType="fade" onRequestClose={onClose} statusBarTranslucent>
      <View style={styles.root}>
        <FlatList
          data={data}
          keyExtractor={(item) => `${item.id}`}
          horizontal
          pagingEnabled
          scrollEnabled={!zoomed}
          showsHorizontalScrollIndicator={false}
          initialScrollIndex={index}
          getItemLayout={(_, itemIndex) => ({
            length: width,
            offset: width * itemIndex,
            index: itemIndex,
          })}
          onMomentumScrollEnd={handleMomentumEnd}
          renderItem={({ item }) => (
            <View style={{ width }}>
              <ZoomableImage
                uri={item.url}
                width={width}
                onZoomChange={setZoomed}
                onSingleTap={onClose}
              />
            </View>
          )}
        />

        <View style={[styles.chrome, { paddingTop: insets.top + 8 }]} pointerEvents="box-none">
          <Pressable onPress={onClose} hitSlop={12} style={styles.closeButton}>
            <Text style={styles.closeIcon}>✕</Text>
          </Pressable>
          <View style={styles.counter}>
            <Text style={styles.counterText}>
              {index + 1} / {items.length}
            </Text>
          </View>
        </View>
      </View>
    </Modal>
  );
}

type ZoomProps = {
  uri: string;
  width: number;
  onZoomChange: (zoomed: boolean) => void;
  onSingleTap: () => void;
};

function ZoomableImage({ uri, width, onZoomChange, onSingleTap }: ZoomProps) {
  const scale = useSharedValue(1);
  const savedScale = useSharedValue(1);
  const offsetX = useSharedValue(0);
  const offsetY = useSharedValue(0);
  const savedX = useSharedValue(0);
  const savedY = useSharedValue(0);

  const animatedStyle = useAnimatedStyle(() => ({
    transform: [
      { translateX: offsetX.value },
      { translateY: offsetY.value },
      { scale: scale.value },
    ],
  }));

  const pinch = useMemo(
    () =>
      Gesture.Pinch()
        .onUpdate((event) => {
          const next = savedScale.value * event.scale;
          scale.value = Math.min(Math.max(next, 1), 5);
        })
        .onEnd(() => {
          if (scale.value <= 1.02) {
            scale.value = withTiming(1, { duration: 180 });
            savedScale.value = 1;
            offsetX.value = withTiming(0, { duration: 180 });
            offsetY.value = withTiming(0, { duration: 180 });
            savedX.value = 0;
            savedY.value = 0;
            runOnJS(onZoomChange)(false);
          } else {
            savedScale.value = scale.value;
            runOnJS(onZoomChange)(true);
          }
        }),
    [offsetX, offsetY, onZoomChange, savedScale, savedX, savedY, scale]
  );

  const pan = useMemo(
    () =>
      Gesture.Pan()
        .onUpdate((event) => {
          if (scale.value <= 1.01) return;
          offsetX.value = savedX.value + event.translationX;
          offsetY.value = savedY.value + event.translationY;
        })
        .onEnd(() => {
          if (scale.value <= 1.01) return;
          savedX.value = offsetX.value;
          savedY.value = offsetY.value;
        }),
    [offsetX, offsetY, savedX, savedY, scale]
  );

  const doubleTap = useMemo(
    () =>
      Gesture.Tap()
        .numberOfTaps(2)
        .onEnd(() => {
          if (scale.value > 1.01) {
            scale.value = withTiming(1, { duration: 200 });
            savedScale.value = 1;
            offsetX.value = withTiming(0, { duration: 200 });
            offsetY.value = withTiming(0, { duration: 200 });
            savedX.value = 0;
            savedY.value = 0;
            runOnJS(onZoomChange)(false);
          } else {
            scale.value = withTiming(2, { duration: 200 });
            savedScale.value = 2;
            runOnJS(onZoomChange)(true);
          }
        }),
    [offsetX, offsetY, onZoomChange, savedScale, savedX, savedY, scale]
  );

  const singleTap = useMemo(
    () =>
      Gesture.Tap()
        .numberOfTaps(1)
        .onEnd(() => {
          runOnJS(onSingleTap)();
        }),
    [onSingleTap]
  );

  const composed = useMemo(
    () => Gesture.Simultaneous(Gesture.Exclusive(doubleTap, singleTap), pinch, pan),
    [doubleTap, pan, pinch, singleTap]
  );

  return (
    <GestureDetector gesture={composed}>
      <View style={[styles.page, { width }]}>
        <Animated.View style={[styles.page, animatedStyle]}>
          <Image
            source={{ uri, headers: imageHeaders() }}
            style={StyleSheet.absoluteFill}
            contentFit="contain"
            cachePolicy="memory-disk"
          />
        </Animated.View>
      </View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#000000' },
  page: { flex: 1, backgroundColor: '#000000' },
  chrome: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    bottom: 0,
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: 16,
  },
  closeButton: {
    width: 40,
    height: 40,
    borderRadius: 20,
    backgroundColor: 'rgba(0,0,0,0.35)',
    alignItems: 'center',
    justifyContent: 'center',
  },
  closeIcon: { color: '#FFFFFF', fontSize: 16, fontWeight: '600' },
  counter: {
    height: 30,
    borderRadius: 15,
    paddingHorizontal: 12,
    backgroundColor: 'rgba(0,0,0,0.35)',
    alignItems: 'center',
    justifyContent: 'center',
  },
  counterText: { color: '#FFFFFF', fontSize: 13, fontWeight: '500' },
});
