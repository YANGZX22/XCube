import { KnowledgeDocument } from '../services/KnowledgeDocumentService'

export enum KnowledgeFileType {
  All, PDF, Word, Spreadsheet, Presentation, Text, Image, Email, Other
}

export enum KnowledgeFileSort {
  Recent, Name, Size, Type
}

export const KNOWLEDGE_FILE_TYPES: KnowledgeFileType[] = [
  KnowledgeFileType.All, KnowledgeFileType.PDF, KnowledgeFileType.Word, KnowledgeFileType.Spreadsheet,
  KnowledgeFileType.Presentation, KnowledgeFileType.Text, KnowledgeFileType.Image, KnowledgeFileType.Email,
  KnowledgeFileType.Other
]

function getFileType(name: string, mime: string): KnowledgeFileType {
  if (name.endsWith('.pdf') || mime === 'application/pdf') return KnowledgeFileType.PDF
  if (/\.docx?$/.test(name) || mime === 'application/msword' ||
    mime === 'application/vnd.openxmlformats-officedocument.wordprocessingml.document') return KnowledgeFileType.Word
  if (/\.(xlsx?|csv)$/.test(name) || mime === 'application/vnd.ms-excel' || mime === 'text/csv' ||
    mime === 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') return KnowledgeFileType.Spreadsheet
  if (/\.pptx?$/.test(name) || mime === 'application/vnd.ms-powerpoint' ||
    mime === 'application/vnd.openxmlformats-officedocument.presentationml.presentation') {
    return KnowledgeFileType.Presentation
  }
  if (mime.startsWith('image/') || /\.(jpe?g|png|webp|bmp)$/.test(name)) return KnowledgeFileType.Image
  if (/\.(txt|md|markdown)$/.test(name) || mime.startsWith('text/') || mime === 'application/json' ||
    mime === 'application/xml' || mime === 'application/x-yaml') return KnowledgeFileType.Text
  return KnowledgeFileType.Other
}

@ObservedV2
export class KnowledgeFileEntry {
  readonly document: KnowledgeDocument
  readonly searchName: string
  readonly fileType: KnowledgeFileType
  readonly category: KnowledgeFileType
  @Trace status: string = ''
  @Trace chunkCount: number = 0
  @Trace errorMessage: string = ''
  @Trace isPendingImport: boolean = false

  constructor(document: KnowledgeDocument, isPendingImport: boolean = false) {
    this.document = document
    this.isPendingImport = isPendingImport
    this.searchName = document.originalName.toLowerCase()
    this.fileType = getFileType(this.searchName, document.mimeType.split(';')[0].trim().toLowerCase())
    // 邮件是来源分类。预览仍以附件本身的格式为准。
    this.category = this.searchName.startsWith('邮件-') ? KnowledgeFileType.Email : this.fileType
    this.updateIndex(document)
  }

  updateIndex(document: KnowledgeDocument): void {
    this.status = document.status
    this.chunkCount = document.chunkCount
    this.errorMessage = document.errorMessage
  }
}

export class KnowledgeFileCatalog {
  private readonly byType: Map<KnowledgeFileType, KnowledgeFileEntry[]> = new Map()

  constructor(entries: KnowledgeFileEntry[], order: KnowledgeFileSort) {
    const files = entries.slice()
    const names = order === KnowledgeFileSort.Name ? new Intl.Collator(undefined, { numeric: true }) : undefined
    files.sort((left: KnowledgeFileEntry, right: KnowledgeFileEntry): number => {
      if (left.isPendingImport !== right.isPendingImport) {
        return left.isPendingImport ? -1 : 1
      }
      if (order === KnowledgeFileSort.Type && left.category !== right.category) {
        return left.category - right.category
      }
      if (names !== undefined) {
        const nameOrder = names.compare(left.searchName, right.searchName)
        if (nameOrder !== 0) return nameOrder
      } else if (order === KnowledgeFileSort.Size && left.document.size !== right.document.size) {
        return right.document.size - left.document.size
      }
      return right.document.createdAt - left.document.createdAt || right.document.updatedAt - left.document.updatedAt ||
        left.document.id.localeCompare(right.document.id)
    })
    this.byType.set(KnowledgeFileType.All, files)
    for (const file of files) {
      const group = this.byType.get(file.category)
      if (group === undefined) {
        this.byType.set(file.category, [file])
      } else {
        group.push(file)
      }
    }
  }

  hasCategory(category: KnowledgeFileType): boolean {
    return this.byType.has(category)
  }

  files(category: KnowledgeFileType, search: string): KnowledgeFileEntry[] {
    const files = this.byType.get(category) ?? []
    const query = search.trim().toLowerCase()
    return query === '' ? files : files.filter((file: KnowledgeFileEntry): boolean => file.searchName.includes(query))
  }
}
