import { Directory, File, Paths } from 'expo-file-system';
import { Asset, requestPermissionsAsync } from 'expo-media-library';
import { fetchImageBinary } from './http';

/** 下载网络原图并写入系统相册。 */

function ensureCacheDir(): Directory {
  const dir = new Directory(Paths.cache, 'gmi-save');
  if (!dir.exists) {
    try {
      dir.create({ intermediates: true });
    } catch {
      // 已存在时忽略
    }
  }
  return dir;
}

function extensionFor(url: string, contentTypeHint?: string): string {
  const path = url.split('?')[0].toLowerCase();
  const fromPath = /\.(jpe?g|png|gif|webp|heic|heif)$/.exec(path);
  if (fromPath) return fromPath[1] === 'jpeg' ? 'jpg' : fromPath[1];
  if (contentTypeHint && /png/.test(contentTypeHint)) return 'png';
  if (contentTypeHint && /gif/.test(contentTypeHint)) return 'gif';
  if (contentTypeHint && /webp/.test(contentTypeHint)) return 'webp';
  return 'jpg';
}

async function saveOne(url: string, index: number): Promise<boolean> {
  try {
    const buffer = await fetchImageBinary(url);
    const dir = ensureCacheDir();
    const file = new File(dir, `gmi-${Date.now()}-${index}.${extensionFor(url)}`);
    await file.write(new Uint8Array(buffer));
    await Asset.create(file.uri);
    try {
      file.delete();
    } catch {
      // 清理失败不影响结果
    }
    return true;
  } catch {
    return false;
  }
}

export async function saveAll(urls: string[]): Promise<{ success: number; failed: number }> {
  if (urls.length === 0) return { success: 0, failed: 0 };
  let permission = await requestPermissionsAsync(true);
  if (!permission.granted) {
    permission = await requestPermissionsAsync(false);
  }
  if (!permission.granted) {
    return { success: 0, failed: urls.length };
  }

  let success = 0;
  let failed = 0;
  let cursor = 0;

  const workers = new Array(Math.min(3, urls.length)).fill(0).map(async () => {
    while (cursor < urls.length) {
      const index = cursor;
      cursor += 1;
      const ok = await saveOne(urls[index], index);
      if (ok) success += 1;
      else failed += 1;
    }
  });

  await Promise.all(workers);
  return { success, failed };
}
