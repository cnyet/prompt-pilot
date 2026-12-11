import 'dotenv/config'
import { defineConfig } from 'prisma/config'
import { resolveDatabaseUrl } from './prisma/database-url'

// Prisma 7 不再从 schema 读取 datasource url，CLI 统一走这里的配置。
// 数据库 URL 仍由环境变量注入；本地 .env 可选，缺失时不设置任何默认值。
export default defineConfig({
  schema: 'prisma/schema.prisma',
  migrations: {
    path: 'prisma/migrations',
    seed: 'node prisma/seed.ts',
  },
  datasource: {
    url: resolveDatabaseUrl(process.env.DATABASE_URL),
  },
})
