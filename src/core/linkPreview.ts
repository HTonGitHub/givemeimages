import { firstGroups, matchAll, scanBalanced } from './regex';
import { TextDecoding } from './textDecoding';
import { extractImages } from './imageParser';
import { fetchText, isXiaohongshu } from './http';

export type LinkPreview = {
  title: string;
  description: string;
  thumbnailURL: string | null;
  sourceName: string;
  isXiaohongshu: boolean;
};

const META_TAG = /<meta\b[^>]*>/i;
const ATTR = /([\w:-]+)\s*=\s*["'](.*?)["']/is;
const TITLE = /<title\b[^>]*>(.*?)<\/title>/is;
const XHS_NOTE = /"[^"]*note[^"]*"\s*:\s*\{/i;
const XHS_NOTE_TITLE = /"title"\s*:\s*"((?:[^"\\]|\\.)*)"/i;
const XHS_NOTE_DESC = /"desc"\s*:\s*"((?:[^"\\]|\\.)*)"/i;

function decode(value: string): string {
  return TextDecoding.entities(value);
}

function normalizeURL(raw: string, baseURL: string): string | null {
  const value = raw.trim();
  if (!value) return null;
  if (value.startsWith('//')) return `https:${value}`;
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  try {
    return new URL(value, baseURL).toString();
  } catch {
    return null;
  }
}

function cleanText(value: string): string {
  const stripped = decode(value).replace(/<[^>]+>/g, ' ');
  return stripped.replace(/\s+/g, ' ').trim();
}

function decodeJsonString(value: string): string {
  return TextDecoding.decode(value).trim();
}

function extractXhsNote(html: string): { title?: string; description?: string } | null {
  for (const match of matchAll(html, XHS_NOTE)) {
    const brace = html.indexOf('{', match.index + match.groups[0].length - 1);
    if (brace < 0) continue;
    const end = scanBalanced(html, brace, '{', '}', '"');
    if (end < 0) continue;
    const note = html.slice(brace, end + 1);
    if (!note.includes('"imageList"')) continue;
    const titleGroups = firstGroups(note, XHS_NOTE_TITLE);
    const descGroups = firstGroups(note, XHS_NOTE_DESC);
    const title = titleGroups ? decodeJsonString(titleGroups[1]) : undefined;
    const description = descGroups ? decodeJsonString(descGroups[1]) : undefined;
    if (title || description) return { title, description };
  }
  return null;
}

export function sourceNameFor(url: string): string {
  if (isXiaohongshu(url)) return '小红书';
  if (/weixin\.qq\.com/i.test(url)) return '微信公众号';
  try {
    return new URL(url).host;
  } catch {
    return '';
  }
}

export function parseLinkPreview(html: string, baseURL: string): LinkPreview {
  const metadata: Record<string, string> = {};
  for (const match of matchAll(html, META_TAG)) {
    const attrs: Record<string, string> = {};
    for (const pair of matchAll(match.groups[0], ATTR)) {
      if (pair.groups.length < 3) continue;
      attrs[pair.groups[1].toLowerCase()] = decode(pair.groups[2]).trim();
    }
    const key = (attrs['property'] ?? attrs['name'] ?? attrs['itemprop'] ?? '').toLowerCase();
    const content = attrs['content'];
    if (!key || !content) continue;
    if (metadata[key] === undefined) metadata[key] = content;
  }

  const isXhs = isXiaohongshu(baseURL);
  const xhsNote = isXhs ? extractXhsNote(html) : null;
  const extractedImage = extractImages(html, baseURL, { filterSmall: false })[0] ?? null;
  const metaImage = metadata['og:image'] ?? metadata['twitter:image'];

  let thumbnail: string | null = null;
  if (isXhs) {
    thumbnail = extractedImage ?? (metaImage ? normalizeURL(metaImage, baseURL) : null);
  } else {
    thumbnail = (metaImage ? normalizeURL(metaImage, baseURL) : null) ?? extractedImage;
  }

  let title = (xhsNote?.title ?? '').trim();
  if (!title) title = metadata['og:title'] ?? metadata['twitter:title'] ?? '';
  if (!title) {
    const groups = firstGroups(html, TITLE);
    if (groups && groups.length > 1) title = cleanText(groups[1]);
  }

  let description = xhsNote?.description ?? '';
  if (!description) {
    description =
      metadata['og:description'] ??
      metadata['description'] ??
      metadata['twitter:description'] ??
      '';
  }

  return {
    title,
    description,
    thumbnailURL: thumbnail,
    sourceName: sourceNameFor(baseURL),
    isXiaohongshu: isXhs,
  };
}

export async function loadLinkPreview(url: string): Promise<LinkPreview> {
  const html = await fetchText(url);
  return parseLinkPreview(html, url);
}
