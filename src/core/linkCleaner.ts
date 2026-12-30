/** 链接识别与清洗：输入框保留原文，只在采集前统一提取真实地址。 */
const WECHAT = /https?:\/\/(mp\.weixin\.qq\.com|weixin\.qq\.com)\/[^\s"'<>]+/i;
const XHS = /https?:\/\/(?:[\w-]+\.)*(?:xiaohongshu|xhslink)\.com\/[^\s"'<>`]+/i;
const CANDIDATE = /https?:\/\/[A-Za-z0-9\-._~:/?#[\]@!$&()*+,;=%]+/g;
const TRAILING = new Set(['.', ',', ';', ':', '!', '?', ')', ']', '}']);

function candidates(text: string): string[] {
  const result: string[] = [];
  const matches = text.match(CANDIDATE);
  if (!matches) return result;
  for (const raw of matches) {
    let value = raw;
    while (value.length > 0 && TRAILING.has(value[value.length - 1])) {
      value = value.slice(0, -1);
    }
    if (value.length > 0) result.push(value);
  }
  return result;
}

function compact(text: string): string {
  return text.replace(/[\s\u3000]/g, '');
}

function findSupported(text: string): string | null {
  for (const candidate of candidates(text)) {
    if (WECHAT.test(candidate) || XHS.test(candidate)) return candidate;
  }
  return null;
}

function findNetwork(text: string): string | null {
  for (const candidate of candidates(text)) {
    try {
      const parsed = new URL(candidate);
      if ((parsed.protocol === 'http:' || parsed.protocol === 'https:') && parsed.host.length > 0) {
        return candidate;
      }
    } catch {
      // 忽略异常候选
    }
  }
  return null;
}

export const LinkCleaner = {
  /** 从分享文本中提取第一个微信或小红书链接。 */
  supportedURL(text: string): string | null {
    return findSupported(text) ?? findSupported(compact(text));
  },

  /** 任意采集入口都先执行：从混合文本中提取可用的 HTTP(S) 地址。 */
  normalizeCrawlURL(text: string): string | null {
    return findNetwork(text) ?? findNetwork(compact(text));
  },

  isWechat(url: string): boolean {
    return /weixin\.qq\.com/i.test(url);
  },

  hostOf(url: string): string {
    try {
      return new URL(url).host;
    } catch {
      return '';
    }
  },
};
