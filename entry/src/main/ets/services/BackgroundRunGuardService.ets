import { Context, wantAgent, WantAgent } from '@kit.AbilityKit'
import { backgroundTaskManager } from '@kit.BackgroundTasksKit'

const DEFAULT_BUNDLE_NAME = 'com.zixiao.xcube'
const DEFAULT_ABILITY_NAME = 'EntryAbility'

export class BackgroundRunGuardService {
  private static instance: BackgroundRunGuardService | null = null
  private context: Context | null = null
  private appInBackground: boolean = false
  private runningTaskCount: number = 0
  private audioPlaybackActive: boolean = false
  private continuousTaskActive: boolean = false
  private activeModesKey: string = ''
  private syncInProgress: boolean = false
  private syncAgainRequested: boolean = false

  static getInstance(): BackgroundRunGuardService {
    if (BackgroundRunGuardService.instance === null) {
      BackgroundRunGuardService.instance = new BackgroundRunGuardService()
    }
    return BackgroundRunGuardService.instance
  }

  initialize(context: Context): void {
    this.context = context
  }

  onAppBackgroundChanged(inBackground: boolean): void {
    this.appInBackground = inBackground
    void this.syncContinuousTaskState()
  }

  updateRunningTaskCount(count: number): void {
    this.runningTaskCount = count
    void this.syncContinuousTaskState()
  }

  setAudioPlaybackActive(active: boolean): void {
    if (this.audioPlaybackActive === active) {
      return
    }
    this.audioPlaybackActive = active
    void this.syncContinuousTaskState()
  }

  private buildDesiredModes(): Array<string> {
    const modes: Array<string> = []
    if (this.audioPlaybackActive) {
      modes.push('audioPlayback')
    }
    if (this.appInBackground && this.runningTaskCount > 0) {
      modes.push('dataTransfer')
    }
    return modes
  }

  private async syncContinuousTaskState(): Promise<void> {
    if (this.syncInProgress) {
      this.syncAgainRequested = true
      return
    }
    this.syncInProgress = true

    try {
      if (this.context === null) {
        return
      }

      const desiredModes = this.buildDesiredModes()
      if (desiredModes.length === 0) {
        await this.stopContinuousTaskIfNeeded()
      } else {
        await this.ensureContinuousTaskModes(desiredModes)
      }
    } finally {
      this.syncInProgress = false
      if (this.syncAgainRequested) {
        this.syncAgainRequested = false
        void this.syncContinuousTaskState()
      }
    }
  }

  private async ensureContinuousTaskModes(modes: Array<string>): Promise<void> {
    if (this.context === null) {
      return
    }
    const desiredKey = modes.join(',')
    if (this.continuousTaskActive && this.activeModesKey === desiredKey) {
      return
    }

    if (this.continuousTaskActive) {
      try {
        await backgroundTaskManager.updateBackgroundRunning(this.context, modes)
        this.activeModesKey = desiredKey
        console.info('BackgroundRunGuardService', `Background running updated (${desiredKey})`)
        return
      } catch (error) {
        console.warn('BackgroundRunGuardService',
          `updateBackgroundRunning failed, restarting (${desiredKey}): ${JSON.stringify(error)}`)
        await this.stopContinuousTaskIfNeeded()
      }
    }

    try {
      const wantAgentObj = await this.createWantAgent()
      await backgroundTaskManager.startBackgroundRunning(this.context, modes, wantAgentObj)
      this.continuousTaskActive = true
      this.activeModesKey = desiredKey
      console.info('BackgroundRunGuardService', `Background running started (${desiredKey})`)
    } catch (error) {
      console.error('BackgroundRunGuardService',
        `Failed to start background running (${desiredKey}): ${JSON.stringify(error)}`)
    }
  }

  private async stopContinuousTaskIfNeeded(): Promise<void> {
    if (this.context === null || !this.continuousTaskActive) {
      return
    }

    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context)
      this.continuousTaskActive = false
      this.activeModesKey = ''
      console.info('BackgroundRunGuardService', 'Background running stopped')
    } catch (error) {
      this.continuousTaskActive = false
      this.activeModesKey = ''
      console.error('BackgroundRunGuardService', `Failed to stop background running: ${JSON.stringify(error)}`)
    }
  }

  private async createWantAgent(): Promise<WantAgent> {
    const wantInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: DEFAULT_BUNDLE_NAME,
          abilityName: DEFAULT_ABILITY_NAME
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 100,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    }
    return await wantAgent.getWantAgent(wantInfo)
  }
}

export function getBackgroundRunGuardService(): BackgroundRunGuardService {
  return BackgroundRunGuardService.getInstance()
}
