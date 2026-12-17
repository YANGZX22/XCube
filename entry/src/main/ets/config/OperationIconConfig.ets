export enum OperationIconKind {
  DELETE = 'delete',
  ARCHIVE = 'archive',
  UNARCHIVE = 'unarchive',
  REFRESH = 'refresh'
}

export function resolveOperationIconResource(kind: OperationIconKind, white: boolean = false): Resource {
  if (kind === OperationIconKind.DELETE) {
    return white ? $r('app.media.op_icon_delete_white') : $r('app.media.op_icon_delete')
  }
  switch (kind) {
    case OperationIconKind.ARCHIVE: return $r('app.media.op_icon_archive')
    case OperationIconKind.UNARCHIVE: return $r('app.media.op_icon_unarchive')
    case OperationIconKind.REFRESH:
    default:
      return $r('app.media.op_icon_refresh')
  }
}

export function resolveOperationAccentColor(kind: OperationIconKind, isDarkMode: boolean): string {
  switch (kind) {
    case OperationIconKind.DELETE:
      return isDarkMode ? '#FF8F86' : '#C42B20'
    case OperationIconKind.ARCHIVE:
      return isDarkMode ? '#FFCB7A' : '#A86400'
    case OperationIconKind.UNARCHIVE:
      return isDarkMode ? '#8FB2FF' : '#2458D6'
    case OperationIconKind.REFRESH:
    default:
      return isDarkMode ? '#6FDCA6' : '#12804D'
  }
}

export function resolveOperationAnimDurationMs(kind: OperationIconKind): number {
  return kind === OperationIconKind.REFRESH ? 1100 : 1400
}
