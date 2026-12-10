import { i18n } from '@kit.LocalizationKit';

export interface CalloutStyleConfig {
  accentColor: string;
  backgroundColor: string;
  borderColor: string;
  badgeBgColor: string;
  badgeText: string;
  symbolIcon?: Resource;
  defaultTitleZh: string;
  defaultTitleEn: string;
}

export function isChineseMarkdownLocale(): boolean {
  try {
    const preferred = i18n.System.getAppPreferredLanguage();
    if (preferred && preferred.trim().length > 0) {
      return preferred.toLowerCase().startsWith('zh');
    }
  } catch (_err) {
  }
  try {
    const systemLang = i18n.System.getSystemLanguage();
    return systemLang.toLowerCase().startsWith('zh');
  } catch (_err) {
    return true;
  }
}

export function getCalloutStyleConfig(calloutType: string | undefined, isDark: boolean): CalloutStyleConfig | undefined {
  if (!calloutType) {
    return undefined;
  }
  const normalized = calloutType.trim().toLowerCase();
  switch (normalized) {
    case 'important':
      return {
        accentColor: isDark ? '#A371F7' : '#8250DF',
        backgroundColor: isDark ? '#24A371F7' : '#128250DF',
        borderColor: isDark ? '#38A371F7' : '#268250DF',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.exclamationmark_circle'),
        defaultTitleZh: '重要',
        defaultTitleEn: 'Important'
      };
    case 'note':
      return {
        accentColor: isDark ? '#4493F8' : '#0969DA',
        backgroundColor: isDark ? '#244493F8' : '#120969DA',
        borderColor: isDark ? '#384493F8' : '#260969DA',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.info_circle'),
        defaultTitleZh: '说明',
        defaultTitleEn: 'Note'
      };
    case 'first':
      return {
        accentColor: isDark ? '#FBBF24' : '#B45309',
        backgroundColor: isDark ? '#22FBBF24' : '#12D97706',
        borderColor: isDark ? '#38FBBF24' : '#28D97706',
        badgeBgColor: isDark ? '#2EFBBF24' : '#1ED97706',
        badgeText: '1',
        defaultTitleZh: '第一',
        defaultTitleEn: 'First'
      };
    case 'second':
      return {
        accentColor: isDark ? '#38BDF8' : '#0369A1',
        backgroundColor: isDark ? '#2238BDF8' : '#120284C7',
        borderColor: isDark ? '#3838BDF8' : '#280284C7',
        badgeBgColor: isDark ? '#2E38BDF8' : '#1E0284C7',
        badgeText: '2',
        defaultTitleZh: '第二',
        defaultTitleEn: 'Second'
      };
    case 'third':
      return {
        accentColor: isDark ? '#FB923C' : '#C2410C',
        backgroundColor: isDark ? '#22FB923C' : '#12EA580C',
        borderColor: isDark ? '#38FB923C' : '#28EA580C',
        badgeBgColor: isDark ? '#2EFB923C' : '#1EEA580C',
        badgeText: '3',
        defaultTitleZh: '第三',
        defaultTitleEn: 'Third'
      };
    case 'notdo':
      return {
        accentColor: isDark ? '#F85149' : '#CF222E',
        backgroundColor: isDark ? '#24F85149' : '#12CF222E',
        borderColor: isDark ? '#38F85149' : '#28CF222E',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.xmark_circle_fill'),
        defaultTitleZh: '禁止',
        defaultTitleEn: 'Do Not'
      };
    case 'spaceship':
      return {
        accentColor: isDark ? '#818CF8' : '#4F46E5',
        backgroundColor: isDark ? '#24818CF8' : '#124F46E5',
        borderColor: isDark ? '#38818CF8' : '#264F46E5',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.fast'),
        defaultTitleZh: '探索',
        defaultTitleEn: 'Spaceship'
      };
    case 'pencil':
      return {
        accentColor: isDark ? '#2DD4BF' : '#0F766E',
        backgroundColor: isDark ? '#222DD4BF' : '#120D9488',
        borderColor: isDark ? '#382DD4BF' : '#260D9488',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.AI_pencil'),
        defaultTitleZh: '笔记',
        defaultTitleEn: 'Pencil'
      };
    case 'tip':
      return {
        accentColor: isDark ? '#3FB950' : '#1A7F37',
        backgroundColor: isDark ? '#243FB950' : '#121A7F37',
        borderColor: isDark ? '#383FB950' : '#261A7F37',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.lightbulb'),
        defaultTitleZh: '提示',
        defaultTitleEn: 'Tip'
      };
    case 'warning':
      return {
        accentColor: isDark ? '#D29922' : '#9A6700',
        backgroundColor: isDark ? '#24D29922' : '#129A6700',
        borderColor: isDark ? '#38D29922' : '#269A6700',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.exclamationmark_triangle'),
        defaultTitleZh: '警告',
        defaultTitleEn: 'Warning'
      };
    case 'caution':
      return {
        accentColor: isDark ? '#F85149' : '#CF222E',
        backgroundColor: isDark ? '#24F85149' : '#12CF222E',
        borderColor: isDark ? '#38F85149' : '#28CF222E',
        badgeBgColor: '',
        badgeText: '',
        symbolIcon: $r('sys.symbol.hand_raised_filled_hexagon'),
        defaultTitleZh: '注意',
        defaultTitleEn: 'Caution'
      };
    default:
      return undefined;
  }
}

export function getCalloutDefaultTitle(config: CalloutStyleConfig): string {
  return isChineseMarkdownLocale() ? config.defaultTitleZh : config.defaultTitleEn;
}

export function getDetailsDefaultSummary(): string {
  return isChineseMarkdownLocale() ? '详情' : 'Details';
}
