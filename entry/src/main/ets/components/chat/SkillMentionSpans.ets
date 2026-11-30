import { SlashSkillReference } from '../../utils/SlashCommandUtils'

interface SkillMentionOptions {
  content: string
  reference: SlashSkillReference | undefined
  accent: string
}

@Builder
export function SkillMentionSpans($$: SkillMentionOptions) {
  if ($$.reference) {
    Span($$.reference.name)
      .fontColor($$.accent)
      .fontWeight(FontWeight.Medium)
    if ($$.reference.body.length > 0) {
      Span(' ' + $$.reference.body)
    }
  } else {
    Span($$.content)
  }
}
