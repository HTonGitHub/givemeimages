import React, { useEffect } from 'react';
import { StyleSheet, View } from 'react-native';
import Animated, {
  Easing,
  useAnimatedProps,
  useSharedValue,
  withTiming,
  type SharedValue,
} from 'react-native-reanimated';
import Svg, { Polygon } from 'react-native-svg';

const AnimatedPolygon = Animated.createAnimatedComponent(Polygon);

const STAR_COUNT = 7;
const DURATION = 120;

function starPoints(cx: number, cy: number, radius: number, rotation: number): string {
  'worklet';
  const points: string[] = [];
  for (let i = 0; i < 8; i += 1) {
    const angle = ((rotation + i * 45 - 90) * Math.PI) / 180;
    const r = i % 2 === 0 ? radius : radius * 0.27;
    const px = cx + Math.cos(angle) * r;
    const py = cy + Math.sin(angle) * r;
    points.push(`${px.toFixed(2)},${py.toFixed(2)}`);
  }
  return points.join(' ');
}

type StarProps = {
  progress: SharedValue<number>;
  index: number;
  width: number;
  height: number;
};

function Star({ progress, index, width, height }: StarProps) {
  const animatedProps = useAnimatedProps(() => {
    const p = progress.value;
    const lane = index - (STAR_COUNT - 1) / 2;
    const offset = lane / ((STAR_COUNT - 1) / 2);
    const distanceFromCenter = Math.abs(offset);

    const startX = width * (0.2 + index * 0.1);
    const startY = height * (0.66 + 0.04 * distanceFromCenter);
    const x = startX + offset * 20 * p;
    const lift = 28 + 36 * (1 - distanceFromCenter);
    const y = startY - lift * p + 24 * p * p;
    const radius = (4.2 + 0.8 * (1 - distanceFromCenter)) * (1 - 0.22 * p);
    const rotation = index * 17 + p * 45;
    const fade = 1 - p;
    return {
      points: starPoints(x, y, radius, rotation),
      fillOpacity: 0.96 * fade,
      strokeOpacity: 0.88 * fade,
    };
  });

  return (
    <AnimatedPolygon
      animatedProps={animatedProps}
      fill="#F2BE20"
      stroke="#70520C"
      strokeWidth={0.65}
    />
  );
}

/** 标题上的 7 颗星星：向外抛散、中间抛得更高，全程渐隐，可见约 120ms。 */
export function StarBurst({ trigger }: { trigger: number }) {
  const [size, setSize] = React.useState({ width: 0, height: 0 });
  const progress = useSharedValue(1);

  useEffect(() => {
    progress.value = 0;
    progress.value = withTiming(1, { duration: DURATION, easing: Easing.linear });
  }, [trigger, progress]);

  return (
    <View
      pointerEvents="none"
      style={StyleSheet.absoluteFill}
      onLayout={(event) => {
        const { width, height } = event.nativeEvent.layout;
        if (Math.abs(width - size.width) > 0.5 || Math.abs(height - size.height) > 0.5) {
          setSize({ width, height });
        }
      }}
    >
      {size.width > 0 && size.height > 0 ? (
        <Svg width={size.width} height={size.height}>
          {Array.from({ length: STAR_COUNT }, (_, index) => (
            <Star
              key={index}
              index={index}
              progress={progress}
              width={size.width}
              height={size.height}
            />
          ))}
        </Svg>
      ) : null}
    </View>
  );
}
