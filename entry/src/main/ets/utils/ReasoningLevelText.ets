import { ReasoningLevel } from '../models/ChatModels'

export function getReasoningLevelLabel(level: string, useProviderDefault: boolean): ResourceStr {
  switch (level.toLowerCase()) {
    case ReasoningLevel.AUTO:
      return useProviderDefault ? $r('app.string.reasoning_level_provider_default') : $r('app.string.reasoning_level_auto')
    case ReasoningLevel.MINIMAL:
      return $r('app.string.reasoning_level_minimal')
    case ReasoningLevel.LOW:
      return $r('app.string.reasoning_level_low')
    case ReasoningLevel.MEDIUM:
      return $r('app.string.reasoning_level_medium')
    case ReasoningLevel.HIGH:
      return $r('app.string.reasoning_level_high')
    case ReasoningLevel.XHIGH:
      return $r('app.string.reasoning_level_xhigh')
    case ReasoningLevel.MAX:
      return $r('app.string.reasoning_level_max')
    case ReasoningLevel.OFF:
      return $r('app.string.reasoning_level_off')
    default:
      return level
  }
}
