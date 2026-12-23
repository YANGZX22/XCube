import { UIContext } from '@kit.ArkUI'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'

export function showSkillDeleteDialog(
  context: UIContext,
  title: ResourceStr,
  message: ResourceStr,
  onDelete: () => void
): void {
  context.showAlertDialog({
    systemMaterial: createAppImmersiveMaterial(),
    title: title,
    message: message,
    autoCancel: true,
    alignment: DialogAlignment.Center,
    primaryButton: {
      value: $r('app.string.cancel'),
      action: (): void => {}
    },
    secondaryButton: {
      value: $r('app.string.delete'),
      fontColor: $r('app.color.status_error'),
      action: (): void => {
        onDelete()
      }
    }
  })
}
