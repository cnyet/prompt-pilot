# Template Body Prefill Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make every template's "用它开始" put the full prompt body into the studio's optimize composer while preserving the template category as target type.

**Architecture:** Change the pure prefill resolver so all templates resolve to optimize mode with `body` as input; let the optimize submission path pass `targetType` through `/api/generate` so records keep image/video categories. No API schema additions, no UI components, no model-protocol changes.

**Tech Stack:** TypeScript, React, Next.js App Router, Zod, Vitest, pnpm.

**Spec:** `docs/superpowers/specs/2026-12-11-template-body-prefill-design.md`

## Global Constraints

- 术语沿用 `CONTEXT.md`：模板、优化、用它开始、目标类型。
- `PRODUCT.md` FR-7.3、`CONTEXT.md` 模板定义、`DESIGN.md` 模板卡段落需同步更新。
- 无新依赖；`lib/llm/types.ts` 冻结。
- 共享输出协议与生成提示词不改。
- 四个既有未提交文件 `.agent/memory/ACTIVE_CONTEXT.md`、`.agent/memory/conversation-accuracy-state.json`、`.agent/memory/session-summary.md`、`.claude/settings.json` 属于用户，不修改、不暂存、不提交。
- 验证命令：`node ~/.claude/scripts/claude-project-harness-check.mjs .`、`pnpm run typecheck`、`pnpm test`、`pnpm build`。

## Review Focus

- 自定义生成模板 `body` 为空时仍回落到说明、标题，且不抛错 → Task 1 更新 fallback 测试，使用空 `body`。
- 图片/视频模板预填后，首轮优化记录的 targetType 仍是 image/video → Task 2 更新路由测试并断言落库值。
- 用户进入工作台后切换模式，`originTemplateId` 不再冒充模板来源 → Task 1 保留现有 `originTemplateIdForMode` 测试不动。
- 优化输入上限 8000 字仍生效，模板正文超限时仍禁用提交 → Task 1 的 composer 测试保留现有校验断言。
- 直接调用生成模式不受影响，仍按原逻辑使用示例需求与目标类型 → Task 2 的 `generate-v3-route.test.ts` 现有 generate 用例保持通过。

---

### Task 1: Resolve every template to optimize prefill

**Files:**
- Modify: `lib/templates-v3.ts:102-120`
- Modify: `tests/unit/templates-v3.test.ts:70-136`
- Modify: `tests/unit/studio-v3/composer.test.ts:49-67`
- Modify: `tests/integration/templates-seed.test.ts:175-188`

**Interfaces:**
- Consumes: `TemplatePrefillSource` fields `body`, `description`, `title`, `category` from `lib/templates-v3.ts`.
- Produces: `resolveTemplatePrefill(source): TemplatePrefill | null` with `mode: 'optimize'` for every template, `sourceInput` from trimmed `body` with description/title fallback, `targetType` from category.

- [ ] **Step 1: Write failing tests**

In `tests/unit/templates-v3.test.ts`, replace the generate-prefill assertions in `describe('resolveTemplatePrefill', ...)`:
- A text generate-mode card with `exampleInput: '帮我写个周报'` and `body: '你是一名行政助理。'` must resolve to `mode: 'optimize'`, `sourceInput: '你是一名行政助理。'`, `targetType: 'text'`.
- A card with `body: '  正文  '` must resolve to `sourceInput: '正文'`.
- Fallback tests must set `body` to blank and assert description then title fallback, still `mode: 'optimize'`.
- Keep the video optimize test and the all-blank `null` test.

In `tests/unit/studio-v3/composer.test.ts`, update the case at lines 49-67: a seeded draft with `mode: 'optimize'`, `sourceInput: '你是一名行政助理。'`, `targetType: 'image'` must produce `state.mode === 'optimize'` and populate `state.optimize` with that source and target type while `state.generate` stays empty.

In `tests/integration/templates-seed.test.ts`, update the loop at lines 175-188: for all `BUILTIN_TEMPLATES`, `prefill!.mode` must be `'optimize'`, `prefill!.sourceInput` must equal `template.body.trim()`, and `prefill!.targetType` must equal `template.category`.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `pnpm exec vitest run tests/unit/templates-v3.test.ts tests/unit/studio-v3/composer.test.ts tests/integration/templates-seed.test.ts`
Expected: FAIL because generate templates still resolve to generate mode and example input.

- [ ] **Step 3: Implement the resolver change**

In `lib/templates-v3.ts:102-120`, set `preferred = source.body` for all templates and return `mode: 'optimize'`. Keep `targetType = toTemplateCategory(source.category)`, the description/title fallback, and the empty-result `null` branch unchanged. Update the function's doc comment to say all templates prefill the body in optimize mode.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `pnpm exec vitest run tests/unit/templates-v3.test.ts tests/unit/studio-v3/composer.test.ts tests/integration/templates-seed.test.ts`
Expected: PASS, all existing assertions in those files still pass.

- [ ] **Step 5: Commit**

```bash
git add lib/templates-v3.ts tests/unit/templates-v3.test.ts tests/unit/studio-v3/composer.test.ts tests/integration/templates-seed.test.ts
git commit -m "feat(templates): prefill full body in optimize mode"
```

### Task 2: Preserve target type on template optimization requests

**Files:**
- Modify: `app/api/generate/route.ts:39,80`
- Modify: `components/studio-v3/StudioWorkspace.tsx:297-305`
- Modify: `tests/integration/generate-v3-route.test.ts:88-98`
- Modify: `PRODUCT.md:150`
- Modify: `CONTEXT.md:19`
- Modify: `DESIGN.md:358`

**Interfaces:**
- Consumes: `TemplatePrefill.targetType` from Task 1 and `ComposerDraft.targetType` from `components/studio-v3/composer.ts`.
- Produces: `POST /api/generate` accepts `targetType` in optimize mode and passes it to `createRecord`; `postGenerate` call from the optimize branch includes `targetType`.

- [ ] **Step 1: Write the failing route test**

In `tests/integration/generate-v3-route.test.ts`, replace the case "优化模式忽略 targetType，记录存 text" with "优化模式保留 targetType": send `{ mode: 'optimize', sourceInput: '写周报', targetType: 'image' }` and assert the created record's `targetType` is `'image'`. Keep surrounding generate-mode cases untouched.

- [ ] **Step 2: Run the test to verify it fails**

Run: `pnpm exec vitest run tests/integration/generate-v3-route.test.ts`
Expected: FAIL, record still stores `text`.

- [ ] **Step 3: Implement target type passthrough**

In `app/api/generate/route.ts`, change `const targetType = ...` to `input.targetType ?? 'text'` for both modes. In `components/studio-v3/StudioWorkspace.tsx`, add `targetType: draft.targetType` to the optimize-mode `postGenerate` body. Do not change `buildGenerateMessages` usage, validation limits, or idempotency handling.

- [ ] **Step 4: Run the route test to verify it passes**

Run: `pnpm exec vitest run tests/integration/generate-v3-route.test.ts`
Expected: PASS, all cases in that file pass.

- [ ] **Step 5: Update the source-of-truth docs**

Change:
- `PRODUCT.md` FR-7.3 to: all templates prefill their body in optimize mode and keep the template category as target type.
- `CONTEXT.md` 模板 definition to the same behavior.
- `DESIGN.md` Template Card content line to the same behavior.
Do not change FR-7.1, FR-7.2, FR-7.4, FR-7.5, or FR-7.6.

- [ ] **Step 6: Run full verification**

Run:
```
node ~/.claude/scripts/claude-project-harness-check.mjs .
pnpm run typecheck
pnpm test
pnpm build
```
Expected: harness checks pass; typecheck clean; all tests pass; build succeeds.

- [ ] **Step 7: Commit**

```bash
git add app/api/generate/route.ts components/studio-v3/StudioWorkspace.tsx tests/integration/generate-v3-route.test.ts PRODUCT.md CONTEXT.md DESIGN.md docs/superpowers/specs/2026-12-11-template-body-prefill-design.md docs/superpowers/plans/2026-12-11-template-body-prefill.md
git commit -m "feat(templates): keep target type when optimizing from a template"
```

Verify the four pre-existing dirty files remain unstaged and uncommitted.
