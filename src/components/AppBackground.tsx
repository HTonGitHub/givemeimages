import React from 'react';
import { StyleSheet, View } from 'react-native';
import { Image } from 'expo-image';
import { usePrefs } from '../prefs';

/** 全屏背景：无自定义图片时使用主题底色。 */
export function AppBackground({ backgroundUri }: { backgroundUri: string | null }) {
  const { prefs, theme } = usePrefs();
  const showImage = prefs.backgroundEnabled && !!backgroundUri;

  return (
    <View style={[StyleSheet.absoluteFill, { backgroundColor: theme.background }]}>
      {showImage ? (
        <Image
          source={{ uri: backgroundUri! }}
          style={StyleSheet.absoluteFill}
          contentFit="cover"
          cachePolicy="memory-disk"
        />
      ) : null}
      {showImage ? (
        <View
          style={[
            StyleSheet.absoluteFill,
            { backgroundColor: theme.background, opacity: prefs.backgroundMask / 100 },
          ]}
        />
      ) : null}
    </View>
  );
}
