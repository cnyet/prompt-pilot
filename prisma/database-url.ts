import { isAbsolute, resolve } from 'node:path'

/**
 * Prisma 7 CLI 与 SQLite driver adapter 都按 cwd 解析相对 `file:` 路径；
 * 本项目沿用 Prisma 6 的口径，相对路径基于 schema 目录 `prisma/`。
 * 这样现有 DATABASE_URL 与已落库数据仍指向同一个 SQLite 文件。
 */
export function resolveDatabaseUrl(url: string | undefined): string {
  if (!url?.trim()) {
    throw new Error('DATABASE_URL 未配置')
  }
  const path = url.replace(/^file:/, '')
  if (url.startsWith('file:') && path && path !== ':memory:' && !isAbsolute(path)) {
    return `file:${resolve(process.cwd(), 'prisma', path)}`
  }
  return url
}
