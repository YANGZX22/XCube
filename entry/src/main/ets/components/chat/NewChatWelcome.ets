import { getAppUiState } from '../../state/AppUiState'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import { MANUSCRIPT_HEADING_FONT } from '../../utils/ManuscriptVisualUtils'

export function getNewChatGreeting(openedAt: Date, variant: number, greetingName: string): Resource {
  const name = greetingName.trim()
  const chinese = isChineseAppLanguage()
  const suffix = name === '' ? '' : (chinese ? `，${name}` : `, ${name}`)
  const vocative = name !== '' && chinese ? `${name}，` : suffix
  const hour = openedAt.getHours()
  let choices: Resource[]
  if (hour < 5 || hour >= 22) {
    choices = [$r('app.string.welcome_late', suffix), $r('app.string.welcome_late_idea', suffix),
      $r('app.string.welcome_late_note', vocative), $r('app.string.welcome_late_company', suffix)]
  } else if (hour < 11) {
    choices = [$r('app.string.welcome_morning', suffix), $r('app.string.welcome_morning_idea', vocative),
      $r('app.string.welcome_morning_plan', vocative), $r('app.string.welcome_morning_read', suffix)]
  } else if (hour < 14) {
    choices = [$r('app.string.welcome_noon', suffix), $r('app.string.welcome_noon_break', suffix),
      $r('app.string.welcome_noon_catchup', suffix), $r('app.string.welcome_noon_next', vocative)]
  } else if (hour < 18) {
    choices = [$r('app.string.welcome_afternoon', suffix), $r('app.string.welcome_coffee', vocative),
      $r('app.string.welcome_afternoon_hand', suffix), $r('app.string.welcome_afternoon_detour', vocative)]
  } else {
    choices = [$r('app.string.welcome_evening', suffix), $r('app.string.welcome_evening_story', vocative),
      $r('app.string.welcome_evening_keep', vocative), $r('app.string.welcome_evening_tomorrow', suffix)]
  }
  choices.push($r('app.string.welcome_idea', vocative), $r('app.string.welcome_curious', suffix),
    $r('app.string.welcome_make', vocative))
  const weekend = openedAt.getDay() === 0 || openedAt.getDay() === 6
  choices.push(weekend ? $r('app.string.welcome_weekend', suffix) : $r('app.string.welcome_start', vocative))
  choices.push(weekend ? $r('app.string.welcome_weekend_project', vocative) : $r('app.string.welcome_weekday_pick', vocative))
  return choices[Math.floor(variant * choices.length)]
}

@ComponentV2
export struct NewChatWelcome {
  @Require @Param openedAt: Date
  @Require @Param variant: number
  @Param greetingName: string = ''
  @Param topInset: number = 0
  @Param bottomInset: number = 0

  build() {
    Column({ space: 12 }) {
      Image($r('app.media.welcome_cube'))
        .width(64).height(64).objectFit(ImageFit.Contain)
        .accessibilityLevel('no')
      Text(getNewChatGreeting(this.openedAt, this.variant, this.greetingName))
        .fontFamily(MANUSCRIPT_HEADING_FONT)
        .fontSize(27).fontWeight(FontWeight.Medium)
        .fontColor(getAppUiState().themeTextPrimary)
        .textAlign(TextAlign.Center)
        .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%').height('100%')
    .padding({ left: 24, right: 24, top: this.topInset, bottom: this.bottomInset })
    .justifyContent(FlexAlign.Center)
    .hitTestBehavior(HitTestMode.None)
  }
}
