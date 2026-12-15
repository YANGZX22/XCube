import { util } from '@kit.ArkTS'
import {
  compressGzipBytes,
  decompressGzipBytes,
  packZipEntries,
  unpackZipEntries,
  ZipArchiveEntry
} from '../../utils/TerminalCodecBridge'
import { ShellCommandOutput } from './PosixShellEngine'
import {
  formatPosixMode,
  globPatternToRegExp,
  TerminalVirtualFs,
  VirtualFileEntry
} from './TerminalVirtualFs'

const TAR_BLOCK_SIZE: number = 512
const MAX_ARCHIVE_BYTES: number = 48 * 1024 * 1024

export class TarEntryRecord {
  path: string = ''
  isDirectory: boolean = false
  mode: number = 0o644
  mtimeSec: number = 0
  bytes: Uint8Array = new Uint8Array(0)
}

export function bytesToLatin1Pipe(bytes: Uint8Array): string {
  const chunks: string[] = []
  const chunkSize = 8192
  for (let offset = 0; offset < bytes.byteLength; offset += chunkSize) {
    const end = Math.min(bytes.byteLength, offset + chunkSize)
    let part = ''
    for (let i = offset; i < end; i++) {
      part += String.fromCharCode(bytes[i])
    }
    chunks.push(part)
  }
  return chunks.join('')
}

export function latin1PipeToBytes(data: string): Uint8Array {
  let allByteRange = true
  for (let i = 0; i < data.length; i++) {
    if (data.charCodeAt(i) > 0xFF) {
      allByteRange = false
      break
    }
  }
  if (!allByteRange) {
    return new util.TextEncoder().encodeInto(data)
  }
  const out = new Uint8Array(data.length)
  for (let i = 0; i < data.length; i++) {
    out[i] = data.charCodeAt(i) & 0xFF
  }
  return out
}

function isGzipBuffer(bytes: Uint8Array): boolean {
  return bytes.byteLength >= 2 && bytes[0] === 0x1F && bytes[1] === 0x8B
}

function sanitizeArchiveMemberPath(rawPath: string, stripComponents: number): string {
  let clean = rawPath.replace(/\\/g, '/')
  while (clean.startsWith('/')) {
    clean = clean.substring(1)
  }
  while (clean.startsWith('./')) {
    clean = clean.substring(2)
  }
  const isDir = clean.endsWith('/')
  const rawParts = clean.split('/')
  const safeParts: string[] = []
  for (let i = 0; i < rawParts.length; i++) {
    const p = rawParts[i]
    if (p === '' || p === '.') {
      continue
    }
    if (p === '..') {
      throw new Error(`拒绝解压包含路径穿越 '..' 的归档成员: ${rawPath}`)
    }
    safeParts.push(p)
  }
  if (stripComponents > 0) {
    if (safeParts.length <= stripComponents) {
      return ''
    }
    const stripped = safeParts.slice(stripComponents).join('/')
    return isDir ? `${stripped}/` : stripped
  }
  if (safeParts.length === 0) {
    return ''
  }
  const joined = safeParts.join('/')
  return isDir ? `${joined}/` : joined
}

function writeAsciiField(buf: Uint8Array, offset: number, length: number, text: string): void {
  const bytes = new util.TextEncoder().encodeInto(text)
  const limit = Math.min(length, bytes.byteLength)
  for (let i = 0; i < limit; i++) {
    buf[offset + i] = bytes[i]
  }
}

function writeOctalField(buf: Uint8Array, offset: number, length: number, value: number): void {
  const safe = Math.max(0, Math.floor(value))
  const digits = length - 1
  let oct = safe.toString(8)
  if (oct.length > digits) {
    oct = oct.substring(oct.length - digits)
  }
  while (oct.length < digits) {
    oct = `0${oct}`
  }
  writeAsciiField(buf, offset, digits, oct)
  buf[offset + digits] = 0
}

function finalizeTarHeaderChecksum(header: Uint8Array): void {
  for (let i = 148; i < 156; i++) {
    header[i] = 0x20
  }
  let sum = 0
  for (let i = 0; i < TAR_BLOCK_SIZE; i++) {
    sum += header[i]
  }
  let oct = sum.toString(8)
  while (oct.length < 6) {
    oct = `0${oct}`
  }
  writeAsciiField(header, 148, 6, oct)
  header[154] = 0
  header[155] = 0x20
}

function buildTarHeaderBlock(
  name: string,
  prefix: string,
  mode: number,
  size: number,
  mtimeSec: number,
  typeFlag: string
): Uint8Array {
  const header = new Uint8Array(TAR_BLOCK_SIZE)
  writeAsciiField(header, 0, 100, name)
  writeOctalField(header, 100, 8, mode & 0o7777)
  writeOctalField(header, 108, 8, 1000)
  writeOctalField(header, 116, 8, 1000)
  writeOctalField(header, 124, 12, size)
  writeOctalField(header, 136, 12, mtimeSec)
  header[156] = typeFlag.charCodeAt(0)
  writeAsciiField(header, 257, 5, 'ustar')
  header[262] = 0
  writeAsciiField(header, 263, 2, '00')
  writeAsciiField(header, 265, 32, 'sandbox')
  writeAsciiField(header, 297, 32, 'sandbox')
  if (prefix !== '') {
    writeAsciiField(header, 345, 155, prefix)
  }
  finalizeTarHeaderChecksum(header)
  return header
}

export function encodeTarArchive(entries: TarEntryRecord[]): Uint8Array {
  const blocks: Uint8Array[] = []
  let totalBytes = 0
  const encoder = new util.TextEncoder()

  const pushBlock = (blk: Uint8Array): void => {
    totalBytes += blk.byteLength
    if (totalBytes > MAX_ARCHIVE_BYTES) {
      throw new Error('TAR 归档体积超过 48 MiB 限制')
    }
    blocks.push(blk)
  }

  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i]
    let fullPath = entry.path.replace(/\\/g, '/')
    while (fullPath.startsWith('/')) {
      fullPath = fullPath.substring(1)
    }
    if (entry.isDirectory && !fullPath.endsWith('/')) {
      fullPath = `${fullPath}/`
    }
    const pathBytes = encoder.encodeInto(fullPath)
    let shortName = fullPath
    let prefix = ''

    if (pathBytes.byteLength > 100) {
      let splitDone = false
      const slashPos = fullPath.lastIndexOf('/', 155)
      if (slashPos > 0) {
        const candidatePrefix = fullPath.substring(0, slashPos)
        const candidateName = fullPath.substring(slashPos + 1)
        if (
          encoder.encodeInto(candidatePrefix).byteLength <= 155 &&
          encoder.encodeInto(candidateName).byteLength <= 100 &&
          candidateName.length > 0
        ) {
          prefix = candidatePrefix
          shortName = candidateName
          splitDone = true
        }
      }
      if (!splitDone) {
        // Emit GNU LongLink ('L') header block + padded path payload
        const longPayload = new Uint8Array(pathBytes.byteLength + 1)
        longPayload.set(pathBytes, 0)
        longPayload[pathBytes.byteLength] = 0
        pushBlock(buildTarHeaderBlock('././@LongLink', '', 0o644, longPayload.byteLength, entry.mtimeSec, 'L'))
        const paddedLen = Math.ceil(longPayload.byteLength / TAR_BLOCK_SIZE) * TAR_BLOCK_SIZE
        const padded = new Uint8Array(paddedLen)
        padded.set(longPayload, 0)
        pushBlock(padded)
        shortName = fullPath.substring(0, 99)
        prefix = ''
      }
    }

    const dataSize = entry.isDirectory ? 0 : entry.bytes.byteLength
    const typeFlag = entry.isDirectory ? '5' : '0'
    pushBlock(buildTarHeaderBlock(shortName, prefix, entry.mode, dataSize, entry.mtimeSec, typeFlag))

    if (dataSize > 0) {
      const fullBlocksLen = Math.ceil(dataSize / TAR_BLOCK_SIZE) * TAR_BLOCK_SIZE
      const payload = new Uint8Array(fullBlocksLen)
      payload.set(entry.bytes, 0)
      pushBlock(payload)
    }
  }

  // Two 512-byte zero blocks mark end-of-archive
  pushBlock(new Uint8Array(TAR_BLOCK_SIZE * 2))

  const combined = new Uint8Array(totalBytes)
  let writePos = 0
  for (let i = 0; i < blocks.length; i++) {
    combined.set(blocks[i], writePos)
    writePos += blocks[i].byteLength
  }
  return combined
}

function readNullTerminatedUtf8(buf: Uint8Array, offset: number, length: number): string {
  let end = offset
  const max = Math.min(buf.byteLength, offset + length)
  while (end < max && buf[end] !== 0) {
    end++
  }
  if (end <= offset) {
    return ''
  }
  return util.TextDecoder.create('utf-8', { ignoreBOM: false }).decodeToString(buf.subarray(offset, end))
}

function readTarNumberField(buf: Uint8Array, offset: number, length: number): number {
  if (offset + length > buf.byteLength) {
    return 0
  }
  // Base-256 GNU binary extension when high bit of first byte is set
  if ((buf[offset] & 0x80) !== 0) {
    let val = 0
    for (let i = 1; i < length; i++) {
      val = val * 256 + buf[offset + i]
    }
    return val
  }
  const raw = readNullTerminatedUtf8(buf, offset, length).trim()
  if (raw === '') {
    return 0
  }
  const parsed = Number.parseInt(raw, 8)
  return Number.isNaN(parsed) ? 0 : parsed
}

function isZeroTarBlock(buf: Uint8Array, offset: number): boolean {
  const end = Math.min(buf.byteLength, offset + TAR_BLOCK_SIZE)
  for (let i = offset; i < end; i++) {
    if (buf[i] !== 0) {
      return false
    }
  }
  return true
}

function parsePaxPathOverride(paxData: Uint8Array): string {
  const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(paxData)
  const lines = text.split('\n')
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]
    const spIdx = line.indexOf(' ')
    if (spIdx > 0) {
      const kv = line.substring(spIdx + 1)
      if (kv.startsWith('path=')) {
        return kv.substring(5)
      }
    }
  }
  return ''
}

export function decodeTarArchive(tarBytes: Uint8Array): TarEntryRecord[] {
  const out: TarEntryRecord[] = []
  let offset = 0
  let pendingLongName = ''
  let pendingPaxPath = ''

  while (offset + TAR_BLOCK_SIZE <= tarBytes.byteLength) {
    if (isZeroTarBlock(tarBytes, offset)) {
      offset += TAR_BLOCK_SIZE
      if (offset + TAR_BLOCK_SIZE <= tarBytes.byteLength && isZeroTarBlock(tarBytes, offset)) {
        break
      }
      continue
    }

    const name = readNullTerminatedUtf8(tarBytes, offset, 100)
    const mode = readTarNumberField(tarBytes, offset + 100, 8) || 0o644
    const size = readTarNumberField(tarBytes, offset + 124, 12)
    const mtime = readTarNumberField(tarBytes, offset + 136, 12)
    const typeByte = tarBytes[offset + 156]
    const typeFlag = typeByte === 0 ? '0' : String.fromCharCode(typeByte)
    const magic = readNullTerminatedUtf8(tarBytes, offset + 257, 6)
    const prefix = magic.startsWith('ustar') ? readNullTerminatedUtf8(tarBytes, offset + 345, 155) : ''

    offset += TAR_BLOCK_SIZE
    const paddedDataSize = Math.ceil(size / TAR_BLOCK_SIZE) * TAR_BLOCK_SIZE
    const dataEnd = Math.min(tarBytes.byteLength, offset + size)
    const payload = tarBytes.subarray(offset, dataEnd)
    offset += paddedDataSize

    if (typeFlag === 'L') {
      pendingLongName = readNullTerminatedUtf8(payload, 0, payload.byteLength)
      continue
    }
    if (typeFlag === 'x') {
      pendingPaxPath = parsePaxPathOverride(payload)
      continue
    }
    if (typeFlag === 'g') {
      continue
    }

    let resolvedPath = prefix !== '' ? `${prefix}/${name}` : name
    if (pendingPaxPath !== '') {
      resolvedPath = pendingPaxPath
      pendingPaxPath = ''
    } else if (pendingLongName !== '') {
      resolvedPath = pendingLongName
      pendingLongName = ''
    }

    if (resolvedPath === '') {
      continue
    }

    const rec = new TarEntryRecord()
    rec.isDirectory = typeFlag === '5' || resolvedPath.endsWith('/')
    rec.path = resolvedPath
    rec.mode = mode & 0o777
    rec.mtimeSec = mtime
    if (!rec.isDirectory) {
      const copy = new Uint8Array(payload.byteLength)
      copy.set(payload)
      rec.bytes = copy
    }
    out.push(rec)
  }

  return out
}

function matchesAnyExclude(path: string, excludeRegs: RegExp[]): boolean {
  const trimmed = path.endsWith('/') ? path.substring(0, path.length - 1) : path
  const baseIdx = trimmed.lastIndexOf('/')
  const baseName = baseIdx >= 0 ? trimmed.substring(baseIdx + 1) : trimmed
  for (let i = 0; i < excludeRegs.length; i++) {
    if (excludeRegs[i].test(trimmed) || excludeRegs[i].test(baseName)) {
      return true
    }
  }
  return false
}

function formatArchiveDate(mtimeSec: number): string {
  const ts = mtimeSec > 0 ? mtimeSec * 1000 : Date.now()
  const d = new Date(ts)
  const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`)
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

function joinArchiveRelPath(base: string, child: string): string {
  if (base === '' || base === '.') {
    return child
  }
  return base.endsWith('/') ? `${base}${child}` : `${base}/${child}`
}

function collectTarRecordsForTarget(
  targetArg: string,
  baseDir: string,
  vfs: TerminalVirtualFs,
  excludeRegs: RegExp[],
  out: TarEntryRecord[],
  verboseLines: string[],
  verbose: boolean
): void {
  let cleanRel = targetArg
  while (cleanRel.startsWith('./') && cleanRel.length > 2) {
    cleanRel = cleanRel.substring(2)
  }
  if (cleanRel.endsWith('/') && cleanRel.length > 1) {
    cleanRel = cleanRel.substring(0, cleanRel.length - 1)
  }

  const walkEntry = (fsPath: string, archivePath: string): void => {
    const st = vfs.stat(fsPath, baseDir)
    if (st === null) {
      throw new Error(`tar: ${fsPath}: 没有那个文件或目录`)
    }
    let memberName = archivePath.replace(/\\/g, '/')
    while (memberName.startsWith('/')) {
      memberName = memberName.substring(1)
    }
    if (memberName === '.') {
      memberName = ''
    }
    if (memberName !== '' && matchesAnyExclude(memberName, excludeRegs)) {
      return
    }
    if (st.isDirectory) {
      if (memberName !== '') {
        const rec = new TarEntryRecord()
        rec.path = `${memberName}/`
        rec.isDirectory = true
        rec.mode = st.mode || 0o755
        rec.mtimeSec = Math.floor((st.modifiedAt || Date.now()) / 1000)
        out.push(rec)
        if (verbose) {
          verboseLines.push(`${memberName}/`)
        }
      }
      const children = vfs.listDirectory(st.virtualPath, baseDir)
      for (let i = 0; i < children.length; i++) {
        const child = children[i]
        const childArchive = memberName === '' ? child.name : `${memberName}/${child.name}`
        walkEntry(child.virtualPath, childArchive)
      }
      return
    }

    const bytes = vfs.readBytes(st.virtualPath, baseDir)
    const rec = new TarEntryRecord()
    rec.path = memberName !== '' ? memberName : st.name
    rec.isDirectory = false
    rec.mode = st.mode || 0o644
    rec.mtimeSec = Math.floor((st.modifiedAt || Date.now()) / 1000)
    rec.bytes = bytes
    out.push(rec)
    if (verbose) {
      verboseLines.push(rec.path)
    }
  }

  const archiveRootName = cleanRel === '.' ? '' : cleanRel
  walkEntry(targetArg, archiveRootName)
}

export function executeTarCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  if (args.length === 0) {
    return new ShellCommandOutput(2, '', 'tar: 需要指定操作模式 (-c 创建 / -x 解压 / -t 列出)\n')
  }

  let mode: '' | 'c' | 'x' | 't' = ''
  let useGzip = false
  let verbose = false
  let toStdout = false
  let archiveFile = ''
  let changeDir = cwd
  let stripComponents = 0
  const excludePatterns: string[] = []
  const targets: string[] = []

  let idx = 0
  // Handle classic BSD/GNU un-dashed bundled flags in first argument, e.g. `tar czvf app.tar.gz src`
  if (args[0].length > 0 && !args[0].startsWith('-') && /^[cxtzvfCOp]+$/.test(args[0])) {
    const bundle = args[0]
    idx = 1
    for (let k = 0; k < bundle.length; k++) {
      const ch = bundle.charAt(k)
      if (ch === 'c' || ch === 'x' || ch === 't') mode = ch
      else if (ch === 'z') useGzip = true
      else if (ch === 'v') verbose = true
      else if (ch === 'O') toStdout = true
      else if (ch === 'f') {
        if (idx >= args.length) {
          return new ShellCommandOutput(2, '', 'tar: 选项 f 需要归档文件名参数\n')
        }
        archiveFile = args[idx++]
      } else if (ch === 'C') {
        if (idx >= args.length) {
          return new ShellCommandOutput(2, '', 'tar: 选项 C 需要目标目录参数\n')
        }
        changeDir = vfs.resolve(args[idx++], cwd).virtualPath
      }
    }
  }

  while (idx < args.length) {
    const arg = args[idx]
    if (arg === '--') {
      idx++
      while (idx < args.length) {
        targets.push(args[idx++])
      }
      break
    }
    if (arg === '--gzip' || arg === '--gunzip' || arg === '--ungzip') {
      useGzip = true
      idx++
      continue
    }
    if (arg === '--verbose') {
      verbose = true
      idx++
      continue
    }
    if (arg === '--create') {
      mode = 'c'
      idx++
      continue
    }
    if (arg === '--extract' || arg === '--get') {
      mode = 'x'
      idx++
      continue
    }
    if (arg === '--list') {
      mode = 't'
      idx++
      continue
    }
    if (arg === '--to-stdout') {
      toStdout = true
      idx++
      continue
    }
    if (arg.startsWith('--file=')) {
      archiveFile = arg.substring(7)
      idx++
      continue
    }
    if (arg === '--file') {
      if (idx + 1 >= args.length) return new ShellCommandOutput(2, '', 'tar: --file 需要参数\n')
      archiveFile = args[idx + 1]
      idx += 2
      continue
    }
    if (arg.startsWith('--directory=')) {
      changeDir = vfs.resolve(arg.substring(12), cwd).virtualPath
      idx++
      continue
    }
    if (arg === '--directory') {
      if (idx + 1 >= args.length) return new ShellCommandOutput(2, '', 'tar: --directory 需要参数\n')
      changeDir = vfs.resolve(args[idx + 1], cwd).virtualPath
      idx += 2
      continue
    }
    if (arg.startsWith('--strip-components=')) {
      stripComponents = Math.max(0, Number.parseInt(arg.substring(19), 10) || 0)
      idx++
      continue
    }
    if (arg === '--strip-components') {
      if (idx + 1 >= args.length) return new ShellCommandOutput(2, '', 'tar: --strip-components 需要数字参数\n')
      stripComponents = Math.max(0, Number.parseInt(args[idx + 1], 10) || 0)
      idx += 2
      continue
    }
    if (arg.startsWith('--exclude=')) {
      excludePatterns.push(arg.substring(10))
      idx++
      continue
    }
    if (arg === '--exclude') {
      if (idx + 1 >= args.length) return new ShellCommandOutput(2, '', 'tar: --exclude 需要模式参数\n')
      excludePatterns.push(args[idx + 1])
      idx += 2
      continue
    }
    if (arg.startsWith('-') && arg.length > 1) {
      let consumedNext = 0
      for (let k = 1; k < arg.length; k++) {
        const ch = arg.charAt(k)
        if (ch === 'c' || ch === 'x' || ch === 't') mode = ch
        else if (ch === 'z') useGzip = true
        else if (ch === 'v') verbose = true
        else if (ch === 'O') toStdout = true
        else if (ch === 'p' || ch === 'h' || ch === 'm') {
          // accepted no-op compatibility flags
        } else if (ch === 'f') {
          const rest = arg.substring(k + 1)
          if (rest !== '') {
            archiveFile = rest
            break
          }
          if (idx + 1 + consumedNext >= args.length) {
            return new ShellCommandOutput(2, '', 'tar: -f 需要归档文件名参数\n')
          }
          consumedNext++
          archiveFile = args[idx + consumedNext]
        } else if (ch === 'C') {
          const rest = arg.substring(k + 1)
          if (rest !== '') {
            changeDir = vfs.resolve(rest, cwd).virtualPath
            break
          }
          if (idx + 1 + consumedNext >= args.length) {
            return new ShellCommandOutput(2, '', 'tar: -C 需要目录参数\n')
          }
          consumedNext++
          changeDir = vfs.resolve(args[idx + consumedNext], cwd).virtualPath
        } else {
          return new ShellCommandOutput(2, '', `tar: 不支持的选项 '-${ch}'\n`)
        }
      }
      idx += 1 + consumedNext
      continue
    }
    targets.push(arg)
    idx++
  }

  if (mode === '') {
    return new ShellCommandOutput(2, '', 'tar: 必须指定 -c、-x 或 -t 操作之一\n')
  }

  const excludeRegs: RegExp[] = []
  for (let i = 0; i < excludePatterns.length; i++) {
    excludeRegs.push(globPatternToRegExp(excludePatterns[i]))
  }

  try {
    if (mode === 'c') {
      if (targets.length === 0) {
        return new ShellCommandOutput(2, '', 'tar: 拒绝创建空归档（请指定待打包文件或目录）\n')
      }
      const records: TarEntryRecord[] = []
      const verboseLines: string[] = []
      let currentBase = changeDir
      for (let i = 0; i < targets.length; i++) {
        collectTarRecordsForTarget(targets[i], currentBase, vfs, excludeRegs, records, verboseLines, verbose)
      }
      let rawTar = encodeTarArchive(records)
      if (useGzip || archiveFile.endsWith('.tar.gz') || archiveFile.endsWith('.tgz')) {
        rawTar = compressGzipBytes(rawTar, 6)
      }
      if (archiveFile === '' || archiveFile === '-') {
        const listNotice = verbose && verboseLines.length > 0 ? `${verboseLines.join('\n')}\n` : ''
        return new ShellCommandOutput(0, bytesToLatin1Pipe(rawTar), listNotice)
      }
      vfs.writeBytes(archiveFile, cwd, rawTar)
      const stdout = verbose && verboseLines.length > 0 ? `${verboseLines.join('\n')}\n` : ''
      return new ShellCommandOutput(0, stdout, '')
    }

    // Mode 't' or 'x'
    let archiveBytes: Uint8Array
    if (archiveFile === '' || archiveFile === '-') {
      archiveBytes = latin1PipeToBytes(stdinData)
    } else {
      archiveBytes = vfs.readBytes(archiveFile, cwd)
    }

    if (useGzip || isGzipBuffer(archiveBytes)) {
      archiveBytes = decompressGzipBytes(archiveBytes)
    }

    const entries = decodeTarArchive(archiveBytes)
    const filterSet = targets
    const matchesTargetFilter = (cleanPath: string): boolean => {
      if (filterSet.length === 0) return true
      const noSlash = cleanPath.endsWith('/') ? cleanPath.substring(0, cleanPath.length - 1) : cleanPath
      for (let i = 0; i < filterSet.length; i++) {
        let f = filterSet[i].replace(/\\/g, '/')
        while (f.startsWith('./')) f = f.substring(2)
        if (f.endsWith('/')) f = f.substring(0, f.length - 1)
        if (noSlash === f || noSlash.startsWith(`${f}/`)) {
          return true
        }
      }
      return false
    }

    if (mode === 't') {
      const lines: string[] = []
      for (let i = 0; i < entries.length; i++) {
        const rec = entries[i]
        const clean = sanitizeArchiveMemberPath(rec.path, stripComponents)
        if (clean === '' || matchesAnyExclude(clean, excludeRegs) || !matchesTargetFilter(clean)) {
          continue
        }
        if (verbose) {
          const perm = formatPosixMode(rec.mode, rec.isDirectory)
          const sizeCol = `${rec.isDirectory ? 0 : rec.bytes.byteLength}`.padStart(8, ' ')
          lines.push(`${perm} sandbox/sandbox ${sizeCol} ${formatArchiveDate(rec.mtimeSec)} ${clean}`)
        } else {
          lines.push(clean)
        }
      }
      return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
    }

    // Mode 'x'
    if (!toStdout && !vfs.exists(changeDir, cwd)) {
      vfs.mkdir(changeDir, cwd, true)
    }
    const outChunks: string[] = []
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: false })

    for (let i = 0; i < entries.length; i++) {
      const rec = entries[i]
      const clean = sanitizeArchiveMemberPath(rec.path, stripComponents)
      if (clean === '' || matchesAnyExclude(clean, excludeRegs) || !matchesTargetFilter(clean)) {
        continue
      }
      if (toStdout) {
        if (!rec.isDirectory) {
          outChunks.push(decoder.decodeToString(rec.bytes))
        }
        continue
      }
      const destPath = joinArchiveRelPath(changeDir, clean.endsWith('/') ? clean.substring(0, clean.length - 1) : clean)
      if (rec.isDirectory) {
        vfs.mkdir(destPath, cwd, true)
      } else {
        const slash = destPath.lastIndexOf('/')
        if (slash > 0) {
          vfs.mkdir(destPath.substring(0, slash), cwd, true)
        }
        vfs.writeBytes(destPath, cwd, rec.bytes)
        if ((rec.mode & 0o111) !== 0) {
          vfs.chmod(destPath, cwd, rec.mode.toString(8), false)
        }
      }
      if (verbose) {
        outChunks.push(`${clean}\n`)
      }
    }

    return new ShellCommandOutput(0, outChunks.join(''), '')
  } catch (e) {
    return new ShellCommandOutput(2, '', `tar: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeGzipCommand(
  cmdName: string,
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let decompress = cmdName === 'gunzip' || cmdName === 'zcat'
  let toStdout = cmdName === 'zcat'
  let keepOriginal = cmdName === 'zcat'
  let force = false
  let listInfo = false
  let testOnly = false
  let recursive = false
  let quiet = false
  let level = 6
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '--') {
      i++
      while (i < args.length) files.push(args[i++])
      break
    }
    if (a === '--decompress' || a === '--uncompress') decompress = true
    else if (a === '--stdout' || a === '--to-stdout') toStdout = true
    else if (a === '--keep') keepOriginal = true
    else if (a === '--force') force = true
    else if (a === '--list') listInfo = true
    else if (a === '--test') testOnly = true
    else if (a === '--recursive') recursive = true
    else if (a === '--quiet') quiet = true
    else if (a === '--fast') level = 1
    else if (a === '--best') level = 9
    else if (a.startsWith('-') && a.length > 1) {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'd') decompress = true
        else if (ch === 'c') toStdout = true
        else if (ch === 'k') keepOriginal = true
        else if (ch === 'f') force = true
        else if (ch === 'l') listInfo = true
        else if (ch === 't') testOnly = true
        else if (ch === 'r') recursive = true
        else if (ch === 'q' || ch === 'v' || ch === 'n' || ch === 'N') {
          if (ch === 'q') quiet = true
        } else if (ch >= '1' && ch <= '9') {
          level = Number.parseInt(ch, 10)
        } else {
          return new ShellCommandOutput(1, '', `${cmdName}: 无效选项 '-${ch}'\n`)
        }
      }
    } else {
      files.push(a)
    }
    i++
  }

  const expandRecursiveTargets = (inputs: string[]): string[] => {
    const out: string[] = []
    const walk = (p: string): void => {
      if (p === '-') {
        out.push(p)
        return
      }
      if (vfs.isDirectory(p, cwd)) {
        if (!recursive) {
          throw new Error(`${p} 是目录（请加 -r 递归处理）`)
        }
        const children = vfs.listDirectory(p, cwd)
        for (let c = 0; c < children.length; c++) {
          walk(children[c].virtualPath)
        }
      } else {
        out.push(p)
      }
    }
    for (let k = 0; k < inputs.length; k++) {
      walk(inputs[k])
    }
    return out
  }

  try {
    if (files.length === 0 || (files.length === 1 && files[0] === '-')) {
      const srcBytes = latin1PipeToBytes(stdinData)
      if (testOnly) {
        decompressGzipBytes(srcBytes)
        return new ShellCommandOutput(0, '', '')
      }
      if (decompress) {
        const inflated = decompressGzipBytes(srcBytes)
        return new ShellCommandOutput(0, bytesToLatin1Pipe(inflated), '')
      }
      const deflated = compressGzipBytes(srcBytes, level)
      return new ShellCommandOutput(0, bytesToLatin1Pipe(deflated), '')
    }

    const expanded = expandRecursiveTargets(files)
    if (listInfo) {
      const lines: string[] = []
      if (!quiet) {
        lines.push('         compressed        uncompressed  ratio uncompressed_name')
      }
      for (let f = 0; f < expanded.length; f++) {
        const p = expanded[f]
        const raw = vfs.readBytes(p, cwd)
        const uncomp = decompressGzipBytes(raw)
        const ratio = uncomp.byteLength > 0
          ? `${(((uncomp.byteLength - raw.byteLength) / uncomp.byteLength) * 100).toFixed(1)}%`
          : '0.0%'
        const strippedName = p.endsWith('.gz') ? p.substring(0, p.length - 3) : p
        lines.push(
          `${`${raw.byteLength}`.padStart(19, ' ')} ${`${uncomp.byteLength}`.padStart(19, ' ')} ${ratio.padStart(6, ' ')} ${strippedName}`
        )
      }
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    }

    const stdoutChunks: string[] = []
    for (let f = 0; f < expanded.length; f++) {
      const p = expanded[f]
      if (p === '-') {
        const src = latin1PipeToBytes(stdinData)
        const res = decompress ? decompressGzipBytes(src) : compressGzipBytes(src, level)
        stdoutChunks.push(bytesToLatin1Pipe(res))
        continue
      }
      const raw = vfs.readBytes(p, cwd)
      if (testOnly) {
        decompressGzipBytes(raw)
        continue
      }
      if (decompress) {
        let targetPath = p
        if (p.endsWith('.gz')) targetPath = p.substring(0, p.length - 3)
        else if (p.endsWith('.tgz')) targetPath = `${p.substring(0, p.length - 4)}.tar`
        else if (!toStdout && !force) {
          return new ShellCommandOutput(1, '', `${cmdName}: ${p}: 未知后缀，已跳过\n`)
        }
        const inflated = decompressGzipBytes(raw)
        if (toStdout) {
          stdoutChunks.push(bytesToLatin1Pipe(inflated))
        } else {
          if (!force && vfs.exists(targetPath, cwd)) {
            return new ShellCommandOutput(1, '', `${cmdName}: ${targetPath} 已存在（可加 -f 覆盖）\n`)
          }
          vfs.writeBytes(targetPath, cwd, inflated)
          if (!keepOriginal && targetPath !== p) {
            vfs.remove(p, cwd, false, true)
          }
        }
      } else {
        if (p.endsWith('.gz') && !toStdout && !force) {
          continue
        }
        const deflated = compressGzipBytes(raw, level)
        if (toStdout) {
          stdoutChunks.push(bytesToLatin1Pipe(deflated))
        } else {
          const targetPath = `${p}.gz`
          if (!force && vfs.exists(targetPath, cwd)) {
            return new ShellCommandOutput(1, '', `${cmdName}: ${targetPath} 已存在（可加 -f 覆盖）\n`)
          }
          vfs.writeBytes(targetPath, cwd, deflated)
          if (!keepOriginal) {
            vfs.remove(p, cwd, false, true)
          }
        }
      }
    }

    return new ShellCommandOutput(0, stdoutChunks.join(''), '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `${cmdName}: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeZipCommand(
  args: string[],
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let recursive = false
  let quiet = false
  let junkPaths = false
  let level = 6
  const excludePatterns: string[] = []
  const positional: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '--') {
      i++
      while (i < args.length) positional.push(args[i++])
      break
    }
    if (a === '-x' || a === '--exclude') {
      i++
      while (i < args.length && !args[i].startsWith('-')) {
        excludePatterns.push(args[i++])
      }
      continue
    }
    if (a.startsWith('-') && a.length > 1) {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'r') recursive = true
        else if (ch === 'q') quiet = true
        else if (ch === 'j') junkPaths = true
        else if (ch >= '0' && ch <= '9') level = Number.parseInt(ch, 10)
        else if (ch === 'v' || ch === 'u' || ch === 'FS') {
          // compatibility no-op
        } else {
          return new ShellCommandOutput(2, '', `zip: 不支持的选项 '-${ch}'\n`)
        }
      }
      i++
      continue
    }
    positional.push(a)
    i++
  }

  if (positional.length < 2) {
    return new ShellCommandOutput(2, '', '用法: zip [-rqj0-9] <archive.zip> <file1> [file2 ...]\n')
  }

  let zipPath = positional[0]
  if (!zipPath.endsWith('.zip') && !vfs.exists(zipPath, cwd)) {
    zipPath = `${zipPath}.zip`
  }
  const inputs = positional.slice(1)
  const excludeRegs: RegExp[] = []
  for (let e = 0; e < excludePatterns.length; e++) {
    excludeRegs.push(globPatternToRegExp(excludePatterns[e]))
  }

  try {
    const entryMap = new Map<string, ZipArchiveEntry>()
    // Merge into existing zip archive if present
    if (vfs.isFile(zipPath, cwd)) {
      const existing = unpackZipEntries(vfs.readBytes(zipPath, cwd))
      for (let k = 0; k < existing.length; k++) {
        entryMap.set(existing[k].path, existing[k])
      }
    }

    const logLines: string[] = []
    const addTarget = (targetRaw: string, relLabel: string): void => {
      const st = vfs.stat(targetRaw, cwd)
      if (st === null) {
        throw new Error(`找不到路径 '${targetRaw}'`)
      }
      let cleanLabel = relLabel.replace(/\\/g, '/')
      while (cleanLabel.startsWith('./')) cleanLabel = cleanLabel.substring(2)
      while (cleanLabel.startsWith('/')) cleanLabel = cleanLabel.substring(1)
      if (cleanLabel !== '' && matchesAnyExclude(cleanLabel, excludeRegs)) {
        return
      }
      if (st.isDirectory) {
        if (!recursive) {
          if (!quiet) {
            logLines.push(`  adding: ${cleanLabel}/ (stored 0%)`)
          }
          return
        }
        const children: VirtualFileEntry[] = vfs.listDirectory(st.virtualPath, cwd)
        for (let c = 0; c < children.length; c++) {
          const child = children[c]
          const nextLabel = cleanLabel === '' || cleanLabel === '.' ? child.name : `${cleanLabel}/${child.name}`
          addTarget(child.virtualPath, nextLabel)
        }
        return
      }
      let memberPath = cleanLabel !== '' ? cleanLabel : st.name
      if (junkPaths) {
        const slash = memberPath.lastIndexOf('/')
        if (slash >= 0) memberPath = memberPath.substring(slash + 1)
      }
      const bytes = vfs.readBytes(st.virtualPath, cwd)
      entryMap.set(memberPath, new ZipArchiveEntry(memberPath, bytes, bytes.byteLength))
      if (!quiet) {
        logLines.push(`  adding: ${memberPath} (deflated)`)
      }
    }

    for (let t = 0; t < inputs.length; t++) {
      addTarget(inputs[t], inputs[t])
    }

    const allEntries: ZipArchiveEntry[] = []
    entryMap.forEach((val: ZipArchiveEntry) => allEntries.push(val))
    const packed = packZipEntries(allEntries, level)
    vfs.writeBytes(zipPath, cwd, packed)
    return new ShellCommandOutput(0, !quiet && logLines.length > 0 ? `${logLines.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `zip: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeUnzipCommand(
  args: string[],
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let listOnly = false
  let testOnly = false
  let quiet = false
  let overwrite = true
  let neverOverwrite = false
  let pipeToStdout = false
  let junkPaths = false
  let destDir = cwd
  const excludePatterns: string[] = []
  const positional: string[] = []

  let i = 0
  let readingExcludes = false
  while (i < args.length) {
    const a = args[i]
    if (a === '-x') {
      readingExcludes = true
      i++
      continue
    }
    if (a === '-d') {
      readingExcludes = false
      if (i + 1 >= args.length) {
        return new ShellCommandOutput(2, '', 'unzip: -d 需要目标目录参数\n')
      }
      destDir = vfs.resolve(args[i + 1], cwd).virtualPath
      i += 2
      continue
    }
    if (readingExcludes && !a.startsWith('-')) {
      excludePatterns.push(a)
      i++
      continue
    }
    if (a.startsWith('-') && a.length > 1) {
      readingExcludes = false
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'l' || ch === 'v') listOnly = true
        else if (ch === 't') testOnly = true
        else if (ch === 'q') quiet = true
        else if (ch === 'o') {
          overwrite = true
          neverOverwrite = false
        } else if (ch === 'n') {
          neverOverwrite = true
          overwrite = false
        } else if (ch === 'p') pipeToStdout = true
        else if (ch === 'j') junkPaths = true
        else {
          return new ShellCommandOutput(2, '', `unzip: 不支持的选项 '-${ch}'\n`)
        }
      }
      i++
      continue
    }
    positional.push(a)
    i++
  }

  if (positional.length === 0) {
    return new ShellCommandOutput(2, '', '用法: unzip [-ltqonpj] <archive.zip> [members...] [-d dir] [-x excludes...]\n')
  }

  let zipPath = positional[0]
  if (!vfs.exists(zipPath, cwd) && vfs.exists(`${zipPath}.zip`, cwd)) {
    zipPath = `${zipPath}.zip`
  }
  const includePatterns = positional.slice(1)
  const includeRegs: RegExp[] = []
  for (let p = 0; p < includePatterns.length; p++) {
    includeRegs.push(globPatternToRegExp(includePatterns[p]))
  }
  const excludeRegs: RegExp[] = []
  for (let e = 0; e < excludePatterns.length; e++) {
    excludeRegs.push(globPatternToRegExp(excludePatterns[e]))
  }

  try {
    const rawZip = vfs.readBytes(zipPath, cwd)
    const entries = unpackZipEntries(rawZip)

    const shouldProcess = (cleanPath: string): boolean => {
      if (matchesAnyExclude(cleanPath, excludeRegs)) {
        return false
      }
      if (includeRegs.length === 0) {
        return true
      }
      const noSlash = cleanPath.endsWith('/') ? cleanPath.substring(0, cleanPath.length - 1) : cleanPath
      for (let r = 0; r < includeRegs.length; r++) {
        if (includeRegs[r].test(noSlash) || includeRegs[r].test(cleanPath)) {
          return true
        }
      }
      return false
    }

    if (listOnly) {
      const lines: string[] = []
      lines.push(`Archive:  ${zipPath}`)
      lines.push('  Length      Name')
      lines.push('---------    ----')
      let totalSize = 0
      let totalCount = 0
      for (let k = 0; k < entries.length; k++) {
        const clean = sanitizeArchiveMemberPath(entries[k].path, 0)
        if (clean === '' || !shouldProcess(clean)) continue
        const sz = entries[k].bytes.byteLength
        totalSize += sz
        totalCount++
        lines.push(`${`${sz}`.padStart(9, ' ')}    ${clean}`)
      }
      lines.push('---------    -------')
      lines.push(`${`${totalSize}`.padStart(9, ' ')}    ${totalCount} file${totalCount === 1 ? '' : 's'}`)
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    }

    if (testOnly) {
      const lines: string[] = []
      if (!quiet) lines.push(`Archive:  ${zipPath}`)
      for (let k = 0; k < entries.length; k++) {
        const clean = sanitizeArchiveMemberPath(entries[k].path, 0)
        if (clean === '' || !shouldProcess(clean)) continue
        if (!quiet) lines.push(`    testing: ${clean.padEnd(28, ' ')} OK`)
      }
      if (!quiet) lines.push(`No errors detected in compressed data of ${zipPath}.`)
      return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
    }

    if (pipeToStdout) {
      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: false })
      const chunks: string[] = []
      for (let k = 0; k < entries.length; k++) {
        const clean = sanitizeArchiveMemberPath(entries[k].path, 0)
        if (clean === '' || clean.endsWith('/') || !shouldProcess(clean)) continue
        chunks.push(decoder.decodeToString(entries[k].bytes))
      }
      return new ShellCommandOutput(0, chunks.join(''), '')
    }

    if (!vfs.exists(destDir, cwd)) {
      vfs.mkdir(destDir, cwd, true)
    }

    const logLines: string[] = []
    if (!quiet) logLines.push(`Archive:  ${zipPath}`)

    for (let k = 0; k < entries.length; k++) {
      let clean = sanitizeArchiveMemberPath(entries[k].path, 0)
      if (clean === '' || !shouldProcess(clean)) continue
      const isDir = clean.endsWith('/')
      if (isDir) {
        if (!junkPaths) {
          const dirTarget = joinArchiveRelPath(destDir, clean.substring(0, clean.length - 1))
          vfs.mkdir(dirTarget, cwd, true)
        }
        continue
      }
      if (junkPaths) {
        const slash = clean.lastIndexOf('/')
        if (slash >= 0) clean = clean.substring(slash + 1)
      }
      const fileTarget = joinArchiveRelPath(destDir, clean)
      if (neverOverwrite && vfs.exists(fileTarget, cwd)) {
        continue
      }
      if (!overwrite && vfs.exists(fileTarget, cwd)) {
        continue
      }
      const slash = fileTarget.lastIndexOf('/')
      if (slash > 0) {
        vfs.mkdir(fileTarget.substring(0, slash), cwd, true)
      }
      vfs.writeBytes(fileTarget, cwd, entries[k].bytes)
      if (!quiet) {
        logLines.push(`  inflating: ${clean}`)
      }
    }

    return new ShellCommandOutput(0, !quiet && logLines.length > 0 ? `${logLines.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `unzip: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}
