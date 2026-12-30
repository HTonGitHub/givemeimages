import React from 'react';
import { StyleSheet, Text, TextStyle, View, ViewStyle } from 'react-native';
import { Image } from 'expo-image';
import { imageHeaders } from '../core/http';
import { usePrefs } from '../prefs';

type Props = {
  uri: string;
  style?: ViewStyle;
  contentFit?: 'cover' | 'contain';
  onAspect?: (aspect: number) => void;
  recycleKey?: string;
};

/** 带缓冲占位与失败兜底的网络图片，加载完成后回报真实宽高比。 */
export function RemoteImage({ uri, style, contentFit = 'cover', onAspect, recycleKey }: Props) {
  const { theme } = usePrefs();
  const [failed, setFailed] = React.useState(false);

  React.useEffect(() => {
    setFailed(false);
  }, [uri]);

  return (
    <View style={[styles.container, { backgroundColor: theme.skeleton }, style]}>
      {failed ? (
        <View style={styles.center}>
          <Text style={[styles.placeholder, { color: theme.textSecondary }]}>图片加载失败</Text>
        </View>
      ) : (
        <Image
          source={{ uri, headers: imageHeaders() }}
          style={StyleSheet.absoluteFill}
          contentFit={contentFit}
          transition={120}
          cachePolicy="memory-disk"
          recyclingKey={recycleKey ?? uri}
          onError={() => setFailed(true)}
          onLoad={(event) => {
            const { width, height } = event.source;
            if (onAspect && width > 0 && height > 0) onAspect(width / height);
          }}
        />
      )}
    </View>
  );
}

export const placeholderText: TextStyle = { fontSize: 11 };

const styles = StyleSheet.create({
  container: { overflow: 'hidden' },
  center: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  placeholder: { fontSize: 11 },
});
