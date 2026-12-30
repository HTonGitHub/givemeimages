import React, { useRef, useState } from 'react';
import {
  ActivityIndicator,
  Keyboard,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import { AppBackground } from '../components/AppBackground';
import { LinkPreviewCard } from '../components/LinkPreviewCard';
import { StarBurst } from '../components/StarBurst';
import { usePrefs } from '../prefs';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import type { HomeModel } from '../useHomeModel';

type Props = {
  model: HomeModel;
  backgroundUri: string | null;
  onOpenSettings: () => void;
  onOpenGallery: () => void;
};

export function HomeScreen({ model, backgroundUri, onOpenSettings, onOpenGallery }: Props) {
  const { theme } = usePrefs();
  const insets = useSafeAreaInsets();
  const [starTrigger, setStarTrigger] = useState(0);
  const inputRef = useRef<React.ComponentRef<typeof TextInput>>(null);

  const beginCrawl = () => {
    Keyboard.dismiss();
    setStarTrigger((value) => value + 1);
    void model.startCrawl();
  };

  return (
    <View style={styles.root}>
      <AppBackground backgroundUri={backgroundUri} />

      <ScrollView
        contentContainerStyle={[
          styles.content,
          { paddingTop: insets.top + 8, paddingBottom: insets.bottom + 24 },
        ]}
        keyboardShouldPersistTaps="handled"
        showsVerticalScrollIndicator={false}
      >
        <View style={styles.topBar}>
          <Pressable
            onPress={onOpenSettings}
            hitSlop={10}
            style={styles.iconButton}
            accessibilityLabel="设置"
          >
            <Text style={[styles.gear, { color: theme.textSecondary }]}>⚙︎</Text>
          </Pressable>
        </View>

        <View style={styles.titleBlock}>
          <View style={styles.titleWrap}>
            <Text style={[styles.title, { color: theme.textPrimary }]}>
              {model.greeting}！想要什么图片？
            </Text>
            <StarBurst trigger={starTrigger} />
          </View>

          <Text
            style={[
              styles.subtitle,
              { color: model.detectedHint ? theme.accent : theme.textSecondary },
            ]}
          >
            {model.detectedHint
              ? '检测到新链接！点击“开始”获取图片'
              : '复制公众号文章链接，回到本应用即可自动采集'}
          </Text>
        </View>

        <View
          style={[
            styles.linkField,
            { backgroundColor: theme.fieldFill, borderColor: theme.divider },
          ]}
        >
          <TextInput
            ref={inputRef}
            value={model.linkText}
            onChangeText={model.setLinkText}
            placeholder="粘贴或输入文章链接"
            placeholderTextColor={theme.textSecondary}
            style={[styles.linkInput, { color: theme.textPrimary }]}
            autoCapitalize="none"
            autoCorrect={false}
            keyboardType="url"
            returnKeyType="go"
            onSubmitEditing={beginCrawl}
          />
        </View>

        <View style={styles.actionRow}>
          <Pressable
            onPress={() => {
              Keyboard.dismiss();
              void model.pasteFromClipboard();
            }}
            style={({ pressed }) => [
              styles.pasteButton,
              { backgroundColor: theme.accentSoft, opacity: pressed ? 0.75 : 1 },
            ]}
          >
            <Text style={[styles.pasteText, { color: theme.accent }]}>粘贴</Text>
          </Pressable>

          <Pressable
            onPress={beginCrawl}
            disabled={model.isCollecting}
            style={({ pressed }) => [
              styles.startButton,
              {
                backgroundColor: theme.accent,
                opacity: pressed ? 0.86 : model.isCollecting ? 0.7 : 1,
              },
            ]}
          >
            {model.isCollecting ? <ActivityIndicator size="small" color="#fff" /> : null}
            <Text style={styles.startText}>{model.isCollecting ? '采集中' : '开始'}</Text>
          </Pressable>
        </View>

        {model.isPreviewing || model.preview ? (
          <View style={styles.previewWrap}>
            <LinkPreviewCard
              preview={model.preview}
              sourceName={model.previewSourceName}
              isLoading={model.isPreviewing}
            />
          </View>
        ) : null}

        <View style={styles.statusBlock}>
          {model.statusMessage ? (
            <Text style={[styles.statusText, { color: theme.textSecondary }]}>
              {model.statusMessage}
            </Text>
          ) : null}

          {model.items.length > 0 && !model.isCollecting ? (
            <Pressable onPress={onOpenGallery} hitSlop={8}>
              <Text style={[styles.galleryLink, { color: theme.accent }]}>
                查看已采集的 {model.items.length} 张图片
              </Text>
            </Pressable>
          ) : null}
        </View>
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
  content: {
    flexGrow: 1,
    justifyContent: 'center',
    paddingHorizontal: 24,
    paddingBottom: 36,
  },
  topBar: { alignItems: 'flex-end', paddingTop: 4 },
  iconButton: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  gear: { fontSize: 22 },
  titleBlock: { marginTop: 20, alignItems: 'center', gap: 10 },
  titleWrap: { paddingHorizontal: 2 },
  title: { fontSize: 26, fontWeight: '700', textAlign: 'center' },
  subtitle: { fontSize: 12, fontWeight: '600', textAlign: 'center' },
  linkField: {
    marginTop: 30,
    borderRadius: 24,
    borderWidth: 1,
    paddingHorizontal: 18,
    paddingVertical: 4,
  },
  linkInput: { fontSize: 14, paddingVertical: 12, minHeight: 46 },
  actionRow: { flexDirection: 'row', gap: 12, marginTop: 14 },
  pasteButton: {
    flex: 1,
    height: 46,
    borderRadius: 23,
    alignItems: 'center',
    justifyContent: 'center',
  },
  pasteText: { fontSize: 15, fontWeight: '500' },
  startButton: {
    flex: 1,
    height: 46,
    borderRadius: 23,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
  },
  startText: { fontSize: 15, fontWeight: '600', color: '#FFFFFF' },
  previewWrap: { marginTop: 18 },
  statusBlock: { marginTop: 16, alignItems: 'center', gap: 8 },
  statusText: { fontSize: 12, textAlign: 'center' },
  galleryLink: { fontSize: 12, fontWeight: '500' },
});
