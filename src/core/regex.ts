export type RegexMatch = { index: number; groups: string[] };

/** 全局扫描，返回每次匹配的分组数组（groups[0] 为整段匹配）。 */
export function matchAll(text: string, pattern: RegExp): RegexMatch[] {
  const flags = pattern.flags.includes('g') ? pattern.flags : `${pattern.flags}g`;
  const rx = new RegExp(pattern.source, flags);
  const result: RegexMatch[] = [];
  let m: RegExpExecArray | null;
  while ((m = rx.exec(text)) !== null) {
    result.push({ index: m.index, groups: Array.from(m) as string[] });
    if (m[0].length === 0) rx.lastIndex += 1;
  }
  return result;
}

export function firstGroups(text: string, pattern: RegExp): string[] | null {
  const matches = matchAll(text, pattern);
  return matches.length > 0 ? matches[0].groups : null;
}

export function isMatch(text: string, pattern: RegExp): boolean {
  return matchAll(text, pattern).length > 0;
}

/** 从 from 开始找 needle，返回下标或 -1。 */
export function indexOfFrom(text: string, needle: string, from: number): number {
  if (from < 0 || from > text.length) return -1;
  return text.indexOf(needle, from);
}

/**
 * 从 start（指向 open 字符）开始扫描配对的 close，返回 close 的下标。
 * 会跳过引号包裹的内容，避免被字符串里的括号干扰。
 */
export function scanBalanced(
  text: string,
  start: number,
  open: string,
  close: string,
  quotes: string = '"'
): number {
  if (start < 0 || start >= text.length || text[start] !== open) return -1;
  let depth = 0;
  let inString = false;
  let quote = '';
  let escaped = false;
  for (let i = start; i < text.length; i += 1) {
    const ch = text[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === quote) inString = false;
      continue;
    }
    if (quotes.includes(ch)) {
      inString = true;
      quote = ch;
      continue;
    }
    if (ch === open) depth += 1;
    else if (ch === close) {
      depth -= 1;
      if (depth === 0) return i;
    }
  }
  return -1;
}

/** 扫描出顶层 {...} 对象文本。 */
export function scanObjects(text: string, quotes: string = '"'): string[] {
  const objects: string[] = [];
  let depth = 0;
  let objectStart = -1;
  let inString = false;
  let quote = '';
  let escaped = false;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === quote) inString = false;
      continue;
    }
    if (quotes.includes(ch)) {
      inString = true;
      quote = ch;
      continue;
    }
    if (ch === '{') {
      if (depth === 0) objectStart = i;
      depth += 1;
    } else if (ch === '}') {
      depth -= 1;
      if (depth === 0 && objectStart >= 0) {
        objects.push(text.slice(objectStart, i + 1));
        objectStart = -1;
      }
    }
  }
  return objects;
}
