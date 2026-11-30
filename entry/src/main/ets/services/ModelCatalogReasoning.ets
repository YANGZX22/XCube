export interface CatalogThinkingBudget {
  min?: number
  max?: number
}

export interface CatalogReasoning {
  supported?: boolean
  toggle?: boolean
  effort?: string[]
  budget?: CatalogThinkingBudget
}

// models.dev v2 describes controls per provider, with optional per-API overrides.
export function catalogReasoningLevels(base?: CatalogReasoning, api?: CatalogReasoning,
  acceptsBudget: boolean = true): string[] | undefined {
  if (!(api?.supported ?? base?.supported)) return undefined
  const levels: string[] = []
  if (api?.toggle ?? base?.toggle) levels.push('none')
  const efforts = api?.effort ?? base?.effort
  const budget = api?.budget ?? base?.budget
  if (Array.isArray(efforts) && efforts.length > 0) {
    for (const effort of efforts) {
      if (typeof effort === 'string' && effort !== 'default' && effort.trim() !== '' && !levels.includes(effort)) {
        levels.push(effort)
      }
    }
  } else if (acceptsBudget && budget !== undefined) {
    const min = Math.max(1, Math.ceil(budget.min ?? 1))
    const max = Math.floor(budget.max ?? 0)
    if (Number.isSafeInteger(min) && Number.isSafeInteger(max) && max >= min) {
      for (const tokens of [min, 1024, 8192, 16384, 32768, max]) {
        if (tokens >= min && tokens <= max && !levels.includes(String(tokens))) levels.push(String(tokens))
      }
    }
  }
  // Preserve an explicit provider-default-only contract, distinct from missing metadata.
  return levels.length > 0 ? levels : ['auto']
}
