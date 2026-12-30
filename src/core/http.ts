/** 原始 HTML / 图片请求，UA 与 Referer 规则与 Android 版一致。 */
export const UA_DESKTOP =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
export const UA_MOBILE =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) ' +
  'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
export const REFERER_WECHAT = 'https://mp.weixin.qq.com/';

export class CrawlError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'CrawlError';
  }
}

export function isXiaohongshu(url: string): boolean {
  try {
    const host = new URL(url).host.toLowerCase();
    return (
      host === 'xiaohongshu.com' ||
      host.endsWith('.xiaohongshu.com') ||
      host === 'xhslink.com' ||
      host.endsWith('.xhslink.com')
    );
  } catch {
    return false;
  }
}

function timeoutSignal(ms: number): AbortSignal | undefined {
  if (typeof AbortSignal !== 'undefined' && typeof AbortSignal.timeout === 'function') {
    return AbortSignal.timeout(ms);
  }
  return undefined;
}

/** 供 <Image> 使用的请求头，保证图片服务器不会拒绝。 */
export function imageHeaders(): Record<string, string> {
  return {
    'User-Agent': UA_DESKTOP,
    Referer: REFERER_WECHAT,
    Accept: 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };
}

export async function fetchBinary(url: string, referer?: string): Promise<ArrayBuffer> {
  let response: Response;
  try {
    response = await fetch(url, {
      headers: {
        'User-Agent': isXiaohongshu(url) ? UA_MOBILE : UA_DESKTOP,
        Accept: '*/*',
        ...(referer ? { Referer: referer } : {}),
      },
      signal: timeoutSignal(45000),
    });
  } catch (error) {
    throw new CrawlError(`网络请求失败：${(error as Error)?.message ?? '未知错误'}`);
  }
  if (!response.ok) {
    throw new CrawlError(`网络请求失败（HTTP ${response.status}）`);
  }
  return response.arrayBuffer();
}

export async function fetchImageBinary(url: string): Promise<ArrayBuffer> {
  let response: Response;
  try {
    response = await fetch(url, { headers: imageHeaders(), signal: timeoutSignal(40000) });
  } catch (error) {
    throw new CrawlError(`图片下载失败：${(error as Error)?.message ?? '未知错误'}`);
  }
  if (!response.ok) {
    throw new CrawlError(`图片下载失败（HTTP ${response.status}）`);
  }
  return response.arrayBuffer();
}

export async function fetchText(url: string, referer?: string): Promise<string> {
  const buffer = await fetchBinary(url, referer);
  return decodeBytes(buffer);
}

/** 依次尝试 UTF-8，失败时退化为宽松解码。 */
export function decodeBytes(buffer: ArrayBuffer): string {
  try {
    return new TextDecoder('utf-8', { fatal: false }).decode(buffer);
  } catch {
    return utf8Decode(new Uint8Array(buffer));
  }
}

function utf8Decode(bytes: Uint8Array): string {
  let out = '';
  let i = 0;
  while (i < bytes.length) {
    const byte = bytes[i];
    if (byte < 0x80) {
      out += String.fromCharCode(byte);
      i += 1;
    } else if (byte >= 0xc0 && byte < 0xe0 && i + 1 < bytes.length) {
      out += String.fromCharCode(((byte & 0x1f) << 6) | (bytes[i + 1] & 0x3f));
      i += 2;
    } else if (byte >= 0xe0 && byte < 0xf0 && i + 2 < bytes.length) {
      out += String.fromCharCode(
        ((byte & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f)
      );
      i += 3;
    } else if (byte >= 0xf0 && i + 3 < bytes.length) {
      const code =
        ((byte & 0x07) << 18) |
        ((bytes[i + 1] & 0x3f) << 12) |
        ((bytes[i + 2] & 0x3f) << 6) |
        (bytes[i + 3] & 0x3f);
      const adjusted = code - 0x10000;
      out += String.fromCharCode(0xd800 + (adjusted >> 10), 0xdc00 + (adjusted & 0x3ff));
      i += 4;
    } else {
      out += String.fromCharCode(byte);
      i += 1;
    }
  }
  return out;
}
