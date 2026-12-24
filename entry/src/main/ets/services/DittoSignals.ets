// Ditto 的轻量信号总线：无任何业务依赖，避免与知识库 / 入口能力形成循环引用。
export type DittoSignalListener = (signal: string) => void

export const DITTO_SIGNAL_KNOWLEDGE_CHANGED: string = 'knowledge_changed'
export const DITTO_SIGNAL_OPEN_DESK: string = 'open_desk'
export const DITTO_SIGNAL_GUIDE_ENTRY: string = 'guide_entry'
export const DITTO_SIGNAL_APP_FOREGROUND: string = 'app_foreground'
export const DITTO_SIGNAL_REMINDER_CREATED: string = 'reminder_created'

export interface DittoCreatedReminderPayload {
  routineId: string
  title: string
  scheduleText: string
  ringAlert: boolean
  isAiTask?: boolean
  detailText?: string
}

let dittoSignalListeners: DittoSignalListener[] = []
let pendingOpenDesk: boolean = false
let pendingFocusCardId: string = ''
let latestCreatedReminder: DittoCreatedReminderPayload | null = null

export function emitDittoSignal(signal: string): void {
  if (signal === DITTO_SIGNAL_OPEN_DESK && dittoSignalListeners.length === 0) {
    pendingOpenDesk = true
  }
  const snapshot = dittoSignalListeners.slice()
  for (let i = 0; i < snapshot.length; i++) {
    try {
      snapshot[i](signal)
    } catch (_error) {
    }
  }
}

export function requestOpenDittoDesk(cardId: string = ''): void {
  pendingFocusCardId = cardId
  emitDittoSignal(DITTO_SIGNAL_OPEN_DESK)
}

export function requestGuideDittoEntry(): void {
  emitDittoSignal(DITTO_SIGNAL_GUIDE_ENTRY)
}

export function consumePendingDittoFocusCardId(): string {
  const id = pendingFocusCardId
  pendingFocusCardId = ''
  return id
}

export function addDittoSignalListener(listener: DittoSignalListener): () => void {
  dittoSignalListeners.push(listener)
  return (): void => {
    dittoSignalListeners = dittoSignalListeners.filter((item: DittoSignalListener) => item !== listener)
  }
}

export function markPendingDittoOpenDesk(): void {
  pendingOpenDesk = true
}

export function consumePendingDittoOpenDesk(): boolean {
  const pending = pendingOpenDesk
  pendingOpenDesk = false
  return pending
}

export function emitDittoReminderCreated(payload: DittoCreatedReminderPayload): void {
  latestCreatedReminder = payload
  emitDittoSignal(DITTO_SIGNAL_REMINDER_CREATED)
}

export function consumeLatestDittoCreatedReminder(): DittoCreatedReminderPayload | null {
  const current = latestCreatedReminder
  latestCreatedReminder = null
  return current
}
