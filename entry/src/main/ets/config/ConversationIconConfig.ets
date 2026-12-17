import { pickLocalizedText } from '../utils/LocalizedTextUtils'

export enum ConversationIconKey {
  CHAT = 'chat',
  SPARK = 'spark',
  IDEA = 'idea',
  PLAN = 'plan',
  CODE = 'code',
  BUG = 'bug',
  DATA = 'data',
  MATH = 'math',
  WRITE = 'write',
  DOC = 'doc',
  MAIL = 'mail',
  TRANSLATE = 'translate',
  BOOK = 'book',
  LEARN = 'learn',
  SCIENCE = 'science',
  DESIGN = 'design',
  IMAGE = 'image',
  MUSIC = 'music',
  TRAVEL = 'travel',
  FOOD = 'food',
  HEALTH = 'health',
  MONEY = 'money',
  GAME = 'game',
  HOME = 'home'
}

export const CONVERSATION_ICON_CATEGORIES: string[] = [
  ConversationIconKey.CHAT,
  ConversationIconKey.SPARK,
  ConversationIconKey.IDEA,
  ConversationIconKey.PLAN,
  ConversationIconKey.CODE,
  ConversationIconKey.BUG,
  ConversationIconKey.DATA,
  ConversationIconKey.MATH,
  ConversationIconKey.WRITE,
  ConversationIconKey.DOC,
  ConversationIconKey.MAIL,
  ConversationIconKey.TRANSLATE,
  ConversationIconKey.BOOK,
  ConversationIconKey.LEARN,
  ConversationIconKey.SCIENCE,
  ConversationIconKey.DESIGN,
  ConversationIconKey.IMAGE,
  ConversationIconKey.MUSIC,
  ConversationIconKey.TRAVEL,
  ConversationIconKey.FOOD,
  ConversationIconKey.HEALTH,
  ConversationIconKey.MONEY,
  ConversationIconKey.GAME,
  ConversationIconKey.HOME
]

export const CONVERSATION_ICON_CATEGORY_LIST_TEXT: string = CONVERSATION_ICON_CATEGORIES.join(', ')

const ICON_CATEGORY_ALIASES: Record<string, ConversationIconKey> = {
  'ai': ConversationIconKey.SPARK,
  'agent': ConversationIconKey.SPARK,
  'llm': ConversationIconKey.SPARK,
  'brainstorm': ConversationIconKey.IDEA,
  'planning': ConversationIconKey.PLAN,
  'todo': ConversationIconKey.PLAN,
  'coding': ConversationIconKey.CODE,
  'dev': ConversationIconKey.CODE,
  'programming': ConversationIconKey.CODE,
  'debug': ConversationIconKey.BUG,
  'error': ConversationIconKey.BUG,
  'fix': ConversationIconKey.BUG,
  'analytics': ConversationIconKey.DATA,
  'chart': ConversationIconKey.DATA,
  'maths': ConversationIconKey.MATH,
  'writing': ConversationIconKey.WRITE,
  'document': ConversationIconKey.DOC,
  'docs': ConversationIconKey.DOC,
  'email': ConversationIconKey.MAIL,
  'language': ConversationIconKey.TRANSLATE,
  'translation': ConversationIconKey.TRANSLATE,
  'research': ConversationIconKey.BOOK,
  'reading': ConversationIconKey.BOOK,
  'study': ConversationIconKey.LEARN,
  'learning': ConversationIconKey.LEARN,
  'education': ConversationIconKey.LEARN,
  'art': ConversationIconKey.IMAGE,
  'photo': ConversationIconKey.IMAGE,
  'trip': ConversationIconKey.TRAVEL,
  'cooking': ConversationIconKey.FOOD,
  'recipe': ConversationIconKey.FOOD,
  'fitness': ConversationIconKey.HEALTH,
  'medical': ConversationIconKey.HEALTH,
  'finance': ConversationIconKey.MONEY,
  'budget': ConversationIconKey.MONEY,
  'gaming': ConversationIconKey.GAME,
  'house': ConversationIconKey.HOME,
  'life': ConversationIconKey.HOME
}

interface IconKeywordRule {
  key: ConversationIconKey
  pattern: RegExp
}

const TITLE_ICON_RULES: IconKeywordRule[] = [
  {
    key: ConversationIconKey.BUG,
    pattern: /\b(bug|bugs|debug|error|errors|crash|fix|broken|exception|failing|stack\s*trace)\b|报错|错误|排查|调试|崩溃|异常|修复|故障|失败/i
  },
  {
    key: ConversationIconKey.CODE,
    pattern: /\b(code|coding|refactor|function|script|api|typescript|javascript|python|react|sql|deploy|build|component|regex|css|html|service|backend|frontend|git|database|postgres|docker|server|rust|java|arkts|harmonyos)\b|代码|编程|开发|脚本|算法|排序|函数|接口|前端|后端|数据库|终端|沙箱|部署|重构/i
  },
  {
    key: ConversationIconKey.TRANSLATE,
    pattern: /\b(translat\w*|spanish|french|german|japanese|chinese|korean|italian|portuguese|language|grammar|phrase|vocabulary)\b|翻译|中英|英译|日译|润色英文|语法|外语|词汇/i
  },
  {
    key: ConversationIconKey.MATH,
    pattern: /\b(math|maths|equation|calculus|algebra|eigen|matrix|proof|statistic|probabil\w*|formula|integral|derivative|geometry|calculat\w*)\b|数学|方程|微积分|代数|矩阵|概率|统计|公式|证明|几何|导数|积分/i
  },
  {
    key: ConversationIconKey.DATA,
    pattern: /\b(chart|charts|data|revenue|metric|metrics|dashboard|analytics|kpi|spreadsheet|excel|sales|forecast|survey|numbers)\b|数据|图表|报表|指标|看板|营收|分析|表格|销量|预测/i
  },
  {
    key: ConversationIconKey.PLAN,
    pattern: /\b(plan|planning|todo|to-do|checklist|roadmap|schedul\w*|agenda|priorit\w*|goal|goals|project|steps)\b|计划|规划|待办|清单|路线图|日程|安排|目标|拆解|进度/i
  },
  {
    key: ConversationIconKey.MAIL,
    pattern: /\b(email|emails|mail|inbox|newsletter|follow-up|outreach|invite|invitation)\b|邮件|发信|收件箱|邀请函|回信/i
  },
  {
    key: ConversationIconKey.DOC,
    pattern: /\b(doc|docs|document|summar\w*|notes|spec|proposal|contract|policy|pdf|resume|cv|memo|minutes|outline)\b|文档|总结|摘要|笔记|简历|合同|方案|纪要|大纲|说明书|PDF/i
  },
  {
    key: ConversationIconKey.WRITE,
    pattern: /\b(write|writing|essay|cover\s*letter|blog|post|story|poem|draft|rewrite|caption|speech|bio|headline|tagline)\b|写作|撰写|作文|文章|文案|故事|诗歌|演讲稿|润色|改写|起草|介绍/i
  },
  {
    key: ConversationIconKey.BOOK,
    pattern: /\b(research|paper|papers|book|books|reading|literature|sources|history|article|citation|thesis)\b|论文|文献|书籍|小说|阅读|历史|调研|综述|引文|推荐.*书/i
  },
  {
    key: ConversationIconKey.LEARN,
    pattern: /\b(learn|learning|explain|course|lesson|teach|tutor|exam|homework|quiz|class|school|university|beginner|study)\b|学习|教程|课程|作业|考试|复习|知识点|入门|原理|区别|用法/i
  },
  {
    key: ConversationIconKey.SCIENCE,
    pattern: /\b(science|chemistry|physics|biology|experiment|lab|molecule|climate|quantum|hypothes\w*|astronom\w*)\b|科学|物理|化学|生物|实验|量子|天文|气候|分子/i
  },
  {
    key: ConversationIconKey.DESIGN,
    pattern: /\b(design|logo|brand|branding|color|colour|font|typography|ui|ux|layout|palette|figma|illustrat\w*|icon|icons|mockup)\b|设计|配色|字体|排版|图标|界面|交互|原型|视觉|品牌/i
  },
  {
    key: ConversationIconKey.IMAGE,
    pattern: /\b(image|images|photo|photos|picture|drawing|art|sketch|wallpaper|poster|camera|render)\b|图片|照片|摄影|绘画|壁纸|海报|修图|生图|视觉图/i
  },
  {
    key: ConversationIconKey.MUSIC,
    pattern: /\b(music|song|songs|lyrics|playlist|chord|chords|guitar|piano|band|album|melody|beat)\b|音乐|歌曲|歌词|歌单|吉他|钢琴|和弦|旋律|乐队|专辑/i
  },
  {
    key: ConversationIconKey.TRAVEL,
    pattern: /\b(trip|travel|flight|flights|hotel|itinerary|vacation|holiday|visit|packing|visa|road\s*trip|kyoto|paris|tokyo|lisbon|london|rome)\b|旅行|旅游|行程|攻略|机票|酒店|签证|自驾|度假|周末游|天气/i
  },
  {
    key: ConversationIconKey.FOOD,
    pattern: /\b(recipe|recipes|cook|cooking|dinner|lunch|breakfast|meal|meals|food|bake|baking|ramen|pasta|coffee|restaurant|grocery|diet)\b|菜谱|做饭|美食|餐厅|咖啡|烘焙|早餐|晚餐|午餐|食谱|烹调/i
  },
  {
    key: ConversationIconKey.HEALTH,
    pattern: /\b(health|workout|fitness|training|run|running|marathon|sleep|doctor|symptom|symptoms|yoga|gym|nutrition|therapy|stress|meditat\w*)\b|健康|失眠|睡眠|运动|健身|跑步|医生|症状|调理|减脂|营养|冥想|心理/i
  },
  {
    key: ConversationIconKey.MONEY,
    pattern: /\b(budget|money|finance|finances|tax|taxes|invest|salary|expense|expenses|saving|savings|price|pricing|cost|costs|invoice|loan|mortgage|payroll)\b|预算|理财|投资|税务|工资|薪资|报销|发票|贷款|省钱|财务|消费|价格/i
  },
  {
    key: ConversationIconKey.GAME,
    pattern: /\b(game|games|gaming|puzzle|chess|trivia|riddle|riddles|dnd|quest|play)\b|游戏|棋局|解谜|谜题|攻略|桌游|手游|通关/i
  },
  {
    key: ConversationIconKey.HOME,
    pattern: /\b(home|house|apartment|garden|cleaning|moving|furniture|diy|repair|rent|kitchen|renovat\w*|chores)\b|家居|装修|租房|搬家|收纳|清洁|家具|维修|家电|厨房/i
  },
  {
    key: ConversationIconKey.IDEA,
    pattern: /\b(idea|brainstorm|name|naming|concept|pitch|creative|inspir\w*)\b|创意|灵感|头脑风暴|起名|命名|点子|构思/i
  },
  {
    key: ConversationIconKey.SPARK,
    pattern: /\b(ai|prompt|prompts|claude|model|agent|agents|llm|gpt|deepseek|mimo|gemini|automat\w*|magic)\b|提示词|智能体|大模型|人工智能|模型/i
  }
]

export class ParsedTitleWithIcon {
  title: string = ''
  iconCategory: string = ''

  constructor(title: string = '', iconCategory: string = '') {
    this.title = title
    this.iconCategory = iconCategory
  }
}

export function normalizeConversationIconCategory(raw: string): ConversationIconKey | '' {
  const cleaned = raw.trim().toLowerCase().replace(/^[\[\](){}「」【】<>'"`\s]+|[\[\](){}「」【】<>'"`\s]+$/g, '')
  if (cleaned === '') {
    return ''
  }
  for (let i = 0; i < CONVERSATION_ICON_CATEGORIES.length; i++) {
    if (CONVERSATION_ICON_CATEGORIES[i] === cleaned) {
      return CONVERSATION_ICON_CATEGORIES[i] as ConversationIconKey
    }
  }
  const alias = ICON_CATEGORY_ALIASES[cleaned]
  if (alias !== undefined) {
    return alias
  }
  return ''
}

export function suggestConversationIconFromTitle(title: string): ConversationIconKey {
  const trimmed = title.trim()
  if (trimmed === '') {
    return ConversationIconKey.CHAT
  }
  for (let i = 0; i < TITLE_ICON_RULES.length; i++) {
    if (TITLE_ICON_RULES[i].pattern.test(trimmed)) {
      return TITLE_ICON_RULES[i].key
    }
  }
  return ConversationIconKey.CHAT
}

export function resolveConversationIconKey(iconCategory: string): ConversationIconKey {
  const normalized = normalizeConversationIconCategory(iconCategory)
  if (normalized !== '') {
    return normalized
  }
  return ConversationIconKey.CHAT
}

export function parseRawTitleAndIconOutput(rawOutput: string): ParsedTitleWithIcon {
  let text = rawOutput.trim()
  // 去掉模型思考块（兼容未闭合的截断 <think>）
  text = text.replace(/<think>[\s\S]*?<\/think>/gi, '').trim()
  const openThinkIdx = text.toLowerCase().indexOf('<think>')
  if (openThinkIdx >= 0) {
    text = text.substring(0, openThinkIdx).trim()
  }
  // 去掉围栏代码块包裹
  const fenceMatch = /^```(?:json|text|txt)?\s*\n([\s\S]*?)\n?```$/i.exec(text)
  if (fenceMatch !== null && fenceMatch.length > 1) {
    text = fenceMatch[1].trim()
  }

  // 1. JSON 格式 {"icon_category":"code","title":"..."}
  if (text.startsWith('{') && text.endsWith('}')) {
    try {
      const parsed = JSON.parse(text) as Record<string, Object>
      const rawCat = typeof parsed['icon_category'] === 'string'
        ? `${parsed['icon_category']}`
        : (typeof parsed['category'] === 'string'
          ? `${parsed['category']}`
          : (typeof parsed['icon'] === 'string' ? `${parsed['icon']}` : ''))
      const rawTitle = typeof parsed['title'] === 'string' ? `${parsed['title']}` : ''
      const cat = normalizeConversationIconCategory(rawCat)
      if (rawTitle.trim() !== '') {
        return new ParsedTitleWithIcon(rawTitle.trim(), cat)
      }
    } catch (_e) {
      // Fall through to text parsing
    }
  }

  // 2. 多行键值格式（icon_category: xxx / title: xxx）或两行格式（第一行分类，第二行标题）
  const nonEmptyLines: string[] = []
  const rawLines = text.split(/[\r\n]+/)
  for (let i = 0; i < rawLines.length; i++) {
    const line = rawLines[i].trim()
    if (line !== '') {
      nonEmptyLines.push(line)
    }
  }
  if (nonEmptyLines.length >= 2) {
    const kvCatMatch = /^(?:icon_category|category|icon|图标分类|分类)\s*[:：]\s*(.+)$/i.exec(nonEmptyLines[0])
    const kvTitleMatch = /^(?:title|标题|主题)\s*[:：]\s*(.+)$/i.exec(nonEmptyLines[1])
    if (kvCatMatch !== null && kvTitleMatch !== null) {
      return new ParsedTitleWithIcon(kvTitleMatch[1].trim(), normalizeConversationIconCategory(kvCatMatch[1]))
    }
    const firstLineCat = normalizeConversationIconCategory(nonEmptyLines[0])
    if (firstLineCat !== '') {
      return new ParsedTitleWithIcon(nonEmptyLines[1], firstLineCat)
    }
  }

  const firstLine = nonEmptyLines.length > 0 ? nonEmptyLines[0] : ''
  if (firstLine === '') {
    return new ParsedTitleWithIcon('', '')
  }

  // 3. 标准分隔格式: <icon_category>|<title> 或 <icon_category>｜<title>
  const pipeMatch = /^([A-Za-z_ -]{2,20})\s*[|｜]\s*(.+)$/.exec(firstLine)
  if (pipeMatch !== null && pipeMatch.length > 2) {
    const cat = normalizeConversationIconCategory(pipeMatch[1])
    if (cat !== '') {
      return new ParsedTitleWithIcon(pipeMatch[2].trim(), cat)
    }
  }

  // 4. 方括号前缀格式: [code] Python快速排序 或 【code】Python快速排序
  const bracketMatch = /^[\[\【(]([A-Za-z_ -]{2,20})[\]\】)]\s*(.+)$/.exec(firstLine)
  if (bracketMatch !== null && bracketMatch.length > 2) {
    const cat = normalizeConversationIconCategory(bracketMatch[1])
    if (cat !== '') {
      return new ParsedTitleWithIcon(bracketMatch[2].trim(), cat)
    }
  }

  // 5. 冒号前缀格式: code: Python快速排序（排除 "标题:" / "Title:"）
  const colonMatch = /^([A-Za-z_]{2,14})\s*[:：]\s*(.+)$/.exec(firstLine)
  if (colonMatch !== null && colonMatch.length > 2) {
    const cat = normalizeConversationIconCategory(colonMatch[1])
    if (cat !== '') {
      return new ParsedTitleWithIcon(colonMatch[2].trim(), cat)
    }
  }

  return new ParsedTitleWithIcon(firstLine, '')
}

export function parseRawIconCategoryOutput(rawOutput: string): string {
  let text = rawOutput.trim()
  text = text.replace(/<think>[\s\S]*?<\/think>/gi, '').trim()
  const openThinkIdx = text.toLowerCase().indexOf('<think>')
  if (openThinkIdx >= 0) {
    text = text.substring(0, openThinkIdx).trim()
  }
  const fenceMatch = /^```(?:json|text|txt)?\s*\n([\s\S]*?)\n?```$/i.exec(text)
  if (fenceMatch !== null && fenceMatch.length > 1) {
    text = fenceMatch[1].trim()
  }
  const direct = normalizeConversationIconCategory(text)
  if (direct !== '') {
    return direct
  }
  const parsed = parseRawTitleAndIconOutput(text)
  if (parsed.iconCategory !== '') {
    return parsed.iconCategory
  }
  const tokens = text.toLowerCase().split(/[^a-z_]+/)
  for (let i = 0; i < tokens.length; i++) {
    const matched = normalizeConversationIconCategory(tokens[i])
    if (matched !== '') {
      return matched
    }
  }
  return ''
}

export function getConversationIconDisplayLabel(iconCategory: string): string {
  const key = resolveConversationIconKey(iconCategory)
  switch (key) {
    case ConversationIconKey.SPARK:
      return pickLocalizedText('智能', 'AI')
    case ConversationIconKey.IDEA:
      return pickLocalizedText('灵感', 'Idea')
    case ConversationIconKey.PLAN:
      return pickLocalizedText('计划', 'Plan')
    case ConversationIconKey.CODE:
      return pickLocalizedText('代码', 'Code')
    case ConversationIconKey.BUG:
      return pickLocalizedText('排错', 'Bug')
    case ConversationIconKey.DATA:
      return pickLocalizedText('数据', 'Data')
    case ConversationIconKey.MATH:
      return pickLocalizedText('数学', 'Math')
    case ConversationIconKey.WRITE:
      return pickLocalizedText('写作', 'Write')
    case ConversationIconKey.DOC:
      return pickLocalizedText('文档', 'Doc')
    case ConversationIconKey.MAIL:
      return pickLocalizedText('邮件', 'Email')
    case ConversationIconKey.TRANSLATE:
      return pickLocalizedText('翻译', 'Language')
    case ConversationIconKey.BOOK:
      return pickLocalizedText('阅读', 'Book')
    case ConversationIconKey.LEARN:
      return pickLocalizedText('学习', 'Learn')
    case ConversationIconKey.SCIENCE:
      return pickLocalizedText('科学', 'Science')
    case ConversationIconKey.DESIGN:
      return pickLocalizedText('设计', 'Design')
    case ConversationIconKey.IMAGE:
      return pickLocalizedText('图像', 'Image')
    case ConversationIconKey.MUSIC:
      return pickLocalizedText('音乐', 'Music')
    case ConversationIconKey.TRAVEL:
      return pickLocalizedText('旅行', 'Travel')
    case ConversationIconKey.FOOD:
      return pickLocalizedText('美食', 'Food')
    case ConversationIconKey.HEALTH:
      return pickLocalizedText('健康', 'Health')
    case ConversationIconKey.MONEY:
      return pickLocalizedText('财务', 'Finance')
    case ConversationIconKey.GAME:
      return pickLocalizedText('游戏', 'Game')
    case ConversationIconKey.HOME:
      return pickLocalizedText('生活', 'Home')
    case ConversationIconKey.CHAT:
    default:
      return pickLocalizedText('默认', 'Chat')
  }
}

export function resolveConversationIconAnimDurationMs(iconCategory: string): number {
  const key = resolveConversationIconKey(iconCategory)
  switch (key) {
    case ConversationIconKey.SPARK:
      return 800
    case ConversationIconKey.IDEA:
      return 800
    case ConversationIconKey.PLAN:
      return 900
    case ConversationIconKey.CODE:
      return 650
    case ConversationIconKey.BUG:
      return 700
    case ConversationIconKey.DATA:
      return 720
    case ConversationIconKey.MATH:
      return 720
    case ConversationIconKey.WRITE:
      return 700
    case ConversationIconKey.DOC:
      return 650
    case ConversationIconKey.MAIL:
      return 700
    case ConversationIconKey.TRANSLATE:
      return 700
    case ConversationIconKey.BOOK:
      return 800
    case ConversationIconKey.LEARN:
      return 750
    case ConversationIconKey.SCIENCE:
      return 1000
    case ConversationIconKey.DESIGN:
      return 750
    case ConversationIconKey.IMAGE:
      return 700
    case ConversationIconKey.MUSIC:
      return 700
    case ConversationIconKey.TRAVEL:
      return 900
    case ConversationIconKey.FOOD:
      return 920
    case ConversationIconKey.HEALTH:
      return 800
    case ConversationIconKey.MONEY:
      return 800
    case ConversationIconKey.GAME:
      return 750
    case ConversationIconKey.HOME:
      return 650
    case ConversationIconKey.CHAT:
    default:
      return 700
  }
}

export function resolveConversationIconResource(iconCategory: string, animated: boolean = false): Resource {
  const key = resolveConversationIconKey(iconCategory)
  switch (key) {
    case ConversationIconKey.SPARK:
      return animated ? $r('app.media.conv_icon_spark_anim') : $r('app.media.conv_icon_spark')
    case ConversationIconKey.IDEA:
      return animated ? $r('app.media.conv_icon_idea_anim') : $r('app.media.conv_icon_idea')
    case ConversationIconKey.PLAN:
      return animated ? $r('app.media.conv_icon_plan_anim') : $r('app.media.conv_icon_plan')
    case ConversationIconKey.CODE:
      return animated ? $r('app.media.conv_icon_code_anim') : $r('app.media.conv_icon_code')
    case ConversationIconKey.BUG:
      return animated ? $r('app.media.conv_icon_bug_anim') : $r('app.media.conv_icon_bug')
    case ConversationIconKey.DATA:
      return animated ? $r('app.media.conv_icon_data_anim') : $r('app.media.conv_icon_data')
    case ConversationIconKey.MATH:
      return animated ? $r('app.media.conv_icon_math_anim') : $r('app.media.conv_icon_math')
    case ConversationIconKey.WRITE:
      return animated ? $r('app.media.conv_icon_write_anim') : $r('app.media.conv_icon_write')
    case ConversationIconKey.DOC:
      return animated ? $r('app.media.conv_icon_doc_anim') : $r('app.media.conv_icon_doc')
    case ConversationIconKey.MAIL:
      return animated ? $r('app.media.conv_icon_mail_anim') : $r('app.media.conv_icon_mail')
    case ConversationIconKey.TRANSLATE:
      return animated ? $r('app.media.conv_icon_translate_anim') : $r('app.media.conv_icon_translate')
    case ConversationIconKey.BOOK:
      return animated ? $r('app.media.conv_icon_book_anim') : $r('app.media.conv_icon_book')
    case ConversationIconKey.LEARN:
      return animated ? $r('app.media.conv_icon_learn_anim') : $r('app.media.conv_icon_learn')
    case ConversationIconKey.SCIENCE:
      return animated ? $r('app.media.conv_icon_science_anim') : $r('app.media.conv_icon_science')
    case ConversationIconKey.DESIGN:
      return animated ? $r('app.media.conv_icon_design_anim') : $r('app.media.conv_icon_design')
    case ConversationIconKey.IMAGE:
      return animated ? $r('app.media.conv_icon_image_anim') : $r('app.media.conv_icon_image')
    case ConversationIconKey.MUSIC:
      return animated ? $r('app.media.conv_icon_music_anim') : $r('app.media.conv_icon_music')
    case ConversationIconKey.TRAVEL:
      return animated ? $r('app.media.conv_icon_travel_anim') : $r('app.media.conv_icon_travel')
    case ConversationIconKey.FOOD:
      return animated ? $r('app.media.conv_icon_food_anim') : $r('app.media.conv_icon_food')
    case ConversationIconKey.HEALTH:
      return animated ? $r('app.media.conv_icon_health_anim') : $r('app.media.conv_icon_health')
    case ConversationIconKey.MONEY:
      return animated ? $r('app.media.conv_icon_money_anim') : $r('app.media.conv_icon_money')
    case ConversationIconKey.GAME:
      return animated ? $r('app.media.conv_icon_game_anim') : $r('app.media.conv_icon_game')
    case ConversationIconKey.HOME:
      return animated ? $r('app.media.conv_icon_home_anim') : $r('app.media.conv_icon_home')
    case ConversationIconKey.CHAT:
    default:
      return animated ? $r('app.media.conv_icon_chat_anim') : $r('app.media.conv_icon_chat')
  }
}

export function resolveConversationIconGlyphResource(iconCategory: string): Resource {
  const key = resolveConversationIconKey(iconCategory)
  switch (key) {
    case ConversationIconKey.SPARK:
      return $r('app.media.conv_glyph_spark')
    case ConversationIconKey.IDEA:
      return $r('app.media.conv_glyph_idea')
    case ConversationIconKey.PLAN:
      return $r('app.media.conv_glyph_plan')
    case ConversationIconKey.CODE:
      return $r('app.media.conv_glyph_code')
    case ConversationIconKey.BUG:
      return $r('app.media.conv_glyph_bug')
    case ConversationIconKey.DATA:
      return $r('app.media.conv_glyph_data')
    case ConversationIconKey.MATH:
      return $r('app.media.conv_glyph_math')
    case ConversationIconKey.WRITE:
      return $r('app.media.conv_glyph_write')
    case ConversationIconKey.DOC:
      return $r('app.media.conv_glyph_doc')
    case ConversationIconKey.MAIL:
      return $r('app.media.conv_glyph_mail')
    case ConversationIconKey.TRANSLATE:
      return $r('app.media.conv_glyph_translate')
    case ConversationIconKey.BOOK:
      return $r('app.media.conv_glyph_book')
    case ConversationIconKey.LEARN:
      return $r('app.media.conv_glyph_learn')
    case ConversationIconKey.SCIENCE:
      return $r('app.media.conv_glyph_science')
    case ConversationIconKey.DESIGN:
      return $r('app.media.conv_glyph_design')
    case ConversationIconKey.IMAGE:
      return $r('app.media.conv_glyph_image')
    case ConversationIconKey.MUSIC:
      return $r('app.media.conv_glyph_music')
    case ConversationIconKey.TRAVEL:
      return $r('app.media.conv_glyph_travel')
    case ConversationIconKey.FOOD:
      return $r('app.media.conv_glyph_food')
    case ConversationIconKey.HEALTH:
      return $r('app.media.conv_glyph_health')
    case ConversationIconKey.MONEY:
      return $r('app.media.conv_glyph_money')
    case ConversationIconKey.GAME:
      return $r('app.media.conv_glyph_game')
    case ConversationIconKey.HOME:
      return $r('app.media.conv_glyph_home')
    case ConversationIconKey.CHAT:
    default:
      return $r('app.media.conv_glyph_chat')
  }
}
