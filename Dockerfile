# PromptPilot 交付镜像。
# 目标平台固定 linux/amd64（ECS x86_64 / Alibaba Cloud Linux 3）。
# Prisma native 引擎必须在同一目标平台阶段内生成，绝不复制本机 darwin-arm64 产物。
# 构建与运行同为 node:24-bookworm-slim（Debian glibc / OpenSSL 3 → debian-openssl-3.0.x）。
# 代理变量显式声明为构建参数：宿主 shell 的代理不会被容器自动继承，
# deploy.sh 会按这些名字逐个 --build-arg 传入，并以 --network=host 让只监听
# 宿主回环的代理在 RUN 内可达；仅在构建阶段可见，不写入运行镜像。
ARG HTTP_PROXY
ARG HTTPS_PROXY
ARG NO_PROXY
ARG http_proxy
ARG https_proxy
ARG no_proxy
FROM --platform=linux/amd64 node:24-bookworm-slim AS base
# base 阶段的 corepack 下载也需要代理。
ARG HTTP_PROXY
ARG HTTPS_PROXY
ARG NO_PROXY
ARG http_proxy
ARG https_proxy
ARG no_proxy
WORKDIR /app
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
# 不走 GitHub release：better-sqlite3 预编译包改用可直达的镜像；
# npm 包也走同一镜像，避免构建期依赖单一出口。
ENV npm_config_registry=https://registry.npmmirror.com \
    npm_config_better_sqlite3_binary_host_mirror=https://registry.npmmirror.com/-/binary/better-sqlite3
# corepack 固定 pnpm 10.14.0。pnpm 10 默认拦截依赖构建脚本，
# 用 onlyBuiltDependencies 放行 Prisma 原生包与 better-sqlite3（Prisma 7 driver adapter），
# 让 native 模块在安装阶段固化进镜像。
RUN corepack enable \
 && corepack prepare pnpm@10.14.0 --activate \
 && printf "onlyBuiltDependencies:\n  - '@prisma/client'\n  - '@prisma/engines'\n  - 'better-sqlite3'\n  - 'prisma'\n" > /app/pnpm-workspace.yaml

# 构建阶段：全量依赖（含 devDependencies）→ 目标平台内 generate → build。
FROM base AS builder
# 在阶段内重新声明，使 RUN 中的 apt / pnpm / corepack 能看到代理变量。
ARG HTTP_PROXY
ARG HTTPS_PROXY
ARG NO_PROXY
ARG http_proxy
ARG https_proxy
ARG no_proxy
# Prisma 7 的 better-sqlite3 预编译包在 ECS 网络下可能下载超时；
# 仅在 builder 阶段放行源码编译工具链，运行镜像不带这些包。
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 make g++ \
 && apt-get clean
# generate 不需要连接数据库，但 prisma.config.ts 会校验 DATABASE_URL；
# 给构建阶段一个非机密的占位值，真实值只在运行阶段注入。
ENV DATABASE_URL="file:../data/app.db"
COPY package.json pnpm-lock.yaml ./
COPY prisma ./prisma
RUN pnpm install --frozen-lockfile
COPY . .
RUN pnpm db:generate
RUN pnpm build

# 运行阶段：只带 .next/、生产依赖、package.json、prisma/ 与目标平台 Prisma client。
FROM base AS runner
# runner 内仍要 pnpm install 原生依赖，代理只在安装期需要。
ARG HTTP_PROXY
ARG HTTPS_PROXY
ARG NO_PROXY
ARG http_proxy
ARG https_proxy
ARG no_proxy
# 只固化非机密默认值；密钥不进镜像、不进产物，由设置页或 --env-file 注入。
# 优化模型刻意不固化；未单独配置时由 lib/llm/registry.ts 回落复用生成模型（FR-8.3）。
# PATH 前置 node_modules/.bin，使 CMD 里的 next 可直接解析为 PID 1。
ENV NODE_ENV=production \
    DATABASE_URL="file:/var/lib/prompt-pilot/app.db" \
    ARK_BASE_URL="https://opencode.ai/inference/go/openai/v1" \
    ARK_MODEL_GENERATE="deepseek-v4.1-flash" \
    PATH="/app/node_modules/.bin:${PATH}"
# 构建所需最小集合（来自干净上下文；.npmrc / data/ / .env* 已由 .dockerignore 排除）。
COPY package.json pnpm-lock.yaml ./
COPY next.config.ts ./
COPY prisma.config.ts ./
COPY prisma ./prisma
COPY scripts/docker-entrypoint.sh ./scripts/docker-entrypoint.sh
COPY --from=builder /app/.next ./.next
# 仅生产依赖；prisma CLI 已移入 dependencies 供 entrypoint 的 db push 使用。
# 在目标平台阶段再次 generate，确保运行镜像的 native 引擎就是 linux/amd64。
# 排除 .npmrc 后 pnpm 用镜像内默认 store，不依赖本机 store / cache 路径。
RUN pnpm install --prod --frozen-lockfile \
 && pnpm db:generate \
 && chmod +x ./scripts/docker-entrypoint.sh

# 容器默认监听 3100；实际只映射宿主回环 127.0.0.1:3100，不对公网开放。
EXPOSE 3100
# 首启初始化后由 exec 把信号交给 next start（PID 1 正确收 SIGTERM）。
ENTRYPOINT ["/app/scripts/docker-entrypoint.sh"]
CMD ["next", "start", "-p", "3100"]
