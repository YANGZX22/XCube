export interface InlineMarkdownSpan {
  text: string
  bold: boolean
  code: boolean
}

export enum TermsBlockKind {
  SECTION_HEADING = 'section_heading',
  NUMBERED_ITEM = 'numbered_item',
  BULLET_ITEM = 'bullet_item',
  PARAGRAPH = 'paragraph',
  DIVIDER = 'divider'
}

export interface TermsMarkdownBlock {
  id: string
  kind: TermsBlockKind
  /** 用于 NUMBERED_ITEM 的编号前缀（如 '1.'） */
  indexLabel?: string
  /** 用于 NUMBERED_ITEM 的加粗小标题（如 '协议双方'） */
  headingSpans?: InlineMarkdownSpan[]
  /** 正文行内片段（支持 **加粗** 与 `行内代码`） */
  spans: InlineMarkdownSpan[]
}

export interface ParsedTermsDocument {
  title: string
  version: string
  effectiveDate: string
  introParagraphs: InlineMarkdownSpan[][]
  blocks: TermsMarkdownBlock[]
}

export interface UserAgreementChangeNotice {
  version: string
  effectiveDate: string
  summaryZh: string[]
  summaryEn: string[]
}

export enum UserAgreementPresentationMode {
  /** 首次进入（如升级至 v2.2.20 或首次安装，尚未确认过协议）——强制确认 */
  INITIAL_CONSENT = 'initial_consent',
  /** 已同意过旧版本协议，当前协议版本号已更新——弹出协议变更提示并强制重新确认 */
  UPDATE_CONSENT = 'update_consent',
  /** 从「关于 XCube」进入——只读查阅 */
  READ_ONLY = 'read_only'
}

/**
 * 当前生效的用户协议版本元数据。
 *
 * 【协议内容同步方式】
 * 直接编辑仓库根目录 TERMS.md 即可；构建时 hvigorfile.ts 会自动将其同步至
 * entry/src/main/resources/rawfile/TERMS.md，应用内原生解析并渲染全部正文与 **加粗**。
 *
 * 【未来发布协议变更弹窗的操作方式】
 * 1. 编辑仓库根目录 TERMS.md（更新协议版本、生效日期及对应条款）；
 * 2. 同步递增 CURRENT_USER_AGREEMENT_VERSION 与 CURRENT_USER_AGREEMENT_EFFECTIVE_DATE；
 * 3. 在 CURRENT_USER_AGREEMENT_CHANGE_NOTICE.summaryZh / summaryEn 填写本次变更要点；
 * 已同意过旧版本的用户在下次启动时会自动弹出「用户协议已更新」变更确认弹窗。
 */
export const CURRENT_USER_AGREEMENT_VERSION: string = '1.0.0'
export const CURRENT_USER_AGREEMENT_EFFECTIVE_DATE: string = '2026-12-17'
export const USER_AGREEMENT_RAWFILE_NAME: string = 'TERMS.md'

export const CURRENT_USER_AGREEMENT_CHANGE_NOTICE: UserAgreementChangeNotice = {
  version: CURRENT_USER_AGREEMENT_VERSION,
  effectiveDate: CURRENT_USER_AGREEMENT_EFFECTIVE_DATE,
  summaryZh: [
    '明确 XCube 仅面向年满 18 周岁的成年用户，以及个人开源项目通过测试链接非商业分发的定位与能力边界。',
    '补充 v2.2.20 之前历史版本的维护范围与升级后数据适用说明。',
    '逐项说明日历读写、模糊/确切定位与麦克风 5 项核心隐私权限的按需用途与管理方式。',
    '说明他人修改再分发、被篡改或来源不明的非官方版本不影响本协议，建议仅通过官方渠道获取。',
    '建立协议版本管理与实质性变更时的主动重新确认机制。'
  ],
  summaryEn: [
    'Clarifies that XCube is for adults aged 18+ and defines the scope of an individually maintained open-source testing release.',
    'Explains maintenance boundaries and data coverage for versions prior to v2.2.20.',
    'Details the on-demand purpose and management of 5 core privacy permissions (calendar, location, and microphone).',
    'Clarifies that modified, redistributed, tampered, or unverified builds by others do not affect this Agreement, and recommends official channels only.',
    'Establishes versioned agreement tracking and re-consent prompts when material changes occur.'
  ]
}

/**
 * 根据本地已同意的协议版本号判断本次启动是否需要弹出用户协议弹窗。
 * - 已同意当前版本：返回 null（不弹窗）
 * - 从未同意过（空字符串）：返回 INITIAL_CONSENT（首次确认弹窗）
 * - 同意过旧版本号（非空且不等于当前版本）：返回 UPDATE_CONSENT（协议变更弹窗）
 */
export function resolvePendingUserAgreementMode(acceptedVersion: string): UserAgreementPresentationMode | null {
  const normalized = acceptedVersion.trim()
  if (normalized === CURRENT_USER_AGREEMENT_VERSION) {
    return null
  }
  if (normalized.length === 0) {
    return UserAgreementPresentationMode.INITIAL_CONSENT
  }
  return UserAgreementPresentationMode.UPDATE_CONSENT
}

/**
 * 解析行内 **加粗** 与 `行内代码` 片段，保留原文本结构用于 ArkUI Span 渲染。
 */
export function parseInlineMarkdownSpans(text: string): InlineMarkdownSpan[] {
  const spans: InlineMarkdownSpan[] = []
  let i = 0
  let buffer = ''
  const flushBuffer = (): void => {
    if (buffer.length > 0) {
      spans.push({ text: buffer, bold: false, code: false })
      buffer = ''
    }
  }
  while (i < text.length) {
    if (text[i] === '*' && i + 1 < text.length && text[i + 1] === '*') {
      const end = text.indexOf('**', i + 2)
      if (end !== -1) {
        flushBuffer()
        const inner = text.substring(i + 2, end)
        if (inner.length > 0) {
          // 去掉加粗片段内部的反引号以保持整段视觉统一
          spans.push({ text: inner.replace(/`/g, ''), bold: true, code: false })
        }
        i = end + 2
        continue
      }
    }
    if (text[i] === '`') {
      const end = text.indexOf('`', i + 1)
      if (end !== -1) {
        flushBuffer()
        const inner = text.substring(i + 1, end)
        if (inner.length > 0) {
          spans.push({ text: inner, bold: false, code: true })
        }
        i = end + 1
        continue
      }
    }
    buffer += text[i]
    i += 1
  }
  flushBuffer()
  return spans
}

/**
 * 直接解析仓库根目录同步过来的 TERMS.md 原文。
 */
export function parseTermsMarkdown(markdown: string): ParsedTermsDocument {
  let title = 'XCube 用户协议'
  let version = CURRENT_USER_AGREEMENT_VERSION
  let effectiveDate = CURRENT_USER_AGREEMENT_EFFECTIVE_DATE
  const introParagraphs: InlineMarkdownSpan[][] = []
  const blocks: TermsMarkdownBlock[] = []

  const lines = markdown.replace(/\r\n/g, '\n').split('\n')
  let inHeaderArea = true
  let blockIndex = 0

  for (let idx = 0; idx < lines.length; idx++) {
    const rawLine = lines[idx]
    const trimmed = rawLine.trim()
    if (trimmed.length === 0) {
      continue
    }

    // 1. 文档一级标题（# XCube 用户协议（User Agreement））
    if (trimmed.startsWith('# ') && !trimmed.startsWith('## ')) {
      const rawTitle = trimmed.substring(2).trim()
      const parenIdx = rawTitle.indexOf('（')
      title = parenIdx > 0 ? rawTitle.substring(0, parenIdx).trim() : rawTitle
      continue
    }

    // 2. 顶部元信息列表（- **协议版本**：v1.0.0 等）
    if (inHeaderArea && trimmed.startsWith('- **')) {
      const versionMatch = trimmed.match(/协议版本\*\*[：:]\s*v?([0-9A-Za-z._-]+)/)
      if (versionMatch && versionMatch[1]) {
        version = versionMatch[1].trim()
      }
      const dateMatch = trimmed.match(/生效日期\*\*[：:]\s*([0-9-]+)/)
      if (dateMatch && dateMatch[1]) {
        effectiveDate = dateMatch[1].trim()
      }
      continue
    }

    // 3. 顶部引言（> ...）
    if (inHeaderArea && trimmed.startsWith('>')) {
      const quoteText = trimmed.substring(1).trim()
      if (quoteText.length > 0) {
        introParagraphs.push(parseInlineMarkdownSpans(quoteText))
      }
      continue
    }

    // 4. 分隔线（---）
    if (trimmed === '---' || trimmed === '***') {
      if (inHeaderArea) {
        inHeaderArea = false
      } else {
        blocks.push({
          id: `b_${blockIndex++}`,
          kind: TermsBlockKind.DIVIDER,
          spans: []
        })
      }
      continue
    }

    inHeaderArea = false

    // 5. 二级章节标题（## 一、...）
    if (trimmed.startsWith('## ')) {
      const headingText = trimmed.substring(3).trim()
      blocks.push({
        id: `b_${blockIndex++}`,
        kind: TermsBlockKind.SECTION_HEADING,
        spans: parseInlineMarkdownSpans(headingText)
      })
      continue
    }

    // 6. 编号条款（1. **小标题**：正文 或 1. **小标题**）
    const numberedMatch = trimmed.match(/^(\d+\.)\s+(.*)$/)
    if (numberedMatch) {
      const indexLabel = numberedMatch[1]
      const rest = numberedMatch[2].trim()
      const boldLeadMatch = rest.match(/^\*\*(.+?)\*\*(?:[：:]\s*(.*))?$/)
      if (boldLeadMatch) {
        const headingText = boldLeadMatch[1].trim()
        const bodyText = (boldLeadMatch[2] ?? '').trim()
        blocks.push({
          id: `b_${blockIndex++}`,
          kind: TermsBlockKind.NUMBERED_ITEM,
          indexLabel: indexLabel,
          headingSpans: parseInlineMarkdownSpans(`**${headingText}**`),
          spans: bodyText.length > 0 ? parseInlineMarkdownSpans(bodyText) : []
        })
      } else {
        blocks.push({
          id: `b_${blockIndex++}`,
          kind: TermsBlockKind.NUMBERED_ITEM,
          indexLabel: indexLabel,
          spans: parseInlineMarkdownSpans(rest)
        })
      }
      continue
    }

    // 7. 无序列表项（- ...）
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      const bulletText = trimmed.substring(2).trim()
      blocks.push({
        id: `b_${blockIndex++}`,
        kind: TermsBlockKind.BULLET_ITEM,
        spans: parseInlineMarkdownSpans(bulletText)
      })
      continue
    }

    // 8. 普通段落（含 > 引用正文剥离前缀）
    const paragraphText = trimmed.startsWith('>') ? trimmed.substring(1).trim() : trimmed
    if (paragraphText.length > 0) {
      blocks.push({
        id: `b_${blockIndex++}`,
        kind: TermsBlockKind.PARAGRAPH,
        spans: parseInlineMarkdownSpans(paragraphText)
      })
    }
  }

  return {
    title: title,
    version: version,
    effectiveDate: effectiveDate,
    introParagraphs: introParagraphs,
    blocks: blocks
  }
}
