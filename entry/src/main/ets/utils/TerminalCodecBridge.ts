import { gzipSync, gunzipSync, zipSync, unzipSync, DeflateOptions } from 'fflate'
import { parse as parseYaml, parseAllDocuments, stringify as stringifyYaml } from 'yaml'

export class ZipArchiveEntry {
  path: string
  bytes: Uint8Array
  originalSize: number

  constructor(path: string, bytes: Uint8Array, originalSize: number) {
    this.path = path
    this.bytes = bytes
    this.originalSize = originalSize
  }
}

function clampCompressionLevel(level: number): 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 {
  const rounded = Math.max(0, Math.min(9, Math.floor(level)))
  return rounded as 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9
}

export function compressGzipBytes(input: Uint8Array, level: number = 6): Uint8Array {
  const opts: DeflateOptions = { level: clampCompressionLevel(level) }
  return gzipSync(input, opts)
}

export function decompressGzipBytes(input: Uint8Array): Uint8Array {
  return gunzipSync(input)
}

export function packZipEntries(entries: ZipArchiveEntry[], level: number = 6): Uint8Array {
  const zippable: Record<string, Uint8Array> = Object.create(null)
  for (let i = 0; i < entries.length; i++) {
    const item = entries[i]
    zippable[item.path] = item.bytes
  }
  return zipSync(zippable, { level: clampCompressionLevel(level) })
}

export function unpackZipEntries(archive: Uint8Array): ZipArchiveEntry[] {
  const sizes = new Map<string, number>()
  const extracted = unzipSync(archive, {
    filter: (info): boolean => {
      sizes.set(info.name, info.originalSize)
      return true
    }
  })
  const keys = Object.keys(extracted)
  const out: ZipArchiveEntry[] = []
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i]
    const data = extracted[key]
    const orig = sizes.get(key) ?? data.byteLength
    out.push(new ZipArchiveEntry(key, data, orig))
  }
  return out
}

export function parseYamlDocsToJsonStrings(raw: string): string[] {
  if (raw.trim() === '') {
    return []
  }
  const docs = parseAllDocuments(raw)
  if (docs.length === 0) {
    const val: unknown = parseYaml(raw)
    return [JSON.stringify(val ?? null)]
  }
  const out: string[] = []
  for (let i = 0; i < docs.length; i++) {
    const doc = docs[i]
    if (doc.errors.length > 0) {
      throw new Error(doc.errors[0].message)
    }
    const jsVal: unknown = doc.toJS({ maxAliasCount: 128 })
    out.push(JSON.stringify(jsVal === undefined ? null : jsVal))
  }
  return out
}

export function formatJsonStringToYaml(jsonStr: string, indent: number = 2): string {
  const parsed: unknown = JSON.parse(jsonStr)
  const safeIndent = Math.max(1, Math.min(8, Math.floor(indent)))
  return stringifyYaml(parsed, { indent: safeIndent })
}
