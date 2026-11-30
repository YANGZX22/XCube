import { ReasoningLevel } from '../../models/ChatModels'
import { normalizeReasoningOption, ReasoningControlMode } from '../../services/ProviderCompatibilityRegistry'

export function normalizeStoredChatReasoningLevel(value: string): string {
  return value.trim() || ReasoningLevel.OFF
}

export function resolveModelSwitchReasoningLevel(controlMode: ReasoningControlMode,
  options: string[] = [], remembered: string = ''): string {
  if (controlMode === ReasoningControlMode.NONE || options.length === 0) return ReasoningLevel.OFF
  if (remembered !== '') {
    const level = normalizeReasoningOption(remembered, options)
    if (options.includes(level)) return level
  }
  return options[0]
}
