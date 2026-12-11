# Optimize Preserves Original Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make studio optimize mode polish the existing prompt in place instead of emitting generate-style structured output.

**Architecture:** Change only the optimize system prompt and its no-instruction default branch; the shared metadata protocol, routes, splitter, and UI remain untouched. Single-task change locked by prompt-level unit tests and a product-doc update.

**Tech Stack:** TypeScript, Vitest, Next.js App Router, pnpm.

**Spec:** `docs/superpowers/specs/2026-12-11-optimize-preserve-original-design.md`

## Global Constraints

- `lib/llm/types.ts` 冻结，不改。
- 共享输出协议 `lib/engine/prompts/shared.ts` 不改；标题与 notes 仍按 FR-6.3、FR-3.4 工作。
- 术语沿用 `CONTEXT.md`：优化、继续优化、改动说明、迭代；界面文案不写感叹号、em dash、emoji。
- 无界面变更，不改 `DESIGN.md`。
- 四个既有未提交文件 `.agent/memory/ACTIVE_CONTEXT.md`、`.agent/memory/conversation-accuracy-state.json`、`.agent/memory/session-summary.md`、`.claude/settings.json` 属于用户，不修改、不暂存、不提交。
- 验证命令：`node ~/.claude/scripts/claude-project-harness-check.mjs .`、`pnpm run typecheck`、`pnpm test`、`pnpm build`。

## Review Focus

- 用户给出明确结构要求（如「补一个角色设定」）时不得被新的保留约束吞掉 → 在任务 1 中保留并运行「instruction 原样进入 user 消息」断言。
- 原文只有一段话时不得被重组为多段章节 → 任务 1 的测试断言优化 system 含「保持原文结构与措辞」「不新增章节」，且无要求分支不含「补角色」。
- 原文缺少角色、上下文、边界时不得自动补 → 同一测试断言无要求分支不含「输出格式与边界」。
- 改动说明不得混入正文、notes 最多 3 条 → 现有 `tests/unit/engine/prompts.test.ts` 的共享协议断言必须继续通过。
- 真实模型可能自行重组，提示词测试无法保证每次生成结果 → 明确记录为残余风险，不做输出后守门（设计已弃用该方案）。

---

### Task 1: Make optimize polish in place

**Files:**
- Modify: `lib/engine/prompts/optimize.ts`
- Modify: `tests/unit/engine/prompts.test.ts`
- Modify: `PRODUCT.md` (FR-3.1)

**Interfaces:**
- Consumes: `protocolSection(notesUsage: string): string` from `lib/engine/prompts/shared.ts` (unchanged).
- Produces: `buildOptimizeMessages(input: { sourceInput: string; instruction?: string }): { system: string; user: string }` with identical signature.

- [ ] **Step 1: Write the failing test**

在 `tests/unit/engine/prompts.test.ts` 的 `describe('v3 系统提示词', ...)` 内新增一条测试 `optimize：无要求时保持原文结构，不补角色与章节`，断言：
- `buildOptimizeMessages({ sourceInput: '原提示词' }).system` 同时包含 `保持原文结构与措辞` 与 `不新增章节`
- 同一调用的 `user` 不包含 `补角色`，也不包含 `输出格式与边界`
- `buildOptimizeMessages({ sourceInput: '原提示词', instruction: '请补一个角色设定' }).user` 包含 `请补一个角色设定`

保留现有 `optimize：带要求时要求进入 user 消息` 与共享协议测试，不改动其断言。

- [ ] **Step 2: Run the test to verify it fails**

Run: `pnpm exec vitest run tests/unit/engine/prompts.test.ts`
Expected: FAIL，新断言找不到 `保持原文结构与措辞` / `不新增章节`，且 `user` 仍含 `补角色`。

- [ ] **Step 3: Implement the prompt change**

在 `lib/engine/prompts/optimize.ts`：
- `BASE_SYSTEM` 首句改为：拿到已有提示词时保持原文结构与措辞，输出改进后的完整提示词；说明只写进 notes，不混入正文。
- `写作要求` 第一条改为：保持原文结构与措辞，只润色句子、让用词更准确、消除前后矛盾；不新增章节、角色设定或输出格式。
- 无 instruction 时的分支文案改为：未给出具体要求，执行通用优化：润色表述、让用词更准确、消除前后矛盾，保持原文结构与措辞不变。
- 带 instruction 时仍原样输出到 `本次优化要求：${instruction}`，不改透传行为。

- [ ] **Step 4: Run the test to verify it passes**

Run: `pnpm exec vitest run tests/unit/engine/prompts.test.ts`
Expected: PASS，全部原有断言与新断言通过。

- [ ] **Step 5: Update the product contract**

在 `PRODUCT.md` FR-3.1 把「无具体要求时执行通用优化：补角色、上下文、输出格式与边界，去模糊词，消除矛盾约束」改为：无具体要求时只润色表述、让用词更准确、消除前后矛盾，保持原文结构与措辞；新增角色、上下文、输出格式与边界仅在用户明确要求时执行。FR-3.2 至 FR-3.6 不动。

- [ ] **Step 6: Run full verification**

Run:
```
node ~/.claude/scripts/claude-project-harness-check.mjs .
pnpm run typecheck
pnpm test
pnpm build
```
Expected: harness 全 pass；typecheck 无错误；`pnpm test` 全部通过（当前基线 546/546，新增 1 条后 547/547）；`pnpm build` 成功。

- [ ] **Step 7: Commit**

```bash
git add lib/engine/prompts/optimize.ts tests/unit/engine/prompts.test.ts PRODUCT.md docs/superpowers/specs/2026-12-11-optimize-preserve-original-design.md docs/superpowers/plans/2026-12-11-optimize-preserve-original.md
git commit -m "fix(studio): keep optimize in place with source structure"
```
确认 `git status` 中四个用户既有 dirty 文件仍未暂存、未提交。
