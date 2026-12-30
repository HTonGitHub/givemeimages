/** JS 字符串转义与 HTML 实体的统一还原。 */
export const TextDecoding = {
  /** 还原 \x41、\u4E2D、\n、\/ 这类脚本转义。 */
  unescape(value: string): string {
    let result = '';
    let i = 0;
    while (i < value.length) {
      const ch = value[i];
      if (ch !== '\\') {
        result += ch;
        i += 1;
        continue;
      }
      const next = value[i + 1];
      if (next === undefined) {
        result += ch;
        break;
      }
      if (next === 'x' || next === 'u') {
        const length = next === 'x' ? 2 : 4;
        const hex = value.slice(i + 2, i + 2 + length);
        if (hex.length === length && /^[0-9a-fA-F]+$/.test(hex)) {
          result += String.fromCharCode(parseInt(hex, 16));
          i += 2 + length;
          continue;
        }
        result += ch;
        i += 1;
        continue;
      }
      switch (next) {
        case 'n':
          result += '\n';
          i += 2;
          break;
        case 'r':
          result += '\r';
          i += 2;
          break;
        case 't':
          result += '\t';
          i += 2;
          break;
        case '/':
        case '"':
        case '\\':
        case "'":
          result += next;
          i += 2;
          break;
        default:
          result += ch;
          i += 1;
          break;
      }
    }
    return result;
  },

  /** 还原常见 HTML 实体。 */
  entities(value: string): string {
    return value
      .replace(/&amp;/g, '&')
      .replace(/&quot;/g, '"')
      .replace(/&#39;/g, "'")
      .replace(/&#x27;/g, "'")
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&nbsp;/g, ' ');
  },

  /** 组合还原（脚本转义 + 实体）。 */
  decode(value: string): string {
    return TextDecoding.entities(TextDecoding.unescape(value));
  },
};
