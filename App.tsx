import { StatusBar } from 'expo-status-bar';
import * as ImagePicker from 'expo-image-picker';
import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Animated, AppState, StyleSheet, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { clearBackground, loadBackgroundUri, persistBackground } from './src/core/backgroundStore';
import { usePrefs, PrefsProvider } from './src/prefs';
import { CropScreen } from './src/screens/CropScreen';
import { GalleryScreen } from './src/screens/GalleryScreen';
import { HomeScreen } from './src/screens/HomeScreen';
import { SettingsScreen } from './src/screens/SettingsScreen';
import { ViewerScreen } from './src/screens/ViewerScreen';
import { SwipeBackContainer } from './src/components/SwipeBackContainer';
import { useHomeModel } from './src/useHomeModel';

export default function App() {
  return (
    <GestureHandlerRootView style={styles.root}>
      <SafeAreaProvider>
        <PrefsProvider>
          <Root />
        </PrefsProvider>
      </SafeAreaProvider>
    </GestureHandlerRootView>
  );
}

type Screen = 'home' | 'settings';

function Root() {
  const { prefs, ready, update } = usePrefs();
  const [screen, setScreen] = useState<Screen>('home');
  const [galleryOpen, setGalleryOpen] = useState(false);
  const [viewerIndex, setViewerIndex] = useState<number | null>(null);
  const [backgroundUri, setBackgroundUri] = useState<string | null>(null);
  const [cropUri, setCropUri] = useState<string | null>(null);

  const model = useHomeModel(() => setGalleryOpen(true));

  useEffect(() => {
    setBackgroundUri(loadBackgroundUri());
  }, []);

  useEffect(() => {
    if (ready) void model.checkClipboard();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ready]);

  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      if (state === 'active') void model.checkClipboard();
    });
    return () => subscription.remove();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const pickBackground = useCallback(async () => {
    try {
      const permission = await ImagePicker.requestMediaLibraryPermissionsAsync();
      if (!permission.granted) return;
      const result = await ImagePicker.launchImageLibraryAsync({
        mediaTypes: ['images'],
        quality: 1,
      });
      if (!result.canceled && result.assets[0]?.uri) {
        setCropUri(result.assets[0].uri);
      }
    } catch {
      // 用户取消或权限被拒时忽略
    }
  }, []);

  const handleCropDone = useCallback(
    async (croppedUri: string) => {
      try {
        const stored = await persistBackground(croppedUri);
        setBackgroundUri(stored);
        update({ backgroundEnabled: true });
      } finally {
        setCropUri(null);
      }
    },
    [update]
  );

  const clearCustomBackground = useCallback(() => {
    clearBackground();
    setBackgroundUri(null);
    update({ backgroundEnabled: false });
  }, [update]);

  if (!ready) {
    return <View style={[styles.root, { backgroundColor: '#303030' }]} />;
  }

  return (
    <View style={styles.root}>
      <StatusBar style={prefs.nightMode ? 'light' : 'dark'} />

      <HomeScreen
        model={model}
        backgroundUri={backgroundUri}
        onOpenSettings={() => setScreen('settings')}
        onOpenGallery={() => setGalleryOpen(true)}
      />

      {screen === 'settings' ? (
        <ScreenOverlay>
          <SwipeBackContainer
            onBack={() => {
              setScreen('home');
              void model.checkClipboard();
            }}
          >
            <SettingsScreen
              backgroundUri={backgroundUri}
              onBack={() => {
                setScreen('home');
                void model.checkClipboard();
              }}
              onPickBackground={() => void pickBackground()}
              onClearBackground={clearCustomBackground}
            />
          </SwipeBackContainer>
        </ScreenOverlay>
      ) : null}

      {galleryOpen ? (
        <ScreenOverlay>
          <SwipeBackContainer
            onBack={() => {
              setGalleryOpen(false);
              void model.checkClipboard();
            }}
          >
            <GalleryScreen
              items={model.items}
              backgroundUri={backgroundUri}
              onBack={() => {
                setGalleryOpen(false);
                void model.checkClipboard();
              }}
              onOpenViewer={(index) => setViewerIndex(index)}
            />
          </SwipeBackContainer>
        </ScreenOverlay>
      ) : null}

      {viewerIndex !== null ? (
        <ViewerScreen
          items={model.items}
          startIndex={viewerIndex}
          onClose={() => setViewerIndex(null)}
        />
      ) : null}

      {cropUri ? (
        <CropScreen
          uri={cropUri}
          onCancel={() => setCropUri(null)}
          onDone={(uri) => void handleCropDone(uri)}
        />
      ) : null}
    </View>
  );
}

/** 覆盖层进入动画：轻位移 + 淡入。 */
function ScreenOverlay({ children }: { children: React.ReactNode }) {
  const progress = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    Animated.timing(progress, {
      toValue: 1,
      duration: 240,
      useNativeDriver: true,
    }).start();
  }, [progress]);

  return (
    <Animated.View
      style={[
        StyleSheet.absoluteFill,
        {
          opacity: progress,
          transform: [
            {
              translateY: progress.interpolate({ inputRange: [0, 1], outputRange: [16, 0] }),
            },
          ],
        },
      ]}
    >
      {children}
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
});
