import { InAppTaskAlertPayloadData, OpenSessionPayloadData } from '../models/TaskAlertModels'

export function parseOpenSessionPayload(payloadText: string): OpenSessionPayloadData | null {
  if (payloadText === '') {
    return null
  }
  try {
    const payload = JSON.parse(payloadText) as OpenSessionPayloadData
    if (typeof payload?.sessionId !== 'string' || payload.sessionId.trim() === '') {
      return null
    }
    return payload
  } catch (_error) {
    return null
  }
}

export function parseInAppTaskAlertPayload(payloadText: string): InAppTaskAlertPayloadData | null {
  if (payloadText === '') {
    return null
  }
  try {
    return JSON.parse(payloadText) as InAppTaskAlertPayloadData
  } catch (_error) {
    return null
  }
}
