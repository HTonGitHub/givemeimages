import React from 'react';
import { ActivityIndicator, StyleSheet, Text, View } from 'react-native';
import { RemoteImage } from './RemoteImage';
import { usePrefs } from '../prefs';
import type { LinkPreview } from '../core/linkPreview';

type Props = {
  preview: LinkPreview | null;
  sourceName: string;
  isLoading: boolean;
};

/** 链接预览卡：读取期间保留底部来源与来源名称。 */
export function LinkPreviewCard({ preview, sourceName, isLoading }: Props) {
  const { theme } = usePrefs();

  const titleText = preview && preview.title ? preview.title : isLoading ? '正在读取链接内容…' : '链接内容';
  const descriptionText = preview && preview.description ? preview.description : ' ';
  const sourceIcon = preview?.isXiaohongshu ? '📕' : sourceName.includes('微信') ? '💬' : '🌐';

  return (
    <View style={[styles.card, { backgroundColor: theme.surface, borderColor: theme.divider }]}>
      <View style={styles.topRow}>
        <View style={{ width: 68, height: 68, borderRadius: 12, overflow: 'hidden' }}>
          {preview?.thumbnailURL ? (
            <RemoteImage uri={preview.thumbnailURL} style={{ width: 68, height: 68 }} />
          ) : (
            <View
              style={[
                styles.thumbPlaceholder,
                { backgroundColor: theme.isDark ? '#454545' : '#EFEFF2' },
              ]}
            >
              <Text style={{ fontSize: 20 }}>🖼️</Text>
            </View>
          )}
        </View>

        <View style={styles.textBlock}>
          <Text numberOfLines={2} style={[styles.title, { color: theme.textPrimary }]}>
            {titleText}
          </Text>
          <Text numberOfLines={2} style={[styles.description, { color: theme.textSecondary }]}>
            {descriptionText}
          </Text>
        </View>
      </View>

      <View style={[styles.divider, { backgroundColor: theme.divider }]} />

      <View style={styles.sourceRow}>
        <Text style={styles.sourceIcon}>{sourceIcon}</Text>
        <Text style={[styles.sourceText, { color: theme.textSecondary }]}>
          {sourceName || '未知来源'}
        </Text>
        <View style={{ flex: 1 }} />
        {isLoading ? <ActivityIndicator size="small" color={theme.textSecondary} /> : null}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    borderRadius: 18,
    borderWidth: 1,
    padding: 14,
    gap: 10,
  },
  topRow: { flexDirection: 'row', gap: 12 },
  thumbPlaceholder: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  textBlock: { flex: 1, gap: 5 },
  title: { fontSize: 15, fontWeight: '600', lineHeight: 20 },
  description: { fontSize: 12, lineHeight: 17 },
  divider: { height: 1 },
  sourceRow: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  sourceIcon: { fontSize: 11 },
  sourceText: { fontSize: 12, fontWeight: '500' },
});
