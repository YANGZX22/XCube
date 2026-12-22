// Ditto 持续跟进（WATCH）后台巡检扩展：
// 由 HarmonyOS WorkScheduler 在联网且满足系统省电调度条件时自动拉起，
// 采集最新素材并交由模型结合上次状态快照判定是否值得立即提醒，命中后即时推送系统通知。
import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { getDittoService } from '../services/DittoService'

const DOMAIN: number = 0x0000
const TAG: string = 'DittoWorkScheduler'

export default class DittoWorkSchedulerAbility extends WorkSchedulerExtensionAbility {
  onWorkStart(workInfo: workScheduler.WorkInfo): void {
    hilog.info(DOMAIN, TAG, 'onWorkStart workId=%{public}d', workInfo.workId)
    void getDittoService().runBackgroundWatchPatrol(this.context).then((produced: number): void => {
      hilog.info(DOMAIN, TAG, 'onWorkStart finished produced=%{public}d', produced)
    }).catch((error: Object): void => {
      hilog.warn(DOMAIN, TAG, 'onWorkStart error=%{public}s', JSON.stringify(error))
    })
  }

  onWorkStop(workInfo: workScheduler.WorkInfo): void {
    hilog.info(DOMAIN, TAG, 'onWorkStop workId=%{public}d', workInfo.workId)
  }
}
