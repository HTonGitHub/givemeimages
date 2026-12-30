import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { AppBackground } from '../components/AppBackground';
import { RemoteImage } from '../components/RemoteImage';
import { buildWaterfall, type WaterfallCell } from '../core/waterfall';
import { saveAll } from '../core/photoSaver';
import { usePrefs } from '../prefs';
import type { ImageItem } from '../useHomeModel';

const COLUMNS = 2;
const SPACING = 8;
const INSET = 16;
const CHECKBOX_SIZE = 24;
const CHECKBOX_MARGIN = 6;
const CHECKBOX_HIT = 40;
const AUTO_SCROLL_INTERVAL = 1000;
const TAP_GUARD_MS = 350;
const LONG_PRESS_START_MS = 100;
const TAP_SLOP = 4;
const DIRECTION_WINDOW_MS = 50;
const TAN_30 = 0.57735;

type Props = {
  items: ImageItem[];
  backgroundUri: string | null;
  onBack: () => void;
  onOpenViewer: (index: number) => void;
};

type DragState = {
  anchor: number | null;
  lastPos: number | null;
  target: boolean;
  initial: Set<number>;
  selecting: boolean;
  moved: boolean;
  movementStart: number;
  startContent: { x: number; y: number };
  startViewport: { x: number; y: number };
  longPressTimer: ReturnType<typeof setTimeout> | null;
  autoScrollTimer: ReturnType<typeof setInterval> | null;
  suppressTapUntil: number;
};

function makeDragState(): DragState {
  return {
    anchor: null,
    lastPos: null,
    target: false,
    initial: new Set<number>(),
    selecting: false,
    moved: false,
    movementStart: 0,
    startContent: { x: 0, y: 0 },
    startViewport: { x: 0, y: 0 },
    longPressTimer: null,
    autoScrollTimer: null,
    suppressTapUntil: 0,
  };
}

export function GalleryScreen({ items, backgroundUri, onBack, onOpenViewer }: Props) {
  const { theme } = usePrefs();
  const insets = useSafeAreaInsets();

  const [aspects, setAspects] = useState<number[]>([]);
  const [selected, setSelected] = useState<Set<number>>(new Set());
  const [viewport, setViewport] = useState({ width: 0, height: 0 });
  const [scrollY, setScrollY] = useState(0);
  const [isSaving, setIsSaving] = useState(false);

  const scrollRef = useRef<React.ComponentRef<typeof ScrollView>>(null);
  const scrollYRef = useRef(0);
  const viewportRef = useRef(viewport);
  viewportRef.current = viewport;

  const selectedRef = useRef(selected);
  selectedRef.current = selected;

  const drag = useRef<DragState>(makeDragState());

  useEffect(() => {
    if (aspects.length !== items.length) {
      setAspects(items.map((item) => item.aspect ?? 0.75));
    }
  }, [items, aspects.length]);

  const layout = useMemo(() => {
    const normalized = aspects.length === items.length ? aspects : items.map((item) => item.aspect ?? 0.75);
    return buildWaterfall(normalized, COLUMNS, viewport.width, SPACING, INSET);
  }, [aspects, items, viewport.width]);

  const layoutRef = useRef(layout);
  layoutRef.current = layout;

  const bucket = viewport.height > 0 ? Math.floor(scrollY / viewport.height) : 0;

  const visibleCells = useMemo<WaterfallCell[]>(() => {
    if (viewport.height <= 0 || viewport.width <= 0) return layout.cells.slice(0, 12);
    const minY = bucket * viewport.height - viewport.height;
    const maxY = (bucket + 3) * viewport.height;
    return layout.cells.filter((cell) => cell.y + cell.height >= minY && cell.y <= maxY);
  }, [layout, bucket, viewport.height, viewport.width]);

  const indexAt = useCallback((x: number, y: number): number | null => {
    const found = layoutRef.current.cells.find(
      (cell) => x >= cell.x && x <= cell.x + cell.width && y >= cell.y && y <= cell.y + cell.height
    );
    return found ? found.index : null;
  }, []);

  const applyRange = useCallback((anchor: number, previous: number, current: number) => {
    const state = drag.current;
    const oldLower = Math.min(anchor, previous);
    const oldUpper = Math.max(anchor, previous);
    const newLower = Math.min(anchor, current);
    const newUpper = Math.max(anchor, current);

    setSelected((prev) => {
      const next = new Set(prev);
      for (let index = oldLower; index <= oldUpper; index += 1) {
        if (index >= newLower && index <= newUpper) continue;
        if (state.initial.has(index)) next.add(index);
        else next.delete(index);
      }
      for (let index = newLower; index <= newUpper; index += 1) {
        if (state.target) next.add(index);
        else next.delete(index);
      }
      return next;
    });
  }, []);

  const stopAutoScroll = useCallback(() => {
    const state = drag.current;
    if (state.autoScrollTimer) {
      clearInterval(state.autoScrollTimer);
      state.autoScrollTimer = null;
    }
  }, []);

  const lastFullyVisibleIndex = useCallback((): number | null => {
    const { height } = viewportRef.current;
    if (height <= 0) return null;
    const offset = scrollYRef.current;
    const bottom = offset + height;
    let result: number | null = null;
    for (const cell of layoutRef.current.cells) {
      if (cell.y + cell.height <= bottom + 1 && cell.y >= offset - 1) {
        if (result === null || cell.index > result) result = cell.index;
      }
    }
    return result;
  }, []);

  const updateAutoScroll = useCallback(
    (current: number) => {
      const state = drag.current;
      if (!state.selecting) {
        stopAutoScroll();
        return;
      }
      const lastVisible = lastFullyVisibleIndex();
      if (lastVisible === null) {
        stopAutoScroll();
        return;
      }
      const offset = scrollYRef.current;
      const { height } = viewportRef.current;
      const shouldScroll =
        current >= lastVisible &&
        lastVisible < items.length - 1 &&
        offset + height < layoutRef.current.totalHeight - 4;

      if (!shouldScroll) {
        stopAutoScroll();
        return;
      }
      if (state.autoScrollTimer) return;

      state.autoScrollTimer = setInterval(() => {
        const dragState = drag.current;
        if (!dragState.selecting) {
          stopAutoScroll();
          return;
        }
        const currentLayout = layoutRef.current;
        if (scrollYRef.current + viewportRef.current.height >= currentLayout.totalHeight - 4) {
          stopAutoScroll();
          return;
        }
        const target = scrollYRef.current + currentLayout.rowHeight;
        scrollYRef.current = target;
        setScrollY(target);
        scrollRef.current?.scrollTo({ y: target, animated: true });

        const anchor = dragState.anchor;
        if (anchor !== null) {
          const contentY = dragState.startViewport.y + target;
          const index = indexAt(dragState.startViewport.x, contentY + currentLayout.rowHeight * 0.5);
          if (index !== null) {
            applyRange(anchor, dragState.lastPos ?? anchor, index);
            dragState.lastPos = index;
          }
        }
      }, AUTO_SCROLL_INTERVAL);
    },
    [applyRange, indexAt, items.length, lastFullyVisibleIndex, stopAutoScroll]
  );

  const updateSelection = useCallback(
    (contentX: number, contentY: number) => {
      const state = drag.current;
      if (!state.selecting || state.anchor === null) return;
      const current = indexAt(contentX, contentY);
      if (current === null) {
        stopAutoScroll();
        return;
      }
      if (current !== state.lastPos) {
        applyRange(state.anchor, state.lastPos ?? state.anchor, current);
        state.lastPos = current;
      }
      updateAutoScroll(current);
    },
    [applyRange, indexAt, stopAutoScroll, updateAutoScroll]
  );

  const startDragSelection = useCallback(
    (index: number) => {
      const state = drag.current;
      if (state.selecting || state.anchor !== index) return;
      if (state.longPressTimer) {
        clearTimeout(state.longPressTimer);
        state.longPressTimer = null;
      }
      state.selecting = true;
      state.lastPos = index;
      state.target = !state.initial.has(index);
      state.suppressTapUntil = Date.now() + TAP_GUARD_MS;
      applyRange(index, index, index);
      stopAutoScroll();
      updateAutoScroll(index);
    },
    [applyRange, stopAutoScroll, updateAutoScroll]
  );

  const toggle = useCallback((index: number) => {
    if (Date.now() < drag.current.suppressTapUntil) return;
    setSelected((prev) => {
      const next = new Set(prev);
      if (next.has(index)) next.delete(index);
      else next.add(index);
      return next;
    });
  }, []);

  const toggleSelectAll = useCallback(() => {
    setSelected((prev) => {
      if (prev.size === 0) return new Set(items.map((item) => item.id));
      return new Set<number>();
    });
  }, [items]);

  const handleDragBegin = useCallback(
    (index: number, cell: WaterfallCell, localX: number, localY: number) => {
      const state = drag.current;
      if (state.longPressTimer) clearTimeout(state.longPressTimer);
      state.anchor = index;
      state.initial = new Set(selectedRef.current);
      state.selecting = false;
      state.moved = false;
      state.movementStart = 0;
      state.lastPos = null;
      const contentX = cell.x + cell.width - CHECKBOX_MARGIN - CHECKBOX_HIT + localX;
      const contentY = cell.y + CHECKBOX_MARGIN + localY;
      state.startContent = { x: contentX, y: contentY };
      state.startViewport = { x: contentX, y: contentY - scrollYRef.current };
      state.longPressTimer = setTimeout(() => startDragSelection(index), LONG_PRESS_START_MS);
    },
    [startDragSelection]
  );

  const handleDragUpdate = useCallback(
    (translationX: number, translationY: number) => {
      const state = drag.current;
      if (state.anchor === null) return;
      const distance = Math.hypot(translationX, translationY);
      if (distance >= TAP_SLOP) state.moved = true;

      if (state.selecting) {
        updateSelection(state.startContent.x + translationX, state.startContent.y + translationY);
        return;
      }
      if (distance < TAP_SLOP) return;
      if (state.movementStart === 0) state.movementStart = Date.now();
      const elapsed = Date.now() - state.movementStart;
      if (elapsed <= DIRECTION_WINDOW_MS && Math.abs(translationY) <= Math.abs(translationX) * TAN_30) {
        startDragSelection(state.anchor);
        state.startViewport = {
          x: state.startContent.x,
          y: state.startContent.y - scrollYRef.current,
        };
        updateSelection(state.startContent.x + translationX, state.startContent.y + translationY);
      } else if (elapsed > DIRECTION_WINDOW_MS) {
        if (state.longPressTimer) {
          clearTimeout(state.longPressTimer);
          state.longPressTimer = null;
        }
        state.anchor = null;
      }
    },
    [startDragSelection, updateSelection]
  );

  const handleDragEnd = useCallback(() => {
    const state = drag.current;
    if (state.longPressTimer) {
      clearTimeout(state.longPressTimer);
      state.longPressTimer = null;
    }
    const anchor = state.anchor;
    const wasSelecting = state.selecting;
    const moved = state.moved;

    if (wasSelecting) {
      state.suppressTapUntil = Date.now() + TAP_GUARD_MS;
    } else if (!moved && anchor !== null) {
      toggle(anchor);
    }

    stopAutoScroll();
    state.selecting = false;
    state.anchor = null;
    state.lastPos = null;
    state.movementStart = 0;
    state.moved = false;
  }, [stopAutoScroll, toggle]);

  const updateAspect = useCallback((index: number, aspect: number) => {
    if (!(aspect > 0.05)) return;
    setAspects((prev) => {
      if (prev.length !== items.length) return prev;
      if (Math.abs((prev[index] ?? 0.75) - aspect) <= 0.02) return prev;
      const next = prev.slice();
      next[index] = aspect;
      return next;
    });
  }, [items.length]);

  const itemUrls = useMemo(
    () => selected.size === 0 ? [] : Array.from(selected).sort((a, b) => a - b)
      .map((index) => items[index]?.url)
      .filter((url): url is string => !!url),
    [selected, items]
  );

  const saveSelected = useCallback(async () => {
    if (itemUrls.length === 0) {
      Alert.alert('请先选择图片');
      return;
    }
    setIsSaving(true);
    const result = await saveAll(itemUrls);
    setIsSaving(false);
    Alert.alert('保存完成', `成功 ${result.success} 张，失败 ${result.failed} 张`);
  }, [itemUrls]);

  return (
    <View style={styles.root}>
      <AppBackground backgroundUri={backgroundUri} />

      <View style={[styles.header, { paddingTop: insets.top + 4 }]}>
        <Pressable onPress={onBack} hitSlop={10} style={styles.backButton}>
          <Text style={[styles.backIcon, { color: theme.textPrimary }]}>‹</Text>
        </Pressable>
        <View style={{ gap: 2 }}>
          <Text style={[styles.headerTitle, { color: theme.textPrimary }]}>
            已选 {selected.size} / {items.length}
          </Text>
          <Text style={[styles.headerHint, { color: theme.textSecondary }]}>
            在复选框上横向滑动可连续选择
          </Text>
        </View>
        <View style={{ flex: 1 }} />
        <Pressable
          onPress={toggleSelectAll}
          style={[styles.selectAll, { backgroundColor: theme.accentSoft }]}
        >
          <Text style={[styles.selectAllText, { color: theme.accent }]}>
            {selected.size === 0 ? '全选' : '取消'}
          </Text>
        </Pressable>
      </View>

      <ScrollView
        ref={scrollRef}
        style={{ flex: 1 }}
        contentContainerStyle={{ height: Math.max(layout.totalHeight, 1) }}
        showsVerticalScrollIndicator={false}
        scrollEventThrottle={16}
        onScroll={(event) => {
          const y = Math.max(event.nativeEvent.contentOffset.y, 0);
          scrollYRef.current = y;
          setScrollY(y);
        }}
        onLayout={(event) => {
          const { width, height } = event.nativeEvent.layout;
          setViewport({ width, height });
        }}
      >
        <View style={{ width: viewport.width, height: Math.max(layout.totalHeight, 1) }}>
          {viewport.width > 0
            ? visibleCells.map((cell) => {
                const item = items[cell.index];
                if (!item) return null;
                return (
                  <GalleryCell
                    key={`${cell.index}-${item.url}`}
                    index={cell.index}
                    cell={cell}
                    uri={item.url}
                    isSelected={selected.has(cell.index)}
                    onAspect={updateAspect}
                    onOpenViewer={() => {
                      if (Date.now() < drag.current.suppressTapUntil) return;
                      onOpenViewer(cell.index);
                    }}
                    onDragBegin={handleDragBegin}
                    onDragUpdate={handleDragUpdate}
                    onDragEnd={handleDragEnd}
                  />
                );
              })
            : null}
        </View>
      </ScrollView>

      <View style={[styles.bottomBar, { paddingBottom: insets.bottom + 8 }]}>
        <Text style={[styles.bottomCount, { color: theme.textSecondary }]}>
          已选 {selected.size} 张
        </Text>
        <View style={{ flex: 1 }} />
        <Pressable
          onPress={() => void saveSelected()}
          disabled={selected.size === 0 || isSaving}
          style={[
            styles.saveButton,
            { backgroundColor: theme.accent, opacity: selected.size === 0 ? 0.4 : 1 },
          ]}
        >
          {isSaving ? <ActivityIndicator size="small" color="#FFFFFF" /> : null}
          <Text style={styles.saveText}>{isSaving ? '保存中' : '保存选中'}</Text>
        </Pressable>
      </View>
    </View>
  );
}

type CellProps = {
  index: number;
  cell: WaterfallCell;
  uri: string;
  isSelected: boolean;
  onAspect: (index: number, aspect: number) => void;
  onOpenViewer: () => void;
  onDragBegin: (index: number, cell: WaterfallCell, localX: number, localY: number) => void;
  onDragUpdate: (translationX: number, translationY: number) => void;
  onDragEnd: () => void;
};

const GalleryCell = React.memo(function GalleryCell({
  index,
  cell,
  uri,
  isSelected,
  onAspect,
  onOpenViewer,
  onDragBegin,
  onDragUpdate,
  onDragEnd,
}: CellProps) {
  const { theme } = usePrefs();

  const gesture = useMemo(
    () =>
      Gesture.Pan()
        .minDistance(0)
        .runOnJS(true)
        .onBegin((event) => onDragBegin(index, cell, event.x, event.y))
        .onUpdate((event) => onDragUpdate(event.translationX, event.translationY))
        .onFinalize(() => onDragEnd()),
    [cell, index, onDragBegin, onDragEnd, onDragUpdate]
  );

  return (
    <View
      style={{
        position: 'absolute',
        left: cell.x,
        top: cell.y,
        width: cell.width,
        height: cell.height,
      }}
    >
      <Pressable onPress={onOpenViewer} disabled={cell.width <= 0}>
        <RemoteImage
          uri={uri}
          style={{ width: cell.width, height: cell.height, borderRadius: 10 }}
          onAspect={(aspect) => onAspect(index, aspect)}
        />
      </Pressable>

      <GestureDetector gesture={gesture}>
        <View style={styles.checkboxHit}>
          <View
            style={[
              styles.checkbox,
              { backgroundColor: isSelected ? theme.accent : 'rgba(0,0,0,0.28)' },
            ]}
          >
            {isSelected ? <Text style={styles.checkmark}>✓</Text> : null}
          </View>
        </View>
      </GestureDetector>
    </View>
  );
});

const styles = StyleSheet.create({
  root: { flex: 1 },
  header: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 12,
    paddingVertical: 8,
  },
  backButton: { width: 40, height: 40, alignItems: 'center', justifyContent: 'center' },
  backIcon: { fontSize: 30, lineHeight: 34, marginTop: -4 },
  headerTitle: { fontSize: 16, fontWeight: '600' },
  headerHint: { fontSize: 11 },
  selectAll: { borderRadius: 15, paddingHorizontal: 12, paddingVertical: 7 },
  selectAllText: { fontSize: 13, fontWeight: '500' },
  bottomBar: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: 20,
    paddingVertical: 10,
    backgroundColor: 'transparent',
  },
  bottomCount: { fontSize: 13 },
  saveButton: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    height: 44,
    borderRadius: 22,
    paddingHorizontal: 22,
  },
  saveText: { fontSize: 15, fontWeight: '600', color: '#FFFFFF' },
  checkboxHit: {
    position: 'absolute',
    top: CHECKBOX_MARGIN,
    right: CHECKBOX_MARGIN,
    width: CHECKBOX_HIT,
    height: CHECKBOX_HIT,
    alignItems: 'center',
    justifyContent: 'center',
  },
  checkbox: {
    width: CHECKBOX_SIZE,
    height: CHECKBOX_SIZE,
    borderRadius: CHECKBOX_SIZE / 2,
    borderWidth: 1.5,
    borderColor: 'rgba(255,255,255,0.92)',
    alignItems: 'center',
    justifyContent: 'center',
  },
  checkmark: { color: '#FFFFFF', fontSize: 12, fontWeight: '700' },
});
