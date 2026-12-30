import { File, Paths } from 'expo-file-system';

/** 自定义背景：一张图片存沙盒，按屏幕比例填充并叠加可调遮罩。 */

const BACKGROUND_NAME = 'background.jpg';

function backgroundFile(): File {
  return new File(Paths.document, BACKGROUND_NAME);
}

export function loadBackgroundUri(): string | null {
  try {
    const file = backgroundFile();
    return file.exists ? file.uri : null;
  } catch {
    return null;
  }
}

/** 把裁剪后的图片复制进沙盒，返回本地 uri。 */
export async function persistBackground(sourceUri: string): Promise<string> {
  const dest = backgroundFile();
  if (dest.exists) {
    try {
      dest.delete();
    } catch {
      // 忽略
    }
  }
  const source = new File(sourceUri);
  await source.copy(dest);
  return dest.uri;
}

export function clearBackground(): void {
  try {
    const file = backgroundFile();
    if (file.exists) file.delete();
  } catch {
    // 忽略
  }
}
