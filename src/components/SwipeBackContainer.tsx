import React from 'react';
import { Dimensions, StyleSheet } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  runOnJS,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';

const EDGE_WIDTH = 36;
const TRIGGER_DISTANCE = 90;
const TRIGGER_VELOCITY = 800;

type Props = {
  onBack: () => void;
  children: React.ReactNode;
};

/** iOS 风格：从屏幕左边缘向右滑返回。 */
export function SwipeBackContainer({ onBack, children }: Props) {
  const { width } = Dimensions.get('window');
  const translateX = useSharedValue(0);
  const fromEdge = useSharedValue(0);

  const gesture = React.useMemo(
    () =>
      Gesture.Pan()
        .activeOffsetX([-8, 8])
        .failOffsetY([-30, 30])
        .onBegin((event) => {
          fromEdge.value = event.x <= EDGE_WIDTH ? 1 : 0;
        })
        .onUpdate((event) => {
          if (fromEdge.value !== 1) return;
          translateX.value = Math.max(0, event.translationX);
        })
        .onEnd((event) => {
          if (fromEdge.value !== 1) return;
          const shouldBack =
            event.translationX > TRIGGER_DISTANCE || event.velocityX > TRIGGER_VELOCITY;
          if (shouldBack) {
            translateX.value = withTiming(width, { duration: 180 }, (finished) => {
              if (finished) runOnJS(onBack)();
            });
          } else {
            translateX.value = withTiming(0, { duration: 160 });
          }
        }),
    [fromEdge, onBack, translateX, width]
  );

  const animatedStyle = useAnimatedStyle(() => ({
    transform: [{ translateX: translateX.value }],
  }));

  return (
    <GestureDetector gesture={gesture}>
      <Animated.View style={[styles.root, animatedStyle]}>{children}</Animated.View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
});
