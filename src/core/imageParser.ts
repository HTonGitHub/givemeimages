import { firstGroups, indexOfFrom, isMatch, matchAll, scanBalanced, scanObjects } from './regex';
import { TextDecoding } from './textDecoding';
import { isXiaohongshu } from './http';

/** 从微信图文 / 贴图号 / 小红书页面里提取无水印原图地址。 */

const IMG_TAG = /<img\b[^>]*>/i;
const ATTR = /([\w:-]+)\s*=\s*["'](.*?)["']/is;
const BG_URL = /url\(\s*["']?(.*?)["']?\s*\)/is;
const STYLE_TAG = /<[^>]+?\bstyle\s*=\s*["']([^"']*)["'][^>]*>/i;

const CDN_URL = /(?:^|[^\w.])cdn_url\s*:\s*['"]([^'"]+)['"]/i;
const PICTURE_WIDTH = /(?:^|[^\w.])width\s*:\s*['"]?(\d+)/i;
const PICTURE_HEIGHT = /(?:^|[^\w.])height\s*:\s*['"]?(\d+)/i;
const WATERMARK_CDN = /watermark_info\s*:\s*\{[^}]*?cdn_url\s*:\s*['"]([^'"]+)['"]/is;
const CONTENT_NOENCODE = /content_noencode\s*:\s*'((?:[^'\\]|\\.)*)'/i;

const MMBiz_TOKEN = /https?:\/\/mmbiz\.qpic\.cn\/[^/]+\/([^/?]+)/i;
const VIDEO_CDN = /(wxapp\.tc\.qq\.com|mpvideo\.qpic\.cn|\/videomy|\.mp4(?:\?|$))/i;

const XHS_IMAGE_LIST = /"imageList"\s*:\s*\[/i;
const XHS_FILE_ID = /"fileId"\s*:\s*"((?:[^"\\]|\\.)*)"/i;
const XHS_TRACE_ID = /"traceId"\s*:\s*"((?:[^"\\]|\\.)*)"/i;
const XHS_WIDTH = /"width"\s*:\s*(\d+)/i;
const XHS_HEIGHT = /"height"\s*:\s*(\d+)/i;

const SRC_KEYS = [
  'data-src',
  'data-original',
  'data-lazy-src',
  'data-echo',
  'data-actualsrc',
  'data-url',
  'data-cover',
  'src',
];
const WATERMARK_KEYS = ['watermark', 'tp', 'wxfrom', 'wx_lazy'];

export type ExtractOptions = {
  filterSmall?: boolean;
  minImageSize?: number;
};

function decodeEscapes(value: string): string {
  return TextDecoding.decode(value);
}

function isTooSmall(width: number, height: number, filterSmall: boolean, minImageSize: number): boolean {
  if (!filterSmall || minImageSize <= 0) return false;
  return (width > 0 && width < minImageSize) || (height > 0 && height < minImageSize);
}

function imageKey(url: string): string {
  const groups = firstGroups(url, MMBiz_TOKEN);
  if (groups && groups.length > 1) return `mmbiz:${groups[1]}`;
  return url;
}

function stripWatermarkParams(url: string): string {
  const queryIndex = url.indexOf('?');
  if (queryIndex < 0) return url;
  const base = url.slice(0, queryIndex);
  let rest = url.slice(queryIndex + 1);
  let fragment = '';
  const hashIndex = rest.indexOf('#');
  if (hashIndex >= 0) {
    fragment = rest.slice(hashIndex);
    rest = rest.slice(0, hashIndex);
  }
  const parts = rest.split('&').filter((part) => {
    if (!part) return false;
    return !WATERMARK_KEYS.some((key) => part === key || part.startsWith(`${key}=`));
  });
  const query = parts.length > 0 ? `?${parts.join('&')}` : '';
  return base + query + fragment;
}

function normalize(raw: string, base: string): string | null {
  const value = raw.trim();
  if (!value) return null;
  if (value.startsWith('//')) return `https:${value}`;
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  try {
    return new URL(value, base).toString();
  } catch {
    const trimmedBase = base.endsWith('/') ? base.slice(0, -1) : base;
    const trimmedRef = value.startsWith('/') ? value.slice(1) : value;
    return `${trimmedBase}/${trimmedRef}`;
  }
}

function extractPictureCdnUrls(html: string, filterSmall: boolean, minImageSize: number): string[] {
  const keyIndex = html.indexOf('picture_page_info_list');
  if (keyIndex < 0) return [];
  const bracket = indexOfFrom(html, '[', keyIndex + 'picture_page_info_list'.length);
  if (bracket < 0) return [];
  const end = scanBalanced(html, bracket, '[', ']', '"');
  if (end < 0 || bracket + 1 >= end) return [];
  const content = html.slice(bracket + 1, end);

  const result: string[] = [];
  for (const object of scanObjects(content, "'")) {
    const groups = firstGroups(object, CDN_URL);
    if (!groups || groups.length < 2) continue;
    const widthGroups = firstGroups(object, PICTURE_WIDTH);
    const heightGroups = firstGroups(object, PICTURE_HEIGHT);
    const width = widthGroups && widthGroups.length > 1 ? Number(widthGroups[1]) : 0;
    const height = heightGroups && heightGroups.length > 1 ? Number(heightGroups[1]) : 0;
    if (!isTooSmall(width, height, filterSmall, minImageSize)) {
      result.push(groups[1]);
    }
  }
  return result;
}

function decodeXhsImageId(value: string | null | undefined): string | null {
  if (!value) return null;
  const id = decodeEscapes(value).replace(/\\\//g, '/').trim();
  if (!id) return null;
  if (!/^[A-Za-z0-9/_-]+$/.test(id)) return null;
  return id;
}

function extractXhsOriginals(html: string, filterSmall: boolean, minImageSize: number): string[] {
  const results = new Set<string>();
  for (const match of matchAll(html, XHS_IMAGE_LIST)) {
    const bracket = indexOfFrom(html, '[', match.index + match.groups[0].length);
    if (bracket < 0) continue;
    const end = scanBalanced(html, bracket, '[', ']', '"');
    if (end < 0 || bracket + 1 >= end) continue;
    const content = html.slice(bracket + 1, end);
    for (const object of scanObjects(content, '"')) {
      const widthGroups = firstGroups(object, XHS_WIDTH);
      const heightGroups = firstGroups(object, XHS_HEIGHT);
      const width = widthGroups ? Number(widthGroups[1]) : 0;
      const height = heightGroups ? Number(heightGroups[1]) : 0;
      if (isTooSmall(width, height, filterSmall, minImageSize)) continue;
      const fileIdGroups = firstGroups(object, XHS_FILE_ID);
      const traceIdGroups = firstGroups(object, XHS_TRACE_ID);
      const fileId = decodeXhsImageId(fileIdGroups ? fileIdGroups[1] : null);
      const traceId = decodeXhsImageId(traceIdGroups ? traceIdGroups[1] : null);
      const imageId = fileId ?? traceId;
      if (!imageId) continue;
      results.add(`https://ci.xiaohongshu.com/${imageId}`);
    }
  }
  return Array.from(results);
}

function extractFromHTML(fragment: string, filterSmall: boolean, minImageSize: number): string[] {
  const urls: string[] = [];
  for (const match of matchAll(fragment, IMG_TAG)) {
    const tag = match.groups[0];
    const attrs: Record<string, string> = {};
    for (const pair of matchAll(tag, ATTR)) {
      if (pair.groups.length < 3) continue;
      attrs[pair.groups[1].toLowerCase()] = pair.groups[2];
    }
    const width = Number(attrs['data-w'] ?? attrs['data-width'] ?? attrs['width'] ?? 0) || 0;
    const ratio = Number(attrs['data-ratio'] ?? 0) || 0;
    let height = Number(attrs['data-height'] ?? attrs['height'] ?? 0) || 0;
    if (height === 0 && width > 0 && ratio > 0) height = Math.floor(width * ratio);
    if (isTooSmall(width, height, filterSmall, minImageSize)) continue;
    let source: string | null = null;
    for (const key of SRC_KEYS) {
      const value = attrs[key];
      if (value && value.length > 0) {
        source = value;
        break;
      }
    }
    if (source) urls.push(source);
    const style = attrs['style'];
    if (style) {
      for (const group of matchAll(style, BG_URL)) {
        if (group.groups.length > 1) urls.push(group.groups[1]);
      }
    }
  }
  for (const match of matchAll(fragment, STYLE_TAG)) {
    if (match.groups.length < 2) continue;
    for (const group of matchAll(match.groups[1], BG_URL)) {
      if (group.groups.length > 1) urls.push(group.groups[1]);
    }
  }
  return urls;
}

export function extractImages(html: string, baseURL: string, options: ExtractOptions = {}): string[] {
  const filterSmall = options.filterSmall ?? true;
  const minImageSize = options.minImageSize ?? 200;

  if (isXiaohongshu(baseURL)) {
    return extractXhsOriginals(html, filterSmall, minImageSize);
  }

  const seen = new Set<string>();
  const results: string[] = [];
  const watermarkURLs = new Set<string>();

  for (const match of matchAll(html, WATERMARK_CDN)) {
    if (match.groups.length > 1) watermarkURLs.add(decodeEscapes(match.groups[1]));
  }

  let hasClean = false;

  const add = (raw: string | null | undefined) => {
    if (!raw) return;
    const normalized = normalize(decodeEscapes(raw), baseURL);
    if (!normalized) return;
    if (
      normalized.startsWith('data:') ||
      normalized.startsWith('blob:') ||
      normalized.startsWith('javascript:')
    ) {
      return;
    }
    // 微信自身的 UI 素材（空白占位图等），不是正文图片
    if (/^https?:\/\/res\.wx\.qq\.com/i.test(normalized)) return;
    const url = stripWatermarkParams(normalized);
    if (isMatch(url, VIDEO_CDN)) return;
    const key = imageKey(url);
    if (seen.has(key)) return;
    seen.add(key);
    results.push(url);
  };

  for (const url of extractPictureCdnUrls(html, filterSmall, minImageSize)) {
    if (watermarkURLs.has(decodeEscapes(url))) continue;
    add(url);
    hasClean = true;
  }

  if (!hasClean) {
    const groups = firstGroups(html, CONTENT_NOENCODE);
    if (groups && groups.length > 1) {
      const cleanHTML = decodeEscapes(groups[1]);
      const urls = extractFromHTML(cleanHTML, filterSmall, minImageSize);
      if (urls.length > 0) {
        urls.forEach(add);
        hasClean = true;
      }
    }
  }

  if (!hasClean) {
    extractFromHTML(html, filterSmall, minImageSize).forEach(add);
  }

  return results;
}
