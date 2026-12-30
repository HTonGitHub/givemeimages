import * as Clipboard from 'expo-clipboard';
import { useCallback, useEffect, useRef, useState } from 'react';
import { fetchText } from './core/http';
import { extractImages } from './core/imageParser';
import { LinkCleaner } from './core/linkCleaner';
import { loadLinkPreview, sourceNameFor, type LinkPreview } from './core/linkPreview';
import { usePrefs } from './prefs';

export type ImageItem = {
  id: number;
  url: string;
  aspect?: number | null;
};

const FORMAT_PATTERN = /[?&]wx_fmt=([^&]+)/i;

function greetingForNow(): string {
  const hour = new Date().getHours();
  if (hour >= 5 && hour < 9) return '早上好';
  if (hour >= 9 && hour < 12) return '上午好';
  if (hour >= 12 && hour < 18) return '下午好';
  return '晚上好';
}

function formatOf(url: string): string {
  const groups = FORMAT_PATTERN.exec(url);
  if (groups && groups[1]) return groups[1].toLowerCase();
  const path = url.split('?')[0];
  const dot = path.lastIndexOf('.');
  return dot >= 0 ? path.slice(dot + 1).toLowerCase() : '';
}

export function useHomeModel(onCollected: () => void) {
  const { prefs } = usePrefs();
  const prefsRef = useRef(prefs);
  prefsRef.current = prefs;

  const [linkText, setLinkText] = useState('');
  const [preview, setPreview] = useState<LinkPreview | null>(null);
  const [previewSourceName, setPreviewSourceName] = useState('');
  const [isPreviewing, setIsPreviewing] = useState(false);
  const [isCollecting, setIsCollecting] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const [detectedHint, setDetectedHint] = useState(false);
  const [items, setItems] = useState<ImageItem[]>([]);

  const previewRequest = useRef(0);
  const crawlRequest = useRef(0);
  const lastClipboardLink = useRef<string | null>(null);
  const onCollectedRef = useRef(onCollected);
  onCollectedRef.current = onCollected;

  const loadPreview = useCallback(async (url: string) => {
    const requestId = previewRequest.current + 1;
    previewRequest.current = requestId;
    setPreview(null);
    setPreviewSourceName(sourceNameFor(url));
    setIsPreviewing(true);
    try {
      const result = await loadLinkPreview(url);
      if (previewRequest.current !== requestId) return;
      setPreview(result);
      if (result.sourceName) setPreviewSourceName(result.sourceName);
    } catch {
      if (previewRequest.current !== requestId) return;
      setPreview(null);
    } finally {
      if (previewRequest.current === requestId) setIsPreviewing(false);
    }
  }, []);

  /** 剪贴板里出现新的微信/小红书链接时自动带入并读预览。 */
  const checkClipboard = useCallback(async () => {
    if (!prefsRef.current.autoCrawlFromClipboard) return;
    try {
      const hasString = await Clipboard.hasStringAsync();
      if (!hasString) return;
      const text = await Clipboard.getStringAsync();
      if (!text) return;
      const link = LinkCleaner.supportedURL(text);
      if (!link || link === lastClipboardLink.current) return;
      lastClipboardLink.current = link;
      setLinkText(link);
      setDetectedHint(true);
      void loadPreview(link);
    } catch {
      // 读取被系统拒绝时静默忽略
    }
  }, [loadPreview]);

  const pasteFromClipboard = useCallback(async () => {
    try {
      const text = await Clipboard.getStringAsync();
      if (!text) return;
      setLinkText(text);
      setDetectedHint(false);
      const link = LinkCleaner.normalizeCrawlURL(text);
      if (link) void loadPreview(link);
    } catch {
      // 忽略
    }
  }, [loadPreview]);

  const performCrawl = useCallback(
    async (url: string) => {
      const requestId = crawlRequest.current + 1;
      crawlRequest.current = requestId;
      previewRequest.current += 1;
      setIsPreviewing(false);
      setDetectedHint(false);
      setIsCollecting(true);
      setStatusMessage('正在努力收集图片...');
      setItems([]);

      try {
        const html = await fetchText(url);
        if (crawlRequest.current !== requestId) return;
        const urls = extractImages(html, url, {
          filterSmall: prefsRef.current.filterSmall,
          minImageSize: prefsRef.current.minImageSize,
        });
        const seen = new Set<string>();
        const collected: ImageItem[] = [];
        for (const imageURL of urls) {
          if (prefsRef.current.filterGif && formatOf(imageURL) === 'gif') continue;
          if (seen.has(imageURL)) continue;
          seen.add(imageURL);
          collected.push({ id: collected.length, url: imageURL });
        }
        if (crawlRequest.current !== requestId) return;
        setIsCollecting(false);
        if (collected.length === 0) {
          setStatusMessage('未采集到无水印原图，请更换链接重试');
          return;
        }
        setItems(collected);
        setStatusMessage(`收集到了 ${collected.length} 张图片！`);
        setDetectedHint(false);
        onCollectedRef.current();
      } catch (error) {
        if (crawlRequest.current !== requestId) return;
        setIsCollecting(false);
        setStatusMessage(
          error instanceof Error && error.message ? error.message : '收集失败…请提交反馈'
        );
      }
    },
    []
  );

  const startCrawl = useCallback(async () => {
    if (isCollecting) return;
    const url = LinkCleaner.normalizeCrawlURL(linkText);
    if (!url) {
      setStatusMessage('请输入有效的 http(s) 链接');
      return;
    }
    await performCrawl(url);
  }, [isCollecting, linkText, performCrawl]);

  const collectShared = useCallback(
    async (sharedLink: string) => {
      setLinkText(sharedLink);
      const url = LinkCleaner.normalizeCrawlURL(sharedLink);
      if (!url) {
        setStatusMessage('请输入有效的 http(s) 链接');
        return;
      }
      void loadPreview(url);
      await performCrawl(url);
    },
    [loadPreview, performCrawl]
  );

  const cancelCrawl = useCallback(() => {
    crawlRequest.current += 1;
    setIsCollecting(false);
  }, []);

  useEffect(() => {
    return () => {
      crawlRequest.current += 1;
      previewRequest.current += 1;
    };
  }, []);

  return {
    greeting: greetingForNow(),
    linkText,
    setLinkText,
    preview,
    previewSourceName,
    isPreviewing,
    isCollecting,
    statusMessage,
    detectedHint,
    items,
    startCrawl,
    collectShared,
    checkClipboard,
    pasteFromClipboard,
    cancelCrawl,
  };
}

export type HomeModel = ReturnType<typeof useHomeModel>;
