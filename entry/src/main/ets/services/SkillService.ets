import {
  canonicalSkillId,
  isBuiltinSkillId,
  MODEL_CONFIG_SKILL,
  MODEL_CONFIG_UPDATED,
  SKILL_CATALOG_UPDATED,
  THEME_DESIGN_SKILL
} from '../config/BuiltinSkillIds'
import { getSkillOnlineImportService } from './SkillOnlineImportService'
import { getAppPromptLanguage } from '../utils/LocalizedTextUtils'
import { Context } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { checkSkillPath, isSkillMarkdown, normalizeSkillBundle, packSkill, readPackedSkillFile, readStoredSkillMetadata,
  SKILL_ENTRY, SkillFile, skillFileText, skillTextFile, unpackSkill } from '../utils/SkillPackage'
import { SkillPackageStorage } from './SkillPackageStorage'
import { AI_THEME_PROPOSAL, aiThemeSkillDocument, AiThemeChanges, buildAiThemePalette } from '../utils/AiThemeUtils'
import {
  applyModelBillingUpdateToModel,
  applyProviderBalanceUpdate,
  buildConfiguredModelsBillingSnapshot,
  ConfiguredModelsBillingSnapshot,
  MODEL_BILLING_LIST_ACTION,
  MODEL_BILLING_UPDATE_ACTION,
  MODEL_CONFIG_LIST_ACTION,
  MODEL_CONFIG_UPDATE_ACTION,
  ModelBillingBatchResult,
  ModelBillingItemResult,
  ModelBillingUpdateItem,
  modelBillingSkillDocument,
  ProviderBalanceConfigInput,
  ProviderConfigItemResult,
  ProviderConfigUpdateItem
} from '../utils/ModelBillingSkillUtils'
import { ModelInfo, ModelProvider } from '../models/ChatModels'
import { ThemePalette } from '../models/ThemeColors'
import { pickPromptText } from '../utils/PromptLanguageUtils'
import { getThemeService } from './ThemeService'
import { getProviderViewModel } from '../viewmodels/ProviderViewModel'
import { buildSkillSlashCommands, SlashCommandItem } from '../utils/SlashCommandUtils'
import { getPreferencesService, PreferenceKeys, PreferencesService } from './PreferencesService'

@ObservedV2
export class SkillConfig {
  @Trace id: string = ''
  @Trace name: string = ''
  @Trace description: string = ''
  @Trace content: string = ''
  @Trace enabled: boolean = true
  @Trace createdAt: number = 0
  @Trace updatedAt: number = 0
  @Trace groupName: string = ''
  @Trace sourcePath: string = ''
  bundleKey: string = ''
  manualOnly: boolean = false
  paths: string[] = [SKILL_ENTRY]

  constructor(
    id: string = '',
    name: string = '',
    description: string = '',
    content: string = '',
    enabled: boolean = true,
    createdAt: number = 0,
    updatedAt: number = 0
  ) {
    this.id = id
    this.name = name
    this.description = description
    this.content = content
    this.enabled = enabled
    this.createdAt = createdAt
    this.updatedAt = updatedAt
  }
}

export const SKILL_SEARCH_ONLINE_ACTION: string = 'search_online'
export const SKILL_INSPECT_ONLINE_ACTION: string = 'inspect_online'
export const SKILL_INSTALL_FROM_URL_ACTION: string = 'install_from_url'

export interface SkillBatchImportItem {
  name: string
  description: string
  files: SkillFile[]
  enabled?: boolean
  groupName?: string
  sourcePath?: string
}

export interface SkillBatchImportResult {
  importedCount: number
  overwrittenCount: number
  skills: SkillConfig[]
}

interface PreparedBatchEntry {
  name: string
  description: string
  enabled: boolean
  groupName: string
  sourcePath: string
  manualOnly: boolean
  paths: string[]
  blob: Uint8Array
}

interface InstalledSkillSummary {
  skill_id: string
  name: string
  description: string
  subpath?: string
  enabled: boolean
  file_count: number
}

interface UseSkillArgs extends AiThemeChanges {
  action?: string
  skill_id?: string
  skillId?: string
  id?: string
  name?: string
  description?: string
  query?: string
  url?: string
  subpath?: string
  subpaths?: string[]
  install_all?: boolean
  installAll?: boolean
  group?: string
  overwrite?: boolean
  enable?: boolean
  limit?: number | string
  path?: string
  offset?: number
  max_chars?: number | string
  maxChars?: number | string
  include_disabled?: boolean
  includeDisabled?: boolean
  updates?: ModelBillingUpdateItem[]
  provider_updates?: ProviderConfigUpdateItem[]
  providerUpdates?: ProviderConfigUpdateItem[]
  balance_updates?: ProviderConfigUpdateItem[]
  balanceUpdates?: ProviderConfigUpdateItem[]
  provider_id?: string
  providerId?: string
  model_id?: string
  modelId?: string
  balance_config?: ProviderBalanceConfigInput
  balanceConfig?: ProviderBalanceConfigInput
}

interface SkillRecord {
  id: string
  name: string
  description: string
  content: string
  enabled: boolean
  createdAt: number
  updatedAt: number
  bundleKey?: string
  paths?: string[]
  manualOnly?: boolean
  groupName?: string
  sourcePath?: string
  archive?: string
}

class SkillSummary {
  id: string = ''
  name: string = ''
  description: string = ''
  path: string = ''

  constructor(skill: SkillConfig) {
    this.id = skill.id
    this.name = skill.name
    this.description = skill.description
    this.path = `${skill.id}/SKILL.md`
  }
}

class SkillReadOutput {
  current_palette?: ThemePalette
  configured_models?: ConfiguredModelsBillingSnapshot
  ok: boolean = true
  id: string = ''
  name: string = ''
  description: string = ''
  path: string = ''
  content: string = ''
  truncated: boolean = false

  files?: string[]
  encoding: string
  offset: number
  next_offset?: number

  constructor(skill: SkillConfig, path: string, content: string, encoding: string, offset: number, end: number) {
    this.id = skill.id
    this.name = skill.name
    this.description = skill.description
    this.path = skill.id + '/' + path
    this.offset = offset
    this.encoding = encoding
    this.content = content.slice(offset, end)
    this.truncated = end < content.length
    if (this.truncated) this.next_offset = end
    if (path === SKILL_ENTRY) this.files = skill.paths
  }
}

class SkillListOutput {
  ok: boolean = true
  message: string = ''
  skills: SkillSummary[] = []

  constructor(skills: SkillConfig[]) {
    this.message = skills.length > 0
      ? '传入 skill_id 读取 SKILL.md 和文件清单，再用同一 skill_id 和相对 path 读取所需文件。'
      : '当前没有已启用的 skill。'
    for (let i = 0; i < skills.length; i++) {
      this.skills.push(new SkillSummary(skills[i]))
    }
  }
}

class SkillErrorOutput {
  ok: boolean = false
  error: string = ''

  constructor(error: string) {
    this.error = error
  }
}

@ObservedV2
export class SkillService {
  @Trace referenceCommands: SlashCommandItem[] = []
  private static instance: SkillService | null = null
  private preferencesService: PreferencesService
  private hostContext: Context | null = null
  private storage: SkillPackageStorage | null = null
  private pending: Promise<void> = Promise.resolve()
  private readonly defaultAppHelpContent: string = `# 应用使用帮助

本技能用于回答 APP 的使用、配置和功能说明问题。

## 使用方式

- 当用户询问本应用怎么用、功能入口在哪里、某项配置是什么意思、导入导出是否覆盖某类数据、子智能体/工具/技能/记忆/分享/统计/WebDAV/OCR/文档解析等能力如何使用时，先读取本 Skill 再回答。
- APP 支持多模型聊天、助手管理、子智能体、工具调用、联网搜索、MCP Server、Python/数学绘图、Canvas 文档、日程读取/写入、PDF/图片文字提取、主题/字体/输入方式设置、数据导入导出、WebDAV 同步、会话分享和用量统计等能力；具体入口以应用当前界面为准。
- 回答时优先给出具体入口和操作步骤，必要时说明前提条件、限制和注意事项。
- 如果帮助资料没有明确说明，不要编造入口或能力边界；请直接说明“当前帮助中没有明确说明”。
- 如果用户的问题不够具体，而继续回答可能误导，使用 ask_user 工具确认 1 个最关键的问题。

## Skill

在设置的工具中心打开 Skill。可新增技能，也可导入 SKILL.md、ZIP、.skill 包或包含 SKILL.md 的文件夹。点预览后可切换 Markdown 文档。启用后，模型可按相对路径读取技能里引用的文件。

## 子智能体

- 入口：在对话输入区打开工具选择，启用“子智能体”。启用后由主模型自主判断是否需要派出，不会对每个问题强制使用。
- 适用场景：多主题调研、多来源对比、多份材料分别处理等能拆成独立子任务的请求。简单任务或强依赖先后顺序的任务通常不使用。
- 执行方式：主模型一次最多派出 3 个子智能体并行执行。每个子智能体使用独立上下文，看不到主对话历史，且不能继续递归派生子智能体；完成后会把结果交给主模型汇总。
- 工具与检索次数：子智能体继承当前对话已开启的工具。“工具中心 → 每轮检索次数”可分别为联网搜索与知识库查询选择不设限制或 1～10 次；主模型和每个子智能体分别独立计数，不会相互挤占。
- 实时预览：子智能体工具卡片提供“实时预览”入口，可查看每个子智能体的输出、工具调用和执行状态。子智能体发起的 ask_user 提问会以弹窗逐个显示，后到的问题优先回答；主对话仅保留可展开的结果栏。
- 前提：所选模型需完整支持工具调用。`

  private constructor() {
    this.preferencesService = getPreferencesService()
  }

  static getInstance(): SkillService {
    if (SkillService.instance === null) {
      SkillService.instance = new SkillService()
    }
    return SkillService.instance
  }

  async isToolEnabled(): Promise<boolean> {
    return await this.preferencesService.getBoolean(PreferenceKeys.SKILL_TOOL_ENABLED, false)
  }

  async setToolEnabled(enabled: boolean): Promise<void> {
    await this.preferencesService.setBoolean(PreferenceKeys.SKILL_TOOL_ENABLED, enabled)
  }

  initialize(context: Context): void {
    this.hostContext = context
    this.storage = new SkillPackageStorage(context.filesDir + '/skill_packages')
  }

  private store(): SkillPackageStorage {
    if (!this.storage) throw new Error('Skill storage is unavailable')
    return this.storage
  }

  private exclusive<T>(action: () => Promise<T>): Promise<T> {
    const result = this.pending.then(action)
    this.pending = result.then((): void => {}, (): void => {})
    return result
  }

  async loadSkills(): Promise<SkillConfig[]> {
    const raw = await this.preferencesService.getString(PreferenceKeys.SKILL_CONFIGS_JSON, '')
    const skills = raw.trim() ? this.parseRecords(raw)
      .filter((item: SkillRecord): boolean => !isBuiltinSkillId(item.id))
      .map((item: SkillRecord): SkillConfig => this.fromRecord(item)) : [this.createDefaultAppHelpSkill()]
    skills.push(this.themeDesignSkill())
    skills.push(this.modelConfigSkill())
    this.updateReferenceNames(skills)
    return skills
  }

  private updateReferenceNames(skills: SkillConfig[]): void {
    if (skills.length === this.referenceCommands.length && skills.every((skill: SkillConfig, i: number): boolean =>
      skill.id === this.referenceCommands[i].skillId && skill.name === this.referenceCommands[i].skillName)) return
    this.referenceCommands = buildSkillSlashCommands(skills)
  }

  private parseRecords(raw: string): SkillRecord[] {
    const records = JSON.parse(raw) as SkillRecord[]
    if (!Array.isArray(records)) throw new Error('Invalid skill catalog')
    return records
  }

  private fromRecord(item: SkillRecord): SkillConfig {
    if (typeof item.id !== 'string' || !item.id || typeof item.name !== 'string' || !item.name.trim()) {
      throw new Error('Invalid skill identity')
    }
    const skill = new SkillConfig(item.id, item.name, item.description ?? '', item.content ?? '',
      item.enabled !== false, item.createdAt ?? Date.now(), item.updatedAt ?? Date.now())
    skill.manualOnly = item.manualOnly === true
    skill.groupName = typeof item.groupName === 'string' ? item.groupName.trim() : ''
    skill.sourcePath = typeof item.sourcePath === 'string' ? item.sourcePath.trim() : ''
    skill.bundleKey = item.bundleKey ?? ''
    skill.paths = skill.bundleKey && item.paths ? item.paths : [SKILL_ENTRY]
    return skill
  }

  private toRecord(skill: SkillConfig): SkillRecord {
    return { id: skill.id, name: skill.name, description: skill.description, content: skill.content,
      enabled: skill.enabled, createdAt: skill.createdAt, updatedAt: skill.updatedAt,
      bundleKey: skill.bundleKey, paths: skill.paths, manualOnly: skill.manualOnly,
      groupName: skill.groupName || undefined, sourcePath: skill.sourcePath || undefined }
  }

  private async saveIndex(skills: SkillConfig[]): Promise<void> {
    const records = skills.filter((skill: SkillConfig): boolean => !isBuiltinSkillId(skill.id))
      .map((skill: SkillConfig): SkillRecord => this.toRecord(skill))
    await this.preferencesService.setString(PreferenceKeys.SKILL_CONFIGS_JSON, JSON.stringify(records), true)
    const withBuiltins = skills.filter((skill: SkillConfig): boolean => !isBuiltinSkillId(skill.id))
    withBuiltins.push(this.themeDesignSkill())
    withBuiltins.push(this.modelConfigSkill())
    this.updateReferenceNames(withBuiltins)
    this.emitCatalogUpdated()
  }

  private emitCatalogUpdated(): void {
    if (this.hostContext !== null) {
      this.hostContext.eventHub.emit(SKILL_CATALOG_UPDATED)
    }
  }

  private themeDesignSkill(): SkillConfig {
    const language = getAppPromptLanguage()
    const description = pickPromptText(language, '通过对话设计 XCube 的浅色和深色配色。', 'Design light and dark colors for XCube in chat.')
    return new SkillConfig(THEME_DESIGN_SKILL, THEME_DESIGN_SKILL, description,
      aiThemeSkillDocument(THEME_DESIGN_SKILL, description, language), true)
  }

  private modelConfigSkill(): SkillConfig {
    const language = getAppPromptLanguage()
    const description = pickPromptText(language,
      '检索并完善当前所有已配置服务商与模型的配置（最大上下文长度、余额查询、计费币种、峰谷时段、缓存命中与未命中价格等）。',
      'Look up and fill in settings for enabled providers and models (max context length, balance query, billing currency, peak/off-peak hours, and cache-hit/miss pricing).')
    return new SkillConfig(MODEL_CONFIG_SKILL, MODEL_CONFIG_SKILL, description,
      modelBillingSkillDocument(MODEL_CONFIG_SKILL, description, language), true)
  }

  async filesForSkill(skill: SkillConfig): Promise<SkillFile[]> {
    if (!skill.bundleKey) return [skillTextFile(SKILL_ENTRY, skill.content)]
    return unpackSkill(await this.store().read(skill.bundleKey)).files
  }

  async savePackage(skill: SkillConfig, files: SkillFile[]): Promise<void> {
    if (isBuiltinSkillId(skill.id)) throw new Error('Built-in skill')
    const normalized = normalizeSkillBundle(files).files
    for (const file of normalized) {
      if (isSkillMarkdown(file.path)) skillFileText(file)
    }
    const blob = packSkill(normalized)
    await this.exclusive(async (): Promise<void> => {
      const skills = await this.loadSkills()
      const index = skills.findIndex((entry: SkillConfig): boolean => entry.id === skill.id)
      if (skill.id && (index < 0 || skill.bundleKey !== skills[index].bundleKey)) {
        throw new Error('Skill changed since it was opened')
      }
      const now = Date.now()
      const next = new SkillConfig(skill.id || this.buildNewSkillId(skill.name), skill.name.trim(),
        skill.description.trim(), '', skill.enabled, skill.createdAt || now, now)
      const previous = index < 0 ? '' : skills[index].bundleKey
      next.manualOnly = readStoredSkillMetadata(skillFileText(normalized[0]), next.name, next.description).manualOnly
      next.groupName = skill.groupName.trim() || (index >= 0 ? skills[index].groupName : '')
      next.sourcePath = skill.sourcePath.trim() || (index >= 0 ? skills[index].sourcePath : '')
      next.paths = normalized.map((file: SkillFile): string => file.path)
      next.bundleKey = await this.store().write(blob)
      if (index < 0) skills.push(next)
      else skills[index] = next
      try {
        await this.saveIndex(skills)
      } catch (error) {
        await this.store().remove(next.bundleKey)
        throw error as Error
      }
      if (previous) await this.store().remove(previous)
    })
  }

  async saveSkillPackagesBatch(
    items: SkillBatchImportItem[],
    overwrite: boolean = false
  ): Promise<SkillBatchImportResult> {
    if (items.length === 0) {
      return { importedCount: 0, overwrittenCount: 0, skills: [] }
    }
    const prepared: PreparedBatchEntry[] = []
    for (let i = 0; i < items.length; i++) {
      const item = items[i]
      const normalized = normalizeSkillBundle(item.files).files
      for (const file of normalized) {
        if (isSkillMarkdown(file.path)) {
          skillFileText(file)
        }
      }
      let finalName = item.name.trim()
      if (!finalName) {
        finalName = `skill-${i + 1}`
      }
      if (isBuiltinSkillId(canonicalSkillId(finalName.toLowerCase()))) {
        finalName = `${finalName}-imported`
      }
      const meta = readStoredSkillMetadata(skillFileText(normalized[0]), finalName, item.description.trim())
      prepared.push({
        name: finalName,
        description: item.description.trim() || meta.description,
        enabled: item.enabled !== false,
        groupName: (item.groupName ?? '').trim(),
        sourcePath: (item.sourcePath ?? '').trim(),
        manualOnly: meta.manualOnly,
        paths: normalized.map((file: SkillFile): string => file.path),
        blob: packSkill(normalized)
      })
    }

    const savedList: SkillConfig[] = []
    let overwrittenCount = 0
    await this.exclusive(async (): Promise<void> => {
      const skills = await this.loadSkills()
      const stagedKeys: string[] = []
      const obsoleteKeys: string[] = []
      const now = Date.now()
      try {
        for (let i = 0; i < prepared.length; i++) {
          const entry = prepared[i]
          const lowerName = entry.name.toLowerCase()
          const existingIndex = overwrite
            ? skills.findIndex((existing: SkillConfig): boolean =>
              !isBuiltinSkillId(existing.id) && existing.name.trim().toLowerCase() === lowerName)
            : -1
          const existing = existingIndex >= 0 ? skills[existingIndex] : undefined
          if (existing !== undefined) {
            overwrittenCount += 1
          }
          const next = new SkillConfig(
            existing ? existing.id : this.buildNewSkillId(entry.name),
            entry.name,
            entry.description,
            '',
            entry.enabled,
            existing ? existing.createdAt : now,
            now
          )
          next.manualOnly = entry.manualOnly
          next.groupName = entry.groupName
          next.sourcePath = entry.sourcePath
          next.paths = entry.paths
          next.bundleKey = await this.store().write(entry.blob)
          stagedKeys.push(next.bundleKey)
          if (existing && existing.bundleKey) {
            obsoleteKeys.push(existing.bundleKey)
          }
          if (existingIndex >= 0) {
            skills[existingIndex] = next
          } else {
            skills.push(next)
          }
          savedList.push(next)
        }
        await this.saveIndex(skills)
      } catch (error) {
        for (const key of stagedKeys) {
          await this.store().remove(key)
        }
        throw error as Error
      }
      for (const oldKey of obsoleteKeys) {
        await this.store().remove(oldKey)
      }
    })

    return {
      importedCount: savedList.length,
      overwrittenCount: overwrittenCount,
      skills: savedList
    }
  }

  async setSkillGroupEnabled(groupName: string, enabled: boolean): Promise<void> {
    const cleanGroup = groupName.trim()
    if (cleanGroup === '') return
    await this.exclusive(async (): Promise<void> => {
      const skills = await this.loadSkills()
      let changed = false
      const now = Date.now()
      for (let i = 0; i < skills.length; i++) {
        const skill = skills[i]
        if (!isBuiltinSkillId(skill.id) && !skill.manualOnly && skill.groupName === cleanGroup && skill.enabled !== enabled) {
          skill.enabled = enabled
          skill.updatedAt = now
          changed = true
        }
      }
      if (changed) {
        await this.saveIndex(skills)
      }
    })
  }

  async setSkillEnabled(id: string, enabled: boolean): Promise<void> {
    if (isBuiltinSkillId(id)) return
    await this.exclusive(async (): Promise<void> => {
      const skills = await this.loadSkills()
      const skill = skills.find((item: SkillConfig): boolean => item.id === id)
      if (skill) {
        skill.enabled = enabled
        skill.updatedAt = Date.now()
        await this.saveIndex(skills)
      }
    })
  }

  async deleteSkill(id: string): Promise<void> {
    if (isBuiltinSkillId(id)) throw new Error('Built-in skill')
    await this.exclusive(async (): Promise<void> => {
      const skills = await this.loadSkills()
      const skill = skills.find((item: SkillConfig): boolean => item.id === id)
      if (!skill) return
      await this.saveIndex(skills.filter((item: SkillConfig): boolean => item.id !== id))
      if (skill.bundleKey) await this.store().remove(skill.bundleKey)
    })
  }

  async exportCatalog(): Promise<string> {
    return this.exclusive(async (): Promise<string> => {
      const records: SkillRecord[] = []
      for (const skill of await this.loadSkills()) {
        if (isBuiltinSkillId(skill.id)) continue
        const record = this.toRecord(skill)
        if (skill.bundleKey) record.archive = new util.Base64Helper().encodeToStringSync(await this.store().read(skill.bundleKey))
        record.bundleKey = ''
        records.push(record)
      }
      return JSON.stringify(records)
    })
  }

  async restoreCatalog(raw: string): Promise<void> {
    const records = this.parseRecords(raw)
    await this.exclusive(async (): Promise<void> => {
      const previous = await this.loadSkills()
      const restored: SkillConfig[] = []
      const staged: string[] = []
      try {
        for (const record of records) {
          if (isBuiltinSkillId(record.id)) continue
          const skill = this.fromRecord(record)
          if (restored.some((item: SkillConfig): boolean => item.id === skill.id)) throw new Error('Duplicate skill id')
          if (record.bundleKey && !record.archive) throw new Error('Skill backup has no archive')
          skill.bundleKey = ''
          if (record.archive) {
            const files = unpackSkill(new util.Base64Helper().decodeSync(record.archive)).files
            skill.manualOnly = readStoredSkillMetadata(skillFileText(files[0]), skill.name, skill.description).manualOnly
            skill.paths = files.map((file: SkillFile): string => file.path)
            skill.bundleKey = await this.store().write(packSkill(files))
            staged.push(skill.bundleKey)
          }
          restored.push(skill)
        }
        await this.saveIndex(restored)
      } catch (error) {
        for (const key of staged) await this.store().remove(key)
        throw error as Error
      }
      for (const old of previous) {
        if (old.bundleKey) await this.store().remove(old.bundleKey)
      }
    })
  }

  async readForTool(args: string): Promise<string> {
    try {
      const params = this.parseArgs(args)
      const requestedAction = (params.action ?? '').trim().toLowerCase()
      if (requestedAction === SKILL_SEARCH_ONLINE_ACTION) {
        const query = (params.query ?? params.name ?? '').trim()
        const limit = this.resolveNumber(params.limit, 8)
        const result = await getSkillOnlineImportService().searchOnlineSkills(query, limit)
        return JSON.stringify(result)
      }
      if (requestedAction === SKILL_INSPECT_ONLINE_ACTION) {
        const url = (params.url ?? '').trim()
        const subpath = (params.subpath ?? params.path ?? '').trim()
        const result = await getSkillOnlineImportService().inspectOnlineSkill(url, subpath)
        return JSON.stringify(result)
      }
      if (requestedAction === SKILL_INSTALL_FROM_URL_ACTION) {
        return await this.installFromOnlineUrl(params)
      }
      return await this.exclusive(async (): Promise<string> => {
        const skills = await this.getChatSkills()
        let target = canonicalSkillId((params.skill_id ?? params.skillId ?? params.id ?? params.name ?? '').trim())
        if (params.action && params.action !== 'read') {
          if (params.action === AI_THEME_PROPOSAL) {
            if (target !== THEME_DESIGN_SKILL ||
              !skills.some((skill: SkillConfig): boolean => skill.id === target)) throw new Error('Unavailable skill action')
            const theme = getThemeService()
            const palette = buildAiThemePalette(params, theme.aiTheme.palette ?? theme.getThemeInfo())
            return JSON.stringify({ ok: true, kind: AI_THEME_PROPOSAL, palette: palette, status: 'awaiting_user_approval',
              message: pickPromptText(getAppPromptLanguage(), '已在对话中展示预览，等待用户点击「批准并使用」。',
                'The preview is in the chat, awaiting the user’s approval.') })
          }
          if (params.action === MODEL_CONFIG_LIST_ACTION || params.action === MODEL_BILLING_LIST_ACTION) {
            if ((target !== '' && target !== MODEL_CONFIG_SKILL) ||
              !skills.some((skill: SkillConfig): boolean => skill.id === MODEL_CONFIG_SKILL)) {
              throw new Error('Unavailable skill action')
            }
            const includeDisabled = params.include_disabled === true || params.includeDisabled === true
            const providers = await getProviderViewModel().loadAllProviders()
            const configured = buildConfiguredModelsBillingSnapshot(providers, includeDisabled)
            return JSON.stringify({
              ok: true,
              action: MODEL_CONFIG_LIST_ACTION,
              configured_models: configured
            })
          }
          if (params.action === MODEL_CONFIG_UPDATE_ACTION || params.action === MODEL_BILLING_UPDATE_ACTION) {
            if ((target !== '' && target !== MODEL_CONFIG_SKILL) ||
              !skills.some((skill: SkillConfig): boolean => skill.id === MODEL_CONFIG_SKILL)) {
              throw new Error('Unavailable skill action')
            }
            const batchResult = await this.executeModelBillingUpdates(params)
            return JSON.stringify(batchResult)
          }
          throw new Error('Unavailable skill action')
        }
        let path = (params.path ?? '').trim().replace(/^\.\//, '')
        if (!target && !path) return JSON.stringify(new SkillListOutput(skills))
        if (!target) {
          const slash = path.indexOf('/')
          target = slash < 0 ? path : path.slice(0, slash)
          path = slash < 0 ? '' : path.slice(slash + 1)
        }
        const lookup = canonicalSkillId(target.toLowerCase())
        let skill = skills.find((item: SkillConfig): boolean => item.id.toLowerCase() === lookup)
        if (!skill) {
          const matches = skills.filter((item: SkillConfig): boolean => item.name.toLowerCase() === lookup)
          if (matches.length > 1) throw new Error('Multiple enabled skills share this name. Use skill_id: ' + target)
          skill = matches[0]
        }
        if (!skill) throw new Error('Enabled skill not found: ' + target)
        if (!skill.paths.includes(path) && path.startsWith(skill.id + '/')) path = path.slice(skill.id.length + 1)
        path = !path || (!skill.paths.includes(path) && path.toLowerCase() === 'skill.md')
          ? SKILL_ENTRY : checkSkillPath(path)
        if (!skill.paths.includes(path)) throw new Error('File not found: ' + path)
        let content = skill.content
        let encoding = 'utf8'
        if (skill.bundleKey) {
          const file = readPackedSkillFile(await this.store().read(skill.bundleKey), path)
          try {
            content = skillFileText(file)
            if (content.includes('\u0000')) throw new Error('Binary')
          } catch {
            content = new util.Base64Helper().encodeToStringSync(file.bytes)
            encoding = 'base64'
          }
        }
        const max = this.resolveNumber(params.maxChars, this.resolveNumber(params.max_chars, 16000))
        const start = Math.min(content.length, Math.max(0, Math.floor(this.resolveNumber(params.offset, 0))))
        const end = max <= 0 ? content.length : Math.min(content.length, start + Math.max(1, Math.floor(max)))
        const output = new SkillReadOutput(skill, path, content, encoding, start, end)
        if (skill.id === THEME_DESIGN_SKILL && path === SKILL_ENTRY) {
          const theme = getThemeService()
          const base = theme.aiTheme.palette ?? theme.getThemeInfo()
          output.current_palette = { light: base.light, dark: base.dark }
        }
        if (skill.id === MODEL_CONFIG_SKILL && path === SKILL_ENTRY) {
          const providers = await getProviderViewModel().loadAllProviders()
          output.configured_models = buildConfiguredModelsBillingSnapshot(providers, false)
        }
        return JSON.stringify(output)
      })
    } catch (error) {
      return JSON.stringify(new SkillErrorOutput(this.stringifyError(error)))
    }
  }

  private async installFromOnlineUrl(params: UseSkillArgs): Promise<string> {
    const url = (params.url ?? '').trim()
    const subpath = (params.subpath ?? params.path ?? '').trim()
    const rawSubpaths = Array.isArray(params.subpaths)
      ? params.subpaths.map((item: string): string => `${item ?? ''}`.trim()).filter((item: string): boolean => item !== '')
      : []
    const installAll = params.install_all === true || params.installAll === true
    const overrideGroup = (params.group ?? '').trim()
    const overrideName = (params.name ?? '').trim()
    const overrideDescription = (params.description ?? '').trim()
    const overwrite = params.overwrite === true
    const shouldEnable = params.enable !== false
    const language = getAppPromptLanguage()

    if (rawSubpaths.length > 0 || installAll) {
      const batch = await getSkillOnlineImportService().downloadOnlineSkillBatch(
        url,
        rawSubpaths,
        installAll,
        overrideGroup
      )
      const importItems: SkillBatchImportItem[] = batch.skills.map((item): SkillBatchImportItem => {
        return {
          name: item.name,
          description: item.description,
          files: item.files,
          enabled: shouldEnable,
          groupName: item.groupName ?? batch.groupName,
          sourcePath: item.resolvedSubpath
        }
      })
      const saved = await this.saveSkillPackagesBatch(importItems, overwrite)
      const message = pickPromptText(
        language,
        `已从 Skill Tree 批量导入 ${saved.importedCount} 个 Skill` +
          (batch.groupName !== '' ? `（分组：${batch.groupName}）` : '') +
          (saved.overwrittenCount > 0 ? `，其中更新 ${saved.overwrittenCount} 个` : '') +
          '。现在可直接调用 use_skill 读取使用。',
        `Batch imported ${saved.importedCount} Skills from Skill Tree` +
          (batch.groupName !== '' ? ` (group: ${batch.groupName})` : '') +
          (saved.overwrittenCount > 0 ? `, updated ${saved.overwrittenCount}` : '') +
          '. You can read them immediately via use_skill.'
      )
      return JSON.stringify({
        ok: true,
        action: SKILL_INSTALL_FROM_URL_ACTION,
        batch: true,
        group: batch.groupName || undefined,
        imported_count: saved.importedCount,
        overwritten_count: saved.overwrittenCount,
        source_url: batch.sourceUrl,
        skills: saved.skills.map((skill: SkillConfig): InstalledSkillSummary => {
          return {
            skill_id: skill.id,
            name: skill.name,
            description: skill.description,
            subpath: skill.sourcePath || undefined,
            enabled: skill.enabled,
            file_count: skill.paths.length
          }
        }),
        message: message
      })
    }

    const downloaded = await getSkillOnlineImportService().downloadOnlineSkillPackage(
      url,
      subpath,
      overrideName,
      overrideDescription
    )
    const saved = await this.saveSkillPackagesBatch([{
      name: downloaded.name,
      description: downloaded.description,
      files: downloaded.files,
      enabled: shouldEnable,
      groupName: overrideGroup || (downloaded.groupName ?? ''),
      sourcePath: downloaded.resolvedSubpath
    }], overwrite)
    const created = saved.skills[0]
    const overwritten = saved.overwrittenCount > 0
    const message = pickPromptText(
      language,
      `已从网络下载并${overwritten ? '更新' : '导入'} Skill「${created.name}」（共 ${created.paths.length} 个文件，${created.enabled ? '已启用' : '未启用'}）。` +
        (created.enabled ? `现在可直接调用 use_skill(skill_id="${created.id}") 读取使用。` : '可在「工具中心 → Skill」中启用。'),
      `Downloaded and ${overwritten ? 'updated' : 'imported'} Skill "${created.name}" (${created.paths.length} files, ${created.enabled ? 'enabled' : 'disabled'}). ` +
        (created.enabled ? `You can read it immediately via use_skill(skill_id="${created.id}").` : 'Enable it in Tools Center → Skill.')
    )
    return JSON.stringify({
      ok: true,
      action: SKILL_INSTALL_FROM_URL_ACTION,
      skill_id: created.id,
      name: created.name,
      description: created.description,
      group: created.groupName || undefined,
      enabled: created.enabled,
      overwritten: overwritten,
      file_count: created.paths.length,
      files: created.paths,
      source_url: downloaded.sourceUrl,
      subpath: downloaded.resolvedSubpath || undefined,
      message: message
    })
  }

  private async executeModelBillingUpdates(params: UseSkillArgs): Promise<ModelBillingBatchResult> {
    const rawItems: ModelBillingUpdateItem[] = Array.isArray(params.updates) ? params.updates :
      ((params.model_id !== undefined || params.modelId !== undefined)
        ? [params as Object as ModelBillingUpdateItem]
        : [])
    const rawProviderItems: ProviderConfigUpdateItem[] = Array.isArray(params.provider_updates)
      ? params.provider_updates
      : (Array.isArray(params.providerUpdates)
        ? params.providerUpdates
        : (Array.isArray(params.balance_updates)
          ? params.balance_updates
          : (Array.isArray(params.balanceUpdates)
            ? params.balanceUpdates
            : ((params.balance_config !== undefined || params.balanceConfig !== undefined) &&
              (params.provider_id !== undefined || params.providerId !== undefined)
              ? [params as Object as ProviderConfigUpdateItem]
              : []))))
    if (rawItems.length === 0 && rawProviderItems.length === 0) {
      throw new Error('Provide updates and/or provider_updates')
    }

    const providerViewModel = getProviderViewModel()
    const providers: ModelProvider[] = await providerViewModel.loadAllProviders()
    const providerMap = new Map<string, ModelProvider>()
    for (let i = 0; i < providers.length; i++) {
      providerMap.set(providers[i].id, providers[i])
    }

    const dirtyProviders = new Map<string, ModelProvider>()
    const results: ModelBillingItemResult[] = []
    let updatedCount = 0
    let skippedCount = 0
    let failedCount = 0

    for (let i = 0; i < rawItems.length; i++) {
      const item = rawItems[i]
      const providerId = `${item?.provider_id ?? item?.providerId ?? ''}`.trim()
      const modelId = `${item?.model_id ?? item?.modelId ?? ''}`.trim()
      if (providerId === '' || modelId === '') {
        failedCount += 1
        results.push({
          provider_id: providerId,
          model_id: modelId,
          ok: false,
          status: 'failed',
          message: 'provider_id and model_id are required'
        })
        continue
      }
      const provider = providerMap.get(providerId)
      if (provider === undefined) {
        failedCount += 1
        results.push({
          provider_id: providerId,
          model_id: modelId,
          ok: false,
          status: 'failed',
          message: `Provider not found: ${providerId}`
        })
        continue
      }
      let targetModel: ModelInfo | undefined = undefined
      for (let j = 0; j < provider.models.length; j++) {
        if (provider.models[j].id === modelId) {
          targetModel = provider.models[j]
          break
        }
      }
      if (targetModel === undefined) {
        failedCount += 1
        results.push({
          provider_id: providerId,
          model_id: modelId,
          ok: false,
          status: 'failed',
          message: `Model not found under provider ${providerId}: ${modelId}`
        })
        continue
      }
      try {
        const outcome = applyModelBillingUpdateToModel(targetModel, item)
        if (outcome.changed) {
          dirtyProviders.set(provider.id, provider)
          updatedCount += 1
          results.push({
            provider_id: providerId,
            model_id: modelId,
            ok: true,
            status: 'updated',
            context_length: outcome.contextLength,
            billing: outcome.snapshot
          })
        } else {
          skippedCount += 1
          results.push({
            provider_id: providerId,
            model_id: modelId,
            ok: true,
            status: 'skipped',
            message: 'No configuration fields provided',
            context_length: outcome.contextLength,
            billing: outcome.snapshot
          })
        }
      } catch (error) {
        failedCount += 1
        results.push({
          provider_id: providerId,
          model_id: modelId,
          ok: false,
          status: 'failed',
          message: this.stringifyError(error as Object)
        })
      }
    }

    const providerResults: ProviderConfigItemResult[] = []
    let providerUpdatedCount = 0
    let providerSkippedCount = 0
    let providerFailedCount = 0

    for (let i = 0; i < rawProviderItems.length; i++) {
      const item = rawProviderItems[i]
      const providerId = `${item?.provider_id ?? item?.providerId ?? ''}`.trim()
      if (providerId === '') {
        providerFailedCount += 1
        providerResults.push({
          provider_id: providerId,
          ok: false,
          status: 'failed',
          message: 'provider_id is required'
        })
        continue
      }
      const provider = providerMap.get(providerId)
      if (provider === undefined) {
        providerFailedCount += 1
        providerResults.push({
          provider_id: providerId,
          ok: false,
          status: 'failed',
          message: `Provider not found: ${providerId}`
        })
        continue
      }
      try {
        const outcome = applyProviderBalanceUpdate(provider, item)
        if (outcome.changed) {
          dirtyProviders.set(provider.id, provider)
          providerUpdatedCount += 1
          providerResults.push({
            provider_id: providerId,
            ok: true,
            status: 'updated',
            balance_config: outcome.snapshot
          })
        } else {
          providerSkippedCount += 1
          providerResults.push({
            provider_id: providerId,
            ok: true,
            status: 'skipped',
            message: 'No balance configuration fields provided',
            balance_config: outcome.snapshot
          })
        }
      } catch (error) {
        providerFailedCount += 1
        providerResults.push({
          provider_id: providerId,
          ok: false,
          status: 'failed',
          message: this.stringifyError(error as Object)
        })
      }
    }

    const dirtyList = Array.from(dirtyProviders.values())
    for (let i = 0; i < dirtyList.length; i++) {
      await providerViewModel.saveProvider(dirtyList[i])
    }
    if (dirtyList.length > 0 && this.hostContext !== null) {
      this.hostContext.eventHub.emit(MODEL_CONFIG_UPDATED)
    }

    const language = getAppPromptLanguage()
    const totalFailed = failedCount + providerFailedCount
    const totalUpdated = updatedCount + providerUpdatedCount
    const message = rawProviderItems.length > 0
      ? pickPromptText(
        language,
        `已更新 ${updatedCount} 个模型配置、${providerUpdatedCount} 个服务商余额配置，跳过 ${skippedCount + providerSkippedCount} 项，失败 ${totalFailed} 项。`,
        `Updated settings for ${updatedCount} ${updatedCount === 1 ? 'model' : 'models'} and ${providerUpdatedCount} ${providerUpdatedCount === 1 ? 'provider balance config' : 'provider balance configs'}, skipped ${skippedCount + providerSkippedCount}, failed ${totalFailed}.`
      )
      : pickPromptText(
        language,
        `已更新 ${updatedCount} 个模型配置，跳过 ${skippedCount} 个，失败 ${failedCount} 个。`,
        `Updated settings for ${updatedCount} ${updatedCount === 1 ? 'model' : 'models'}, skipped ${skippedCount}, failed ${failedCount}.`
      )
    return {
      ok: totalFailed === 0 || totalUpdated > 0,
      updated_count: updatedCount,
      skipped_count: skippedCount,
      failed_count: failedCount,
      results: results,
      provider_updated_count: providerUpdatedCount,
      provider_skipped_count: providerSkippedCount,
      provider_failed_count: providerFailedCount,
      provider_results: providerResults,
      message: message
    }
  }

  async getEnabledSkills(): Promise<SkillConfig[]> {
    return (await this.loadSkills()).filter((skill: SkillConfig): boolean => skill.enabled && !skill.manualOnly)
  }

  async getChatSkills(): Promise<SkillConfig[]> {
    const skills = await this.getEnabledSkills()
    return await this.isToolEnabled() ? skills : skills.filter((skill: SkillConfig): boolean => isBuiltinSkillId(skill.id))
  }

  buildNewSkillId(name: string): string {
    return (this.normalizeSkillId(name).slice(0, 64) || 'skill') + '_' + util.generateRandomUUID()
  }

  private createDefaultAppHelpSkill(): SkillConfig {
    const now = Date.now()
    return new SkillConfig(
      'app_help',
      'app-help',
      '基于应用内帮助中心回答 XCube 的使用、配置、子智能体和其他功能说明问题',
      this.defaultAppHelpContent,
      true,
      now,
      now
    )
  }

  private parseArgs(args: string): UseSkillArgs {
    if (args.trim() === '') {
      return {}
    }
    return JSON.parse(args) as UseSkillArgs
  }

  private normalizeSkillId(value: string): string {
    return value.trim().toLowerCase().replace(/[^a-z0-9_\-]+/g, '_').replace(/^_+|_+$/g, '')
  }

  private resolveNumber(value: number | string | undefined, fallback: number): number {
    if (value === undefined || value === null) {
      return fallback
    }
    if (typeof value === 'number') {
      return Number.isFinite(value) ? value : fallback
    }
    const parsed = Number.parseInt(value, 10)
    return Number.isNaN(parsed) ? fallback : parsed
  }

  private stringifyError(error: Object): string {
    if (error instanceof Error) {
      return error.message
    }
    return JSON.stringify(error)
  }
}

export function getSkillService(): SkillService {
  return SkillService.getInstance()
}
