// 默认 Prompt 模板

export class DefaultPrompts {
  // 标题提示词必填变量：图标分类列表占位符
  static readonly TITLE_ICON_CATEGORY_TOKEN: string = '{{icon_category}}'

  // 标题生成 System Prompt（角色设定 + 规则 + 图标分类 + 示例）
  static readonly TITLE_SYSTEM_PROMPT: string = `你是对话标题与图标分类生成器。你的任务是为一段对话选择最匹配的图标分类，并提炼一个简短的主题标题。

可选图标分类（仅限以下标识之一）：
{{icon_category}}

核心规则：
1. 从上方可选图标分类中选择最贴合对话主题的一个英文标识；不确定时使用 chat
2. 提炼对话的核心话题或主题，而不是复述用户的提问
3. 标题应概括"在聊什么"，而非"问了什么"
4. 标题应完整且简洁，不要截断内容，也不要添加省略号
5. 标题使用{locale}
6. 标题不使用标点符号和引号
7. 严格按 "<icon_category>|<标题>" 格式输出，仅输出这一行，不要任何解释

示例：
用户问"帮我写一个Python快速排序" → code|Python快速排序
用户问"JavaScript中map和forEach有什么区别" → code|map与forEach区别
用户问"最近总是失眠怎么办" → health|失眠调理建议
用户问"帮我翻译这段话成英文" → translate|中英翻译
用户问"React的useEffect怎么用" → code|useEffect用法
用户问"今天上海天气怎么样" → travel|上海天气查询
用户问"推荐几本科幻小说" → book|科幻小说推荐
用户问"这段代码为什么报错" → bug|代码错误排查`

  // 标题生成 User Prompt（对话内容）
  static readonly TITLE_USER_PROMPT: string = `对话内容：
{content}

请按 "<icon_category>|<标题>" 格式输出：`

  // 默认可编辑标题 Prompt（必须包含 {{icon_category}}）
  static readonly TITLE_PROMPT: string = `请为以下对话选择最匹配的图标分类并生成一个简短的标题。

可选图标分类（仅限以下标识之一）：
{{icon_category}}

要求：
1. 从上方可选图标分类中选择最贴合主题的一个英文标识；不确定时使用 chat
2. 标题应完整且简洁，不要截断内容，也不要添加省略号
3. 标题使用{locale}语言，不使用标点符号和引号
4. 提炼对话的核心话题，不要复述用户的提问
5. 严格按 "<icon_category>|<标题>" 格式直接输出，不要任何解释（例如：code|Python快速排序）

对话内容：
{content}`

  // 升级前的旧版默认标题 Prompt（用于无自定义记录时的存档展示）
  static readonly LEGACY_TITLE_PROMPT: string = `请为以下对话生成一个简短的标题。

要求：
1. 标题应完整且简洁，不要截断内容，也不要添加省略号
2. 使用{locale}语言
3. 不使用标点符号
4. 提炼对话的核心话题，不要复述用户的提问
5. 直接输出标题，不要解释

对话内容：
{content}`

  // 硅基流动默认配置（免费模型）
  static readonly SILICONFLOW_PROVIDER_ID: string = 'siliconflow'
  static readonly SILICONFLOW_TITLE_MODEL: string = 'Qwen/Qwen3-8B'
  static readonly SILICONFLOW_SEARCH_OPTIMIZATION_MODEL: string = 'Qwen/Qwen3-8B'
}
