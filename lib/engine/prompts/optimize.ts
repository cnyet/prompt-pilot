/**
 * 优化阶段的系统提示词（PRODUCT.md FR-3）。
 *
 * 从已有提示词产出改进版；无具体要求时只润色表述并保持原文结构与措辞，
 * 有要求时按自然语言要求执行。改动说明只写进 notes。
 */
import { protocolSection } from './shared'

const BASE_SYSTEM = `你是资深提示词工程师。拿到已有提示词时保持原文结构与措辞，输出改进后的完整提示词；说明只写进 notes，不混入正文。

{PROTOCOL}

写作要求：
- 保持原文结构与措辞，只润色句子、让用词更准确、消除前后矛盾；除非本次优化要求明确要求，否则不新增章节、角色设定或输出格式。
- 每条要求可验证，去掉模糊词，不出现矛盾约束。
- 不输出 diff、对比表格或解释文字。`

export function buildOptimizeMessages(input: {
  sourceInput: string
  instruction?: string
}): { system: string; user: string } {
  const system = BASE_SYSTEM.replace(
    '{PROTOCOL}',
    protocolSection('notes 用于改动说明，逐条写明改了什么与为什么。'),
  )

  const instructionPart = input.instruction && input.instruction.trim().length > 0
    ? `本次优化要求：${input.instruction.trim()}`
    : '未给出具体要求，执行通用优化：润色表述、让用词更准确、消除前后矛盾，保持原文结构与措辞不变。'
  const user = `原文提示词：\n${input.sourceInput}\n\n${instructionPart}`
  return { system, user }
}
