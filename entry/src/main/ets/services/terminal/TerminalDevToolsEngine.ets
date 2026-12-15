import { util } from '@kit.ArkTS'
import { bytesToLatin1Pipe, latin1PipeToBytes } from './TerminalArchiveEngine'
import { PosixShellState, ShellCommandOutput } from './PosixShellEngine'
import {
  formatPosixMode,
  SUPPORTED_VIRTUAL_BINARIES,
  TerminalVirtualFs,
  VIRTUAL_ATTACHMENTS_ROOT,
  VIRTUAL_OUTPUT_ROOT,
  VIRTUAL_TMP_ROOT,
  VIRTUAL_WORKSPACE_ROOT
} from './TerminalVirtualFs'

const BOOT_EPOCH_MS: number = Date.now()
let mktempSeq: number = 1000

export type SubcommandInvoker = (argv: string[], stdinText: string) => Promise<ShellCommandOutput>

// ============================================================================
// 1. Cryptographic Hashes (MD5, SHA-1, SHA-256, SHA-512) & POSIX CRC-32
// ============================================================================

function rotl32(x: number, n: number): number {
  return ((x << n) | (x >>> (32 - n))) >>> 0
}

function rotr32(x: number, n: number): number {
  return ((x >>> n) | (x << (32 - n))) >>> 0
}

function add32(a: number, b: number): number {
  return ((a >>> 0) + (b >>> 0)) >>> 0
}

function toHexByte(b: number): string {
  const h = (b & 0xFF).toString(16)
  return h.length === 1 ? `0${h}` : h
}

function word32ToHexLE(w: number): string {
  return toHexByte(w & 0xFF) +
    toHexByte((w >>> 8) & 0xFF) +
    toHexByte((w >>> 16) & 0xFF) +
    toHexByte((w >>> 24) & 0xFF)
}

function word32ToHexBE(w: number): string {
  return toHexByte((w >>> 24) & 0xFF) +
    toHexByte((w >>> 16) & 0xFF) +
    toHexByte((w >>> 8) & 0xFF) +
    toHexByte(w & 0xFF)
}

const MD5_S: number[] = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
]

const MD5_K: number[] = [
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
]

export function computeMd5Hex(input: Uint8Array): string {
  const bitLen = input.byteLength * 8
  const padLen = ((56 - ((input.byteLength + 1) % 64)) + 64) % 64
  const totalLen = input.byteLength + 1 + padLen + 8
  const msg = new Uint8Array(totalLen)
  msg.set(input, 0)
  msg[input.byteLength] = 0x80
  const lowBits = bitLen >>> 0
  const highBits = Math.floor(bitLen / 0x100000000) >>> 0
  const lenOff = totalLen - 8
  msg[lenOff] = lowBits & 0xFF
  msg[lenOff + 1] = (lowBits >>> 8) & 0xFF
  msg[lenOff + 2] = (lowBits >>> 16) & 0xFF
  msg[lenOff + 3] = (lowBits >>> 24) & 0xFF
  msg[lenOff + 4] = highBits & 0xFF
  msg[lenOff + 5] = (highBits >>> 8) & 0xFF
  msg[lenOff + 6] = (highBits >>> 16) & 0xFF
  msg[lenOff + 7] = (highBits >>> 24) & 0xFF

  let a0 = 0x67452301
  let b0 = 0xefcdab89
  let c0 = 0x98badcfe
  let d0 = 0x10325476
  const m = new Uint32Array(16)

  for (let off = 0; off < totalLen; off += 64) {
    for (let j = 0; j < 16; j++) {
      const p = off + j * 4
      m[j] = (msg[p] | (msg[p + 1] << 8) | (msg[p + 2] << 16) | (msg[p + 3] << 24)) >>> 0
    }
    let a = a0
    let b = b0
    let c = c0
    let d = d0
    for (let i = 0; i < 64; i++) {
      let f = 0
      let g = 0
      if (i < 16) {
        f = ((b & c) | ((~b) & d)) >>> 0
        g = i
      } else if (i < 32) {
        f = ((d & b) | ((~d) & c)) >>> 0
        g = (5 * i + 1) % 16
      } else if (i < 48) {
        f = (b ^ c ^ d) >>> 0
        g = (3 * i + 5) % 16
      } else {
        f = (c ^ (b | (~d))) >>> 0
        g = (7 * i) % 16
      }
      const tmp = d
      d = c
      c = b
      const sum = add32(add32(a, f), add32(MD5_K[i], m[g]))
      b = add32(b, rotl32(sum, MD5_S[i]))
      a = tmp
    }
    a0 = add32(a0, a)
    b0 = add32(b0, b)
    c0 = add32(c0, c)
    d0 = add32(d0, d)
  }

  return word32ToHexLE(a0) + word32ToHexLE(b0) + word32ToHexLE(c0) + word32ToHexLE(d0)
}

export function computeSha1Hex(input: Uint8Array): string {
  const bitLen = input.byteLength * 8
  const padLen = ((56 - ((input.byteLength + 1) % 64)) + 64) % 64
  const totalLen = input.byteLength + 1 + padLen + 8
  const msg = new Uint8Array(totalLen)
  msg.set(input, 0)
  msg[input.byteLength] = 0x80
  const lowBits = bitLen >>> 0
  const highBits = Math.floor(bitLen / 0x100000000) >>> 0
  const lenOff = totalLen - 8
  msg[lenOff] = (highBits >>> 24) & 0xFF
  msg[lenOff + 1] = (highBits >>> 16) & 0xFF
  msg[lenOff + 2] = (highBits >>> 8) & 0xFF
  msg[lenOff + 3] = highBits & 0xFF
  msg[lenOff + 4] = (lowBits >>> 24) & 0xFF
  msg[lenOff + 5] = (lowBits >>> 16) & 0xFF
  msg[lenOff + 6] = (lowBits >>> 8) & 0xFF
  msg[lenOff + 7] = lowBits & 0xFF

  let h0 = 0x67452301
  let h1 = 0xefcdab89
  let h2 = 0x98badcfe
  let h3 = 0x10325476
  let h4 = 0xc3d2e1f0
  const w = new Uint32Array(80)

  for (let off = 0; off < totalLen; off += 64) {
    for (let j = 0; j < 16; j++) {
      const p = off + j * 4
      w[j] = ((msg[p] << 24) | (msg[p + 1] << 16) | (msg[p + 2] << 8) | msg[p + 3]) >>> 0
    }
    for (let j = 16; j < 80; j++) {
      w[j] = rotl32(w[j - 3] ^ w[j - 8] ^ w[j - 14] ^ w[j - 16], 1)
    }
    let a = h0
    let b = h1
    let c = h2
    let d = h3
    let e = h4
    for (let j = 0; j < 80; j++) {
      let f = 0
      let k = 0
      if (j < 20) {
        f = ((b & c) | ((~b) & d)) >>> 0
        k = 0x5a827999
      } else if (j < 40) {
        f = (b ^ c ^ d) >>> 0
        k = 0x6ed9eba1
      } else if (j < 60) {
        f = ((b & c) | (b & d) | (c & d)) >>> 0
        k = 0x8f1bbcdc
      } else {
        f = (b ^ c ^ d) >>> 0
        k = 0xca62c1d6
      }
      const temp = add32(add32(rotl32(a, 5), f), add32(e, add32(k, w[j])))
      e = d
      d = c
      c = rotl32(b, 30)
      b = a
      a = temp
    }
    h0 = add32(h0, a)
    h1 = add32(h1, b)
    h2 = add32(h2, c)
    h3 = add32(h3, d)
    h4 = add32(h4, e)
  }

  return word32ToHexBE(h0) + word32ToHexBE(h1) + word32ToHexBE(h2) + word32ToHexBE(h3) + word32ToHexBE(h4)
}

const SHA256_K: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
]

export function computeSha256Hex(input: Uint8Array): string {
  const bitLen = input.byteLength * 8
  const padLen = ((56 - ((input.byteLength + 1) % 64)) + 64) % 64
  const totalLen = input.byteLength + 1 + padLen + 8
  const msg = new Uint8Array(totalLen)
  msg.set(input, 0)
  msg[input.byteLength] = 0x80
  const lowBits = bitLen >>> 0
  const highBits = Math.floor(bitLen / 0x100000000) >>> 0
  const lenOff = totalLen - 8
  msg[lenOff] = (highBits >>> 24) & 0xFF
  msg[lenOff + 1] = (highBits >>> 16) & 0xFF
  msg[lenOff + 2] = (highBits >>> 8) & 0xFF
  msg[lenOff + 3] = highBits & 0xFF
  msg[lenOff + 4] = (lowBits >>> 24) & 0xFF
  msg[lenOff + 5] = (lowBits >>> 16) & 0xFF
  msg[lenOff + 6] = (lowBits >>> 8) & 0xFF
  msg[lenOff + 7] = lowBits & 0xFF

  let h0 = 0x6a09e667
  let h1 = 0xbb67ae85
  let h2 = 0x3c6ef372
  let h3 = 0xa54ff53a
  let h4 = 0x510e527f
  let h5 = 0x9b05688c
  let h6 = 0x1f83d9ab
  let h7 = 0x5be0cd19
  const w = new Uint32Array(64)

  for (let off = 0; off < totalLen; off += 64) {
    for (let j = 0; j < 16; j++) {
      const p = off + j * 4
      w[j] = ((msg[p] << 24) | (msg[p + 1] << 16) | (msg[p + 2] << 8) | msg[p + 3]) >>> 0
    }
    for (let j = 16; j < 64; j++) {
      const s0 = (rotr32(w[j - 15], 7) ^ rotr32(w[j - 15], 18) ^ (w[j - 15] >>> 3)) >>> 0
      const s1 = (rotr32(w[j - 2], 17) ^ rotr32(w[j - 2], 19) ^ (w[j - 2] >>> 10)) >>> 0
      w[j] = add32(add32(w[j - 16], s0), add32(w[j - 7], s1))
    }

    let a = h0
    let b = h1
    let c = h2
    let d = h3
    let e = h4
    let f = h5
    let g = h6
    let h = h7

    for (let j = 0; j < 64; j++) {
      const S1 = (rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)) >>> 0
      const ch = ((e & f) ^ ((~e) & g)) >>> 0
      const temp1 = add32(add32(h, S1), add32(ch, add32(SHA256_K[j], w[j])))
      const S0 = (rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)) >>> 0
      const maj = ((a & b) ^ (a & c) ^ (b & c)) >>> 0
      const temp2 = add32(S0, maj)

      h = g
      g = f
      f = e
      e = add32(d, temp1)
      d = c
      c = b
      b = a
      a = add32(temp1, temp2)
    }

    h0 = add32(h0, a)
    h1 = add32(h1, b)
    h2 = add32(h2, c)
    h3 = add32(h3, d)
    h4 = add32(h4, e)
    h5 = add32(h5, f)
    h6 = add32(h6, g)
    h7 = add32(h7, h)
  }

  return word32ToHexBE(h0) + word32ToHexBE(h1) + word32ToHexBE(h2) + word32ToHexBE(h3) +
    word32ToHexBE(h4) + word32ToHexBE(h5) + word32ToHexBE(h6) + word32ToHexBE(h7)
}

const MASK64: bigint = 0xFFFFFFFFFFFFFFFFn

function rotr64(x: bigint, n: bigint): bigint {
  return ((x >> n) | ((x << (64n - n)) & MASK64)) & MASK64
}

const SHA512_K: bigint[] = [
  0x428a2f98d728ae22n, 0x7137449123ef65cdn, 0xb5c0fbcfec4d3b2fn, 0xe9b5dba58189dbbcn,
  0x3956c25bf348b538n, 0x59f111f1b605d019n, 0x923f82a4af194f9bn, 0xab1c5ed5da6d8118n,
  0xd807aa98a3030242n, 0x12835b0145706fben, 0x243185be4ee4b28cn, 0x550c7dc3d5ffb4e2n,
  0x72be5d74f27b896fn, 0x80deb1fe3b1696b1n, 0x9bdc06a725c71235n, 0xc19bf174cf692694n,
  0xe49b69c19ef14ad2n, 0xefbe4786384f25e3n, 0x0fc19dc68b8cd5b5n, 0x240ca1cc77ac9c65n,
  0x2de92c6f592b0275n, 0x4a7484aa6ea6e483n, 0x5cb0a9dcbd41fbd4n, 0x76f988da831153b5n,
  0x983e5152ee66dfabn, 0xa831c66d2db43210n, 0xb00327c898fb213fn, 0xbf597fc7beef0ee4n,
  0xc6e00bf33da88fc2n, 0xd5a79147930aa725n, 0x06ca6351e003826fn, 0x142929670a0e6e70n,
  0x27b70a8546d22ffcn, 0x2e1b21385c26c926n, 0x4d2c6dfc5ac42aedn, 0x53380d139d95b3dfn,
  0x650a73548baf63den, 0x766a0abb3c77b2a8n, 0x81c2c92e47edaee6n, 0x92722c851482353bn,
  0xa2bfe8a14cf10364n, 0xa81a664bbc423001n, 0xc24b8b70d0f89791n, 0xc76c51a30654be30n,
  0xd192e819d6ef5218n, 0xd69906245565a910n, 0xf40e35855771202an, 0x106aa07032bbd1b8n,
  0x19a4c116b8d2d0c8n, 0x1e376c085141ab53n, 0x2748774cdf8eeb99n, 0x34b0bcb5e19b48a8n,
  0x391c0cb3c5c95a63n, 0x4ed8aa4ae3418acbn, 0x5b9cca4f7763e373n, 0x682e6ff3d6b2b8a3n,
  0x748f82ee5defb2fcn, 0x78a5636f43172f60n, 0x84c87814a1f0ab72n, 0x8cc702081a6439ecn,
  0x90befffa23631e28n, 0xa4506cebde82bde9n, 0xbef9a3f7b2c67915n, 0xc67178f2e372532bn,
  0xca273eceea26619cn, 0xd186b8c721c0c207n, 0xeada7dd6cde0eb1en, 0xf57d4f7fee6ed178n,
  0x06f067aa72176fban, 0x0a637dc5a2c898a6n, 0x113f9804bef90daen, 0x1b710b35131c471bn,
  0x28db77f523047d84n, 0x32caab7b40c72493n, 0x3c9ebe0a15c9bebcn, 0x431d67c49c100d4cn,
  0x4cc5d4becb3e42b6n, 0x597f299cfc657e2an, 0x5fcb6fab3ad6faecn, 0x6c44198c4a475817n
]

export function computeSha512Hex(input: Uint8Array): string {
  const bitLen = BigInt(input.byteLength) * 8n
  const padLen = ((112 - ((input.byteLength + 1) % 128)) + 128) % 128
  const totalLen = input.byteLength + 1 + padLen + 16
  const msg = new Uint8Array(totalLen)
  msg.set(input, 0)
  msg[input.byteLength] = 0x80
  let rem = bitLen
  for (let b = 15; b >= 0; b--) {
    msg[totalLen - 16 + b] = Number(rem & 0xFFn)
    rem >>= 8n
  }

  let h0 = 0x6a09e667f3bcc908n
  let h1 = 0xbb67ae8584caa73bn
  let h2 = 0x3c6ef372fe94f82bn
  let h3 = 0xa54ff53a5f1d36f1n
  let h4 = 0x510e527fade682d1n
  let h5 = 0x9b05688c2b3e6c1fn
  let h6 = 0x1f83d9abfb41bd6bn
  let h7 = 0x5be0cd19137e2179n
  const w: bigint[] = new Array<bigint>(80).fill(0n)

  for (let off = 0; off < totalLen; off += 128) {
    for (let j = 0; j < 16; j++) {
      let word = 0n
      const base = off + j * 8
      for (let b = 0; b < 8; b++) {
        word = (word << 8n) | BigInt(msg[base + b])
      }
      w[j] = word
    }
    for (let j = 16; j < 80; j++) {
      const s0 = rotr64(w[j - 15], 1n) ^ rotr64(w[j - 15], 8n) ^ (w[j - 15] >> 7n)
      const s1 = rotr64(w[j - 2], 19n) ^ rotr64(w[j - 2], 61n) ^ (w[j - 2] >> 6n)
      w[j] = (w[j - 16] + s0 + w[j - 7] + s1) & MASK64
    }

    let a = h0
    let b = h1
    let c = h2
    let d = h3
    let e = h4
    let f = h5
    let g = h6
    let h = h7

    for (let j = 0; j < 80; j++) {
      const S1 = rotr64(e, 14n) ^ rotr64(e, 18n) ^ rotr64(e, 41n)
      const ch = (e & f) ^ ((~e & MASK64) & g)
      const temp1 = (h + S1 + ch + SHA512_K[j] + w[j]) & MASK64
      const S0 = rotr64(a, 28n) ^ rotr64(a, 34n) ^ rotr64(a, 39n)
      const maj = (a & b) ^ (a & c) ^ (b & c)
      const temp2 = (S0 + maj) & MASK64

      h = g
      g = f
      f = e
      e = (d + temp1) & MASK64
      d = c
      c = b
      b = a
      a = (temp1 + temp2) & MASK64
    }

    h0 = (h0 + a) & MASK64
    h1 = (h1 + b) & MASK64
    h2 = (h2 + c) & MASK64
    h3 = (h3 + d) & MASK64
    h4 = (h4 + e) & MASK64
    h5 = (h5 + f) & MASK64
    h6 = (h6 + g) & MASK64
    h7 = (h7 + h) & MASK64
  }

  const fmt64 = (v: bigint): string => {
    let s = v.toString(16)
    while (s.length < 16) s = `0${s}`
    return s
  }
  return fmt64(h0) + fmt64(h1) + fmt64(h2) + fmt64(h3) + fmt64(h4) + fmt64(h5) + fmt64(h6) + fmt64(h7)
}

let posixCrcTable: Uint32Array | null = null

function getPosixCrcTable(): Uint32Array {
  if (posixCrcTable !== null) {
    return posixCrcTable
  }
  const table = new Uint32Array(256)
  for (let i = 0; i < 256; i++) {
    let crc = (i << 24) >>> 0
    for (let j = 0; j < 8; j++) {
      if ((crc & 0x80000000) !== 0) {
        crc = (((crc << 1) >>> 0) ^ 0x04c11db7) >>> 0
      } else {
        crc = (crc << 1) >>> 0
      }
    }
    table[i] = crc >>> 0
  }
  posixCrcTable = table
  return table
}

function computePosixCksumValue(bytes: Uint8Array): number {
  const table = getPosixCrcTable()
  let crc = 0
  for (let i = 0; i < bytes.byteLength; i++) {
    crc = (((crc << 8) >>> 0) ^ table[((crc >>> 24) ^ bytes[i]) & 0xFF]) >>> 0
  }
  let len = bytes.byteLength
  while (len > 0) {
    crc = (((crc << 8) >>> 0) ^ table[((crc >>> 24) ^ (len & 0xFF)) & 0xFF]) >>> 0
    len = Math.floor(len / 256)
  }
  return (~crc) >>> 0
}

export function executeHashCommand(
  cmdName: string,
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  if (cmdName === 'cksum') {
    const files: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] !== '--') files.push(args[i])
    }
    try {
      if (files.length === 0) {
        const bytes = latin1PipeToBytes(stdinData)
        return new ShellCommandOutput(0, `${computePosixCksumValue(bytes)} ${bytes.byteLength}\n`, '')
      }
      const lines: string[] = []
      for (let i = 0; i < files.length; i++) {
        const f = files[i]
        const bytes = f === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(f, cwd)
        const label = f === '-' ? '' : ` ${f}`
        lines.push(`${computePosixCksumValue(bytes)} ${bytes.byteLength}${label}`)
      }
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `cksum: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  const hashFn = (bytes: Uint8Array): string => {
    if (cmdName === 'md5sum') return computeMd5Hex(bytes)
    if (cmdName === 'sha1sum') return computeSha1Hex(bytes)
    if (cmdName === 'sha512sum') return computeSha512Hex(bytes)
    return computeSha256Hex(bytes)
  }

  let checkMode = false
  let quiet = false
  let statusOnly = false
  const files: string[] = []

  for (let i = 0; i < args.length; i++) {
    const a = args[i]
    if (a === '-c' || a === '--check') checkMode = true
    else if (a === '--quiet') quiet = true
    else if (a === '--status') statusOnly = true
    else if (a === '-b' || a === '--binary' || a === '-t' || a === '--text' || a === '-w' || a === '--warn') {
      // accepted compatibility flags
    } else if (a.startsWith('-') && a.length > 1 && a !== '-') {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'c') checkMode = true
        else if (ch === 'b' || ch === 't' || ch === 'w') { /* ok */ }
        else return new ShellCommandOutput(1, '', `${cmdName}: 无效选项 '-${ch}'\n`)
      }
    } else {
      files.push(a)
    }
  }

  try {
    if (checkMode) {
      const checkSources = files.length === 0 ? ['-'] : files
      let failedCount = 0
      const outLines: string[] = []
      const errLines: string[] = []
      for (let s = 0; s < checkSources.length; s++) {
        const srcText = checkSources[s] === '-' ? stdinData : vfs.readText(checkSources[s], cwd)
        const lines = srcText.split(/\r?\n/)
        for (let l = 0; l < lines.length; l++) {
          const line = lines[l].trim()
          if (line === '' || line.startsWith('#')) continue
          const m = /^([0-9a-fA-F]+)\s+\*?(.+)$/.exec(line)
          if (m === null) continue
          const expected = m[1].toLowerCase()
          const targetFile = m[2].trim()
          try {
            const actualBytes = targetFile === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(targetFile, cwd)
            const actual = hashFn(actualBytes).toLowerCase()
            if (actual === expected) {
              if (!quiet && !statusOnly) outLines.push(`${targetFile}: OK`)
            } else {
              failedCount++
              if (!statusOnly) outLines.push(`${targetFile}: FAILED`)
            }
          } catch (_err) {
            failedCount++
            if (!statusOnly) {
              outLines.push(`${targetFile}: FAILED open or read`)
            }
          }
        }
      }
      if (failedCount > 0 && !statusOnly) {
        errLines.push(`${cmdName}: WARNING: ${failedCount} computed checksum did NOT match`)
      }
      return new ShellCommandOutput(
        failedCount === 0 ? 0 : 1,
        outLines.length > 0 ? `${outLines.join('\n')}\n` : '',
        errLines.length > 0 ? `${errLines.join('\n')}\n` : ''
      )
    }

    const targets = files.length === 0 ? ['-'] : files
    const lines: string[] = []
    for (let i = 0; i < targets.length; i++) {
      const f = targets[i]
      const bytes = f === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(f, cwd)
      lines.push(`${hashFn(bytes)}  ${f}`)
    }
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `${cmdName}: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

// ============================================================================
// 2. Base64, Base32, Hex/Binary Tools (xxd, hexdump, od, strings, dd, uuidgen)
// ============================================================================

const BASE32_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'

function encodeBase32(bytes: Uint8Array): string {
  if (bytes.byteLength === 0) return ''
  let out = ''
  let buffer = 0
  let bitsLeft = 0
  for (let i = 0; i < bytes.byteLength; i++) {
    buffer = (buffer << 8) | bytes[i]
    bitsLeft += 8
    while (bitsLeft >= 5) {
      bitsLeft -= 5
      out += BASE32_ALPHABET.charAt((buffer >> bitsLeft) & 0x1F)
    }
  }
  if (bitsLeft > 0) {
    out += BASE32_ALPHABET.charAt((buffer << (5 - bitsLeft)) & 0x1F)
  }
  while (out.length % 8 !== 0) {
    out += '='
  }
  return out
}

function decodeBase32(encoded: string): Uint8Array {
  const clean = encoded.replace(/[\s=]/g, '').toUpperCase()
  const out: number[] = []
  let buffer = 0
  let bitsLeft = 0
  for (let i = 0; i < clean.length; i++) {
    const idx = BASE32_ALPHABET.indexOf(clean.charAt(i))
    if (idx < 0) {
      throw new Error(`无效的 Base32 字符 '${clean.charAt(i)}'`)
    }
    buffer = (buffer << 5) | idx
    bitsLeft += 5
    if (bitsLeft >= 8) {
      bitsLeft -= 8
      out.push((buffer >> bitsLeft) & 0xFF)
    }
  }
  return new Uint8Array(out)
}

function wrapLines(str: string, width: number): string {
  if (width <= 0 || str.length <= width) {
    return str
  }
  const lines: string[] = []
  for (let i = 0; i < str.length; i += width) {
    lines.push(str.substring(i, i + width))
  }
  return lines.join('\n')
}

export function executeBaseEncodingCommand(
  cmdName: string,
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let decode = false
  let wrapCols = 76
  let ignoreGarbage = false
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-d' || a === '-D' || a === '--decode') decode = true
    else if (a === '-i' || a === '--ignore-garbage') ignoreGarbage = true
    else if (a === '-w' || a === '--wrap') {
      if (i + 1 >= args.length) return new ShellCommandOutput(1, '', `${cmdName}: -w 需要列宽参数\n`)
      wrapCols = Number.parseInt(args[++i], 10) || 0
    } else if (a.startsWith('--wrap=')) {
      wrapCols = Number.parseInt(a.substring(7), 10) || 0
    } else if (a.startsWith('-w') && a.length > 2) {
      wrapCols = Number.parseInt(a.substring(2), 10) || 0
    } else if (a.startsWith('-') && a !== '-') {
      return new ShellCommandOutput(1, '', `${cmdName}: 不支持的选项 '${a}'\n`)
    } else {
      files.push(a)
    }
    i++
  }

  try {
    const target = files.length > 0 ? files[0] : '-'
    if (decode) {
      let src = target === '-' ? stdinData : vfs.readText(target, cwd)
      if (cmdName === 'base32') {
        if (ignoreGarbage) src = src.replace(/[^A-Za-z2-7=]/g, '')
        const bytes = decodeBase32(src)
        return new ShellCommandOutput(0, bytesToLatin1Pipe(bytes), '')
      }
      src = ignoreGarbage ? src.replace(/[^A-Za-z0-9+/=]/g, '') : src.replace(/\s+/g, '')
      const bytes = new util.Base64Helper().decodeSync(src)
      let decodedStr: string
      try {
        decodedStr = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: false }).decodeToString(bytes)
      } catch (_e) {
        decodedStr = bytesToLatin1Pipe(bytes)
      }
      return new ShellCommandOutput(0, decodedStr, '')
    }

    const bytes = target === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(target, cwd)
    const encoded = cmdName === 'base32'
      ? encodeBase32(bytes)
      : new util.Base64Helper().encodeToStringSync(bytes)
    const wrapped = wrapLines(encoded, wrapCols)
    return new ShellCommandOutput(0, wrapped === '' ? '' : (wrapCols === 0 ? wrapped : `${wrapped}\n`), '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `${cmdName}: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeXxdCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let reverse = false
  let plain = false
  let uppercase = false
  let cols = 16
  let colsExplicit = false
  let groupSize = 2
  let maxLen = -1
  let seekOffset = 0
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-r') reverse = true
    else if (a === '-p' || a === '-ps' || a === '-postscript' || a === '-plain') plain = true
    else if (a === '-u') uppercase = true
    else if (a === '-c' && i + 1 < args.length) {
      cols = Math.max(1, Math.min(256, Number.parseInt(args[++i], 10) || 16))
      colsExplicit = true
    } else if (a === '-g' && i + 1 < args.length) {
      groupSize = Math.max(0, Math.min(16, Number.parseInt(args[++i], 10)))
    } else if (a === '-l' && i + 1 < args.length) {
      maxLen = Math.max(0, Number.parseInt(args[++i], 10) || 0)
    } else if (a === '-s' && i + 1 < args.length) {
      seekOffset = Math.max(0, Number.parseInt(args[++i], 10) || 0)
    } else if (a.startsWith('-') && a.length > 1 && a !== '-') {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'r') reverse = true
        else if (ch === 'p') plain = true
        else if (ch === 'u') uppercase = true
      }
    } else {
      files.push(a)
    }
    i++
  }

  try {
    const inFile = files.length > 0 ? files[0] : '-'
    const outFile = files.length > 1 ? files[1] : ''

    if (reverse) {
      const hexText = inFile === '-' ? stdinData : vfs.readText(inFile, cwd)
      const bytesList: number[] = []
      if (plain) {
        const cleanHex = hexText.replace(/[^0-9a-fA-F]/g, '')
        for (let k = 0; k + 1 < cleanHex.length; k += 2) {
          bytesList.push(Number.parseInt(cleanHex.substring(k, k + 2), 16))
        }
      } else {
        const lines = hexText.split(/\r?\n/)
        for (let l = 0; l < lines.length; l++) {
          const line = lines[l]
          const colonIdx = line.indexOf(':')
          const body = colonIdx >= 0 ? line.substring(colonIdx + 1) : line
          // Take hex section prior to double-space ASCII column
          const twoSpace = body.indexOf('  ')
          const hexPart = (twoSpace > 0 ? body.substring(0, twoSpace) : body).replace(/\s+/g, '')
          for (let k = 0; k + 1 < hexPart.length; k += 2) {
            const pair = hexPart.substring(k, k + 2)
            if (/^[0-9a-fA-F]{2}$/.test(pair)) {
              bytesList.push(Number.parseInt(pair, 16))
            }
          }
        }
      }
      const rawOut = new Uint8Array(bytesList)
      if (outFile !== '' && outFile !== '-') {
        vfs.writeBytes(outFile, cwd, rawOut)
        return new ShellCommandOutput(0, '', '')
      }
      return new ShellCommandOutput(0, bytesToLatin1Pipe(rawOut), '')
    }

    const fullBytes = inFile === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(inFile, cwd)
    const start = Math.min(fullBytes.byteLength, seekOffset)
    const end = maxLen >= 0 ? Math.min(fullBytes.byteLength, start + maxLen) : fullBytes.byteLength
    const slice = fullBytes.subarray(start, end)

    let output = ''
    if (plain) {
      const lineBytes = colsExplicit ? cols : 30
      const lines: string[] = []
      for (let off = 0; off < slice.byteLength; off += lineBytes) {
        let row = ''
        const lim = Math.min(slice.byteLength, off + lineBytes)
        for (let b = off; b < lim; b++) {
          const h = toHexByte(slice[b])
          row += uppercase ? h.toUpperCase() : h
        }
        lines.push(row)
      }
      output = lines.length > 0 ? `${lines.join('\n')}\n` : ''
    } else {
      const lines: string[] = []
      const effGroup = groupSize <= 0 ? cols : groupSize
      const hexWidth = cols * 2 + Math.floor((cols - 1) / effGroup)
      for (let off = 0; off < slice.byteLength; off += cols) {
        const addr = (start + off).toString(16).padStart(8, '0')
        let hexSection = ''
        let asciiSection = ''
        const lim = Math.min(slice.byteLength, off + cols)
        for (let b = off; b < lim; b++) {
          const idxInRow = b - off
          if (idxInRow > 0 && idxInRow % effGroup === 0) {
            hexSection += ' '
          }
          const h = toHexByte(slice[b])
          hexSection += uppercase ? h.toUpperCase() : h
          const byteVal = slice[b]
          asciiSection += (byteVal >= 0x20 && byteVal <= 0x7E) ? String.fromCharCode(byteVal) : '.'
        }
        lines.push(`${addr}: ${hexSection.padEnd(hexWidth, ' ')}  ${asciiSection}`)
      }
      output = lines.length > 0 ? `${lines.join('\n')}\n` : ''
    }

    if (outFile !== '' && outFile !== '-') {
      vfs.writeText(outFile, cwd, output, false)
      return new ShellCommandOutput(0, '', '')
    }
    return new ShellCommandOutput(0, output, '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `xxd: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeHexdumpCommand(
  cmdName: string,
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let canonical = cmdName === 'hexdump'
  let maxLen = -1
  let skip = 0
  let addrRadix: 'x' | 'o' | 'd' | 'n' = cmdName === 'od' ? 'o' : 'x'
  let odCharMode = false
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-C') canonical = true
    else if (a === '-v') { /* no squeeze */ }
    else if ((a === '-n' || a === '-N') && i + 1 < args.length) {
      maxLen = Math.max(0, Number.parseInt(args[++i], 10) || 0)
    } else if ((a === '-s' || a === '-j') && i + 1 < args.length) {
      skip = Math.max(0, Number.parseInt(args[++i], 10) || 0)
    } else if (a === '-A' && i + 1 < args.length) {
      const r = args[++i]
      if (r === 'x' || r === 'o' || r === 'd' || r === 'n') addrRadix = r
    } else if (a === '-t' && i + 1 < args.length) {
      const t = args[++i]
      if (t === 'c') odCharMode = true
      else if (t.startsWith('x')) canonical = true
    } else if (a === '-c') {
      odCharMode = true
    } else if (a === '-x') {
      canonical = true
    } else if (!a.startsWith('-') || a === '-') {
      files.push(a)
    }
    i++
  }

  try {
    const target = files.length > 0 ? files[0] : '-'
    const fullBytes = target === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(target, cwd)
    const start = Math.min(fullBytes.byteLength, skip)
    const end = maxLen >= 0 ? Math.min(fullBytes.byteLength, start + maxLen) : fullBytes.byteLength
    const slice = fullBytes.subarray(start, end)

    const fmtAddr = (n: number): string => {
      if (addrRadix === 'n') return ''
      if (addrRadix === 'o') return `${n.toString(8).padStart(7, '0')} `
      if (addrRadix === 'd') return `${n.toString(10).padStart(7, '0')} `
      return `${n.toString(16).padStart(8, '0')}  `
    }

    const lines: string[] = []
    for (let off = 0; off < slice.byteLength; off += 16) {
      const lim = Math.min(slice.byteLength, off + 16)
      if (odCharMode) {
        const cells: string[] = []
        for (let b = off; b < lim; b++) {
          const v = slice[b]
          if (v === 10) cells.push(' \\n')
          else if (v === 9) cells.push(' \\t')
          else if (v === 13) cells.push(' \\r')
          else if (v === 0) cells.push(' \\0')
          else if (v >= 0x20 && v <= 0x7E) cells.push(`  ${String.fromCharCode(v)}`)
          else cells.push(v.toString(8).padStart(3, '0'))
        }
        lines.push(`${fmtAddr(start + off)}${cells.join(' ')}`)
      } else if (canonical) {
        let leftHex = ''
        let rightHex = ''
        let ascii = ''
        for (let b = off; b < lim; b++) {
          const idx = b - off
          const hx = toHexByte(slice[b])
          if (idx < 8) leftHex += (idx === 0 ? hx : ` ${hx}`)
          else rightHex += (idx === 8 ? hx : ` ${hx}`)
          const v = slice[b]
          ascii += (v >= 0x20 && v <= 0x7E) ? String.fromCharCode(v) : '.'
        }
        const hexBlock = `${leftHex.padEnd(23, ' ')}  ${rightHex.padEnd(23, ' ')}`
        lines.push(`${(start + off).toString(16).padStart(8, '0')}  ${hexBlock}  |${ascii}|`)
      } else {
        const words: string[] = []
        for (let b = off; b < lim; b += 2) {
          const lo = slice[b]
          const hi = b + 1 < lim ? slice[b + 1] : 0
          const val = ((hi << 8) | lo) & 0xFFFF
          words.push(cmdName === 'od' ? val.toString(8).padStart(6, '0') : val.toString(16).padStart(4, '0'))
        }
        lines.push(`${fmtAddr(start + off)}${words.join(' ')}`)
      }
    }
    if (slice.byteLength > 0 && addrRadix !== 'n') {
      lines.push(canonical ? (start + slice.byteLength).toString(16).padStart(8, '0') : fmtAddr(start + slice.byteLength).trimEnd())
    }
    return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `${cmdName}: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeStringsCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let minLen = 4
  const files: string[] = []
  let i = 0
  while (i < args.length) {
    const a = args[i]
    if ((a === '-n' || a === '--bytes') && i + 1 < args.length) {
      minLen = Math.max(1, Number.parseInt(args[++i], 10) || 4)
    } else if (/^-[0-9]+$/.test(a)) {
      minLen = Math.max(1, Number.parseInt(a.substring(1), 10) || 4)
    } else if (!a.startsWith('-') || a === '-') {
      files.push(a)
    }
    i++
  }

  try {
    const targets = files.length > 0 ? files : ['-']
    const found: string[] = []
    for (let f = 0; f < targets.length; f++) {
      const bytes = targets[f] === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(targets[f], cwd)
      let cur = ''
      for (let b = 0; b < bytes.byteLength; b++) {
        const v = bytes[b]
        if ((v >= 0x20 && v <= 0x7E) || v === 0x09) {
          cur += String.fromCharCode(v)
        } else {
          if (cur.length >= minLen) found.push(cur)
          cur = ''
        }
      }
      if (cur.length >= minLen) found.push(cur)
    }
    return new ShellCommandOutput(0, found.length > 0 ? `${found.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `strings: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

function parseDdSizeSpec(spec: string): number {
  const m = /^([0-9]+)([cwbkKMGT]?B?)$/.exec(spec.trim())
  if (m === null) return 512
  const base = Number.parseInt(m[1], 10)
  const unit = m[2]
  if (unit === 'c' || unit === '') return base
  if (unit === 'w') return base * 2
  if (unit === 'b') return base * 512
  if (unit === 'k' || unit === 'K' || unit === 'KiB') return base * 1024
  if (unit === 'kB' || unit === 'KB') return base * 1000
  if (unit === 'M' || unit === 'MiB') return base * 1024 * 1024
  if (unit === 'MB') return base * 1000 * 1000
  return base
}

export function executeDdCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let inFile = ''
  let outFile = ''
  let bs = 512
  let count = -1
  let skipBlocks = 0
  let seekBlocks = 0
  let convSpec = ''
  let statusMode = ''

  for (let i = 0; i < args.length; i++) {
    const a = args[i]
    const eq = a.indexOf('=')
    if (eq < 0) continue
    const k = a.substring(0, eq)
    const v = a.substring(eq + 1)
    if (k === 'if') inFile = v
    else if (k === 'of') outFile = v
    else if (k === 'bs' || k === 'ibs' || k === 'obs') bs = Math.max(1, Math.min(8 * 1024 * 1024, parseDdSizeSpec(v)))
    else if (k === 'count') count = Math.max(0, Number.parseInt(v, 10) || 0)
    else if (k === 'skip') skipBlocks = Math.max(0, Number.parseInt(v, 10) || 0)
    else if (k === 'seek') seekBlocks = Math.max(0, Number.parseInt(v, 10) || 0)
    else if (k === 'conv') convSpec = v
    else if (k === 'status') statusMode = v
  }

  try {
    const startOffset = skipBlocks * bs
    const wantedBytes = count >= 0 ? Math.min(32 * 1024 * 1024, count * bs) : 65536
    let srcBytes: Uint8Array
    if (inFile === '') {
      srcBytes = latin1PipeToBytes(stdinData)
    } else {
      srcBytes = vfs.readBytes(inFile, cwd, startOffset + wantedBytes)
    }

    const sliceStart = Math.min(srcBytes.byteLength, startOffset)
    const sliceEnd = count >= 0 ? Math.min(srcBytes.byteLength, sliceStart + count * bs) : srcBytes.byteLength
    const chunk = new Uint8Array(sliceEnd - sliceStart)
    chunk.set(srcBytes.subarray(sliceStart, sliceEnd))

    const convs = convSpec !== '' ? convSpec.split(',') : []
    if (convs.includes('ucase')) {
      for (let i = 0; i < chunk.byteLength; i++) {
        if (chunk[i] >= 0x61 && chunk[i] <= 0x7A) chunk[i] -= 32
      }
    } else if (convs.includes('lcase')) {
      for (let i = 0; i < chunk.byteLength; i++) {
        if (chunk[i] >= 0x41 && chunk[i] <= 0x5A) chunk[i] += 32
      }
    }

    const destOffset = seekBlocks * bs
    let stdout = ''
    if (outFile === '') {
      stdout = bytesToLatin1Pipe(chunk)
    } else {
      let existing = new Uint8Array(0)
      if (convs.includes('notrunc') && vfs.isFile(outFile, cwd)) {
        existing = vfs.readBytes(outFile, cwd)
      }
      const outLen = convs.includes('notrunc')
        ? Math.max(existing.byteLength, destOffset + chunk.byteLength)
        : destOffset + chunk.byteLength
      const finalBuf = new Uint8Array(outLen)
      if (existing.byteLength > 0) {
        finalBuf.set(existing.subarray(0, Math.min(existing.byteLength, outLen)), 0)
      }
      finalBuf.set(chunk, destOffset)
      vfs.writeBytes(outFile, cwd, finalBuf)
    }

    const fullRecs = Math.floor(chunk.byteLength / bs)
    const partRecs = chunk.byteLength % bs > 0 ? 1 : 0
    const stats = statusMode === 'none'
      ? ''
      : `${fullRecs}+${partRecs} records in\n${fullRecs}+${partRecs} records out\n${chunk.byteLength} bytes copied\n`
    return new ShellCommandOutput(0, stdout, stats)
  } catch (e) {
    return new ShellCommandOutput(1, '', `dd: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function generateUuidV4(): string {
  const rnd = new Uint8Array(16)
  let seed = ((Date.now() & 0xFFFFFFFF) ^ (Math.floor(Math.random() * 0xFFFFFFFF) >>> 0)) >>> 0
  if (seed === 0) seed = 0x9E3779B9
  for (let i = 0; i < 16; i++) {
    seed ^= (seed << 13) >>> 0
    seed ^= (seed >>> 17) >>> 0
    seed ^= (seed << 5) >>> 0
    rnd[i] = (seed ^ Math.floor(Math.random() * 256)) & 0xFF
  }
  rnd[6] = (rnd[6] & 0x0F) | 0x40
  rnd[8] = (rnd[8] & 0x3F) | 0x80
  let s = ''
  for (let i = 0; i < 16; i++) {
    if (i === 4 || i === 6 || i === 8 || i === 10) s += '-'
    s += toHexByte(rnd[i])
  }
  return s
}

// ============================================================================
// 3. Unified Diff Applier (`patch`)
// ============================================================================

class PatchHunkLine {
  op: ' ' | '+' | '-' = ' '
  text: string = ''

  constructor(op: ' ' | '+' | '-', text: string) {
    this.op = op
    this.text = text
  }
}

class PatchHunk {
  oldStart: number = 1
  oldCount: number = 0
  newStart: number = 1
  newCount: number = 0
  lines: PatchHunkLine[] = []
}

class FilePatchSpec {
  oldPath: string = ''
  newPath: string = ''
  hunks: PatchHunk[] = []
}

function stripPatchPathPrefix(rawHeaderPath: string, stripCount: number): string {
  let path = rawHeaderPath.trim()
  const tabIdx = path.indexOf('\t')
  if (tabIdx >= 0) path = path.substring(0, tabIdx).trim()
  if ((path.startsWith('"') && path.endsWith('"')) || (path.startsWith('\'') && path.endsWith('\''))) {
    path = path.substring(1, path.length - 1)
  }
  if (path === '/dev/null') return '/dev/null'
  if (stripCount < 0) {
    const slash = path.lastIndexOf('/')
    return slash >= 0 ? path.substring(slash + 1) : path
  }
  let cur = path
  for (let i = 0; i < stripCount; i++) {
    const idx = cur.indexOf('/')
    if (idx < 0) break
    cur = cur.substring(idx + 1)
  }
  return cur
}

function parseUnifiedPatchDocument(diffText: string): FilePatchSpec[] {
  const rawLines = diffText.replace(/\r\n/g, '\n').split('\n')
  const files: FilePatchSpec[] = []
  let currentFile: FilePatchSpec | null = null
  let currentHunk: PatchHunk | null = null

  let i = 0
  while (i < rawLines.length) {
    const line = rawLines[i]
    if (line.startsWith('--- ') && i + 1 < rawLines.length && rawLines[i + 1].startsWith('+++ ')) {
      currentFile = new FilePatchSpec()
      currentFile.oldPath = line.substring(4)
      currentFile.newPath = rawLines[i + 1].substring(4)
      files.push(currentFile)
      currentHunk = null
      i += 2
      continue
    }
    const hunkMatch = /^@@\s+-(\d+)(?:,(\d+))?\s+\+(\d+)(?:,(\d+))?\s+@@/.exec(line)
    if (hunkMatch !== null && currentFile !== null) {
      currentHunk = new PatchHunk()
      currentHunk.oldStart = Number.parseInt(hunkMatch[1], 10)
      currentHunk.oldCount = hunkMatch[2] !== undefined ? Number.parseInt(hunkMatch[2], 10) : 1
      currentHunk.newStart = Number.parseInt(hunkMatch[3], 10)
      currentHunk.newCount = hunkMatch[4] !== undefined ? Number.parseInt(hunkMatch[4], 10) : 1
      currentFile.hunks.push(currentHunk)
      i++
      continue
    }
    if (currentHunk !== null) {
      if (line.startsWith(' ') || line.startsWith('+') || line.startsWith('-')) {
        const op = line.charAt(0) as ' ' | '+' | '-'
        currentHunk.lines.push(new PatchHunkLine(op, line.substring(1)))
        i++
        continue
      }
      if (line.startsWith('\\ No newline')) {
        i++
        continue
      }
      if (line === '' && i + 1 < rawLines.length) {
        // Treat empty unprefixed blank context line inside hunk when hunk isn't complete
        let seenOld = 0
        let seenNew = 0
        for (let k = 0; k < currentHunk.lines.length; k++) {
          if (currentHunk.lines[k].op !== '+') seenOld++
          if (currentHunk.lines[k].op !== '-') seenNew++
        }
        if (seenOld < currentHunk.oldCount || seenNew < currentHunk.newCount) {
          currentHunk.lines.push(new PatchHunkLine(' ', ''))
          i++
          continue
        }
      }
      currentHunk = null
    }
    i++
  }

  return files
}

function matchHunkAtPosition(docLines: string[], pos: number, expectedOld: string[]): boolean {
  if (pos < 0 || pos + expectedOld.length > docLines.length) {
    return false
  }
  for (let i = 0; i < expectedOld.length; i++) {
    if (docLines[pos + i] !== expectedOld[i]) {
      return false
    }
  }
  return true
}

export function executePatchCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let stripCount = -999
  let reverse = false
  let dryRun = false
  let silent = false
  let patchInputFile = ''
  let outOverride = ''
  let workDir = cwd
  const positional: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-R' || a === '--reverse') reverse = true
    else if (a === '--dry-run') dryRun = true
    else if (a === '-s' || a === '--silent' || a === '--quiet') silent = true
    else if (a === '-N' || a === '--forward' || a === '-u' || a === '--unified' || a === '-t' || a === '--batch') {
      // compatibility flags
    } else if (a.startsWith('-p') && a.length > 2) {
      stripCount = Number.parseInt(a.substring(2), 10)
    } else if ((a === '-p' || a === '--strip') && i + 1 < args.length) {
      stripCount = Number.parseInt(args[++i], 10)
    } else if (a.startsWith('--strip=')) {
      stripCount = Number.parseInt(a.substring(8), 10)
    } else if ((a === '-i' || a === '--input') && i + 1 < args.length) {
      patchInputFile = args[++i]
    } else if (a.startsWith('--input=')) {
      patchInputFile = a.substring(8)
    } else if ((a === '-o' || a === '--output') && i + 1 < args.length) {
      outOverride = args[++i]
    } else if ((a === '-d' || a === '--directory') && i + 1 < args.length) {
      workDir = vfs.resolve(args[++i], cwd).virtualPath
    } else if (!a.startsWith('-')) {
      positional.push(a)
    }
    i++
  }

  try {
    const explicitTargetFile = positional.length > 0 ? positional[0] : ''
    if (patchInputFile === '' && positional.length > 1) {
      patchInputFile = positional[1]
    }
    const patchContent = patchInputFile !== '' ? vfs.readText(patchInputFile, cwd) : stdinData
    const specs = parseUnifiedPatchDocument(patchContent)
    if (specs.length === 0) {
      return new ShellCommandOutput(2, '', 'patch: 未在输入中识别到有效的 unified diff 补丁块\n')
    }

    const logLines: string[] = []
    for (let f = 0; f < specs.length; f++) {
      const spec = specs[f]
      const rawOld = reverse ? spec.newPath : spec.oldPath
      const rawNew = reverse ? spec.oldPath : spec.newPath

      let effStrip = stripCount
      if (effStrip === -999) {
        const cleanCheck = rawNew !== '/dev/null' ? rawNew.trim() : rawOld.trim()
        effStrip = (cleanCheck.startsWith('a/') || cleanCheck.startsWith('b/')) ? 1 : 0
      }

      const oldTarget = stripPatchPathPrefix(rawOld, effStrip)
      const newTarget = stripPatchPathPrefix(rawNew, effStrip)
      const targetPath = explicitTargetFile !== ''
        ? explicitTargetFile
        : (newTarget !== '/dev/null' ? newTarget : oldTarget)

      if (!silent) {
        logLines.push(`patching file ${targetPath}`)
      }

      let hadTrailingNewline = true
      let docLines: string[] = []
      if (oldTarget !== '/dev/null' && vfs.isFile(targetPath, workDir)) {
        const rawOriginal = vfs.readText(targetPath, workDir).replace(/\r\n/g, '\n')
        hadTrailingNewline = rawOriginal === '' || rawOriginal.endsWith('\n')
        if (rawOriginal !== '') {
          docLines = (hadTrailingNewline ? rawOriginal.substring(0, rawOriginal.length - 1) : rawOriginal).split('\n')
        }
      }

      let lineDelta = 0
      for (let h = 0; h < spec.hunks.length; h++) {
        const hunk = spec.hunks[h]
        const expectedOld: string[] = []
        const replacementNew: string[] = []
        for (let k = 0; k < hunk.lines.length; k++) {
          const hl = hunk.lines[k]
          let effOp = hl.op
          if (reverse) {
            if (effOp === '+') effOp = '-'
            else if (effOp === '-') effOp = '+'
          }
          if (effOp === ' ' || effOp === '-') expectedOld.push(hl.text)
          if (effOp === ' ' || effOp === '+') replacementNew.push(hl.text)
        }

        const nominalStart = Math.max(0, ((reverse ? hunk.newStart : hunk.oldStart) - 1) + lineDelta)
        let matchPos = -1
        if (expectedOld.length === 0) {
          matchPos = Math.min(docLines.length, nominalStart)
        } else if (matchHunkAtPosition(docLines, nominalStart, expectedOld)) {
          matchPos = nominalStart
        } else {
          for (let offset = 1; offset <= 100; offset++) {
            if (matchHunkAtPosition(docLines, nominalStart - offset, expectedOld)) {
              matchPos = nominalStart - offset
              break
            }
            if (matchHunkAtPosition(docLines, nominalStart + offset, expectedOld)) {
              matchPos = nominalStart + offset
              break
            }
          }
        }

        if (matchPos < 0) {
          return new ShellCommandOutput(
            1,
            logLines.length > 0 ? `${logLines.join('\n')}\n` : '',
            `patch: Hunk #${h + 1} FAILED at ${(reverse ? hunk.newStart : hunk.oldStart)} (${targetPath})\n`
          )
        }

        const before = docLines.slice(0, matchPos)
        const after = docLines.slice(matchPos + expectedOld.length)
        docLines = before.concat(replacementNew).concat(after)
        lineDelta += replacementNew.length - expectedOld.length
      }

      if (!dryRun) {
        const destFile = outOverride !== '' ? outOverride : targetPath
        if (newTarget === '/dev/null' && docLines.length === 0 && outOverride === '') {
          vfs.remove(destFile, workDir, false, true)
        } else {
          const finalContent = docLines.length === 0
            ? ''
            : `${docLines.join('\n')}${hadTrailingNewline ? '\n' : ''}`
          const slashIdx = destFile.lastIndexOf('/')
          if (slashIdx > 0) {
            vfs.mkdir(destFile.substring(0, slashIdx), workDir, true)
          }
          vfs.writeText(destFile, workDir, finalContent, false)
        }
      }
    }

    return new ShellCommandOutput(0, logLines.length > 0 ? `${logLines.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(2, '', `patch: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

// ============================================================================
// 4. Pipeline & Text Coreutils (xargs, tr, paste, column, comm, join, tac, rev, fold, expand, fmt, split)
// ============================================================================

function parseXargsItems(input: string, nullDelim: boolean, customDelim: string | null): string[] {
  if (nullDelim) {
    const parts = input.split('\0')
    if (parts.length > 0 && parts[parts.length - 1] === '') parts.pop()
    return parts
  }
  if (customDelim !== null) {
    const parts = input.split(customDelim)
    if (parts.length > 0 && parts[parts.length - 1] === '') parts.pop()
    return parts
  }
  const items: string[] = []
  let i = 0
  const n = input.length
  while (i < n) {
    while (i < n && /\s/.test(input.charAt(i))) i++
    if (i >= n) break
    let token = ''
    while (i < n && !/\s/.test(input.charAt(i))) {
      const ch = input.charAt(i)
      if (ch === '\'' || ch === '"') {
        const q = ch
        i++
        while (i < n && input.charAt(i) !== q) {
          token += input.charAt(i++)
        }
        if (i < n) i++
      } else if (ch === '\\' && i + 1 < n) {
        i++
        token += input.charAt(i++)
      } else {
        token += ch
        i++
      }
    }
    items.push(token)
  }
  return items
}

export async function executeXargsCommand(
  args: string[],
  stdinData: string,
  runSubcommand: SubcommandInvoker
): Promise<ShellCommandOutput> {
  let nullDelim = false
  let customDelim: string | null = null
  let maxArgs = 0
  let replaceToken = ''
  let noRunIfEmpty = false
  let verboseTrace = false
  const cmdTemplate: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (cmdTemplate.length > 0) {
      cmdTemplate.push(a)
      i++
      continue
    }
    if (a === '--') {
      i++
      while (i < args.length) cmdTemplate.push(args[i++])
      break
    }
    if (a === '-0' || a === '--null') nullDelim = true
    else if (a === '-r' || a === '--no-run-if-empty') noRunIfEmpty = true
    else if (a === '-t' || a === '--verbose') verboseTrace = true
    else if ((a === '-n' || a === '--max-args' || a === '-L') && i + 1 < args.length) {
      maxArgs = Math.max(1, Number.parseInt(args[++i], 10) || 1)
    } else if (a.startsWith('-n') && a.length > 2) {
      maxArgs = Math.max(1, Number.parseInt(a.substring(2), 10) || 1)
    } else if ((a === '-I' || a === '--replace') && i + 1 < args.length) {
      replaceToken = args[++i]
    } else if (a.startsWith('-I') && a.length > 2) {
      replaceToken = a.substring(2)
    } else if ((a === '-d' || a === '--delimiter') && i + 1 < args.length) {
      const rawD = args[++i]
      customDelim = rawD === '\\n' ? '\n' : (rawD === '\\t' ? '\t' : (rawD === '\\0' ? '\0' : rawD))
    } else if (a === '-P' && i + 1 < args.length) {
      i++ // sequential in sandbox
    } else if (a.startsWith('-') && a.length > 1) {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === '0') nullDelim = true
        else if (ch === 'r') noRunIfEmpty = true
        else if (ch === 't') verboseTrace = true
      }
    } else {
      cmdTemplate.push(a)
    }
    i++
  }

  const baseCmd = cmdTemplate.length > 0 ? cmdTemplate : ['echo']
  const items = replaceToken !== '' && !nullDelim && customDelim === null
    ? stdinData.split(/\r?\n/).filter((line: string): boolean => line.trim() !== '')
    : parseXargsItems(stdinData, nullDelim, customDelim)

  if (items.length === 0) {
    if (noRunIfEmpty || replaceToken !== '') {
      return new ShellCommandOutput(0, '', '')
    }
    return await runSubcommand(baseCmd, '')
  }

  const outChunks: string[] = []
  const errChunks: string[] = []
  let exitCode = 0

  if (replaceToken !== '') {
    for (let idx = 0; idx < items.length; idx++) {
      const item = items[idx]
      const callArgv: string[] = []
      let replacedAny = false
      for (let c = 0; c < baseCmd.length; c++) {
        if (baseCmd[c].includes(replaceToken)) {
          callArgv.push(baseCmd[c].split(replaceToken).join(item))
          replacedAny = true
        } else {
          callArgv.push(baseCmd[c])
        }
      }
      if (!replacedAny) callArgv.push(item)
      if (verboseTrace) errChunks.push(`${callArgv.join(' ')}\n`)
      const res = await runSubcommand(callArgv, '')
      if (res.stdout !== '') outChunks.push(res.stdout)
      if (res.stderr !== '') errChunks.push(res.stderr)
      if (res.exitCode !== 0) exitCode = res.exitCode
    }
    return new ShellCommandOutput(exitCode, outChunks.join(''), errChunks.join(''))
  }

  const batchSize = maxArgs > 0 ? maxArgs : items.length
  for (let start = 0; start < items.length; start += batchSize) {
    const batch = items.slice(start, start + batchSize)
    const callArgv = baseCmd.concat(batch)
    if (verboseTrace) errChunks.push(`${callArgv.join(' ')}\n`)
    const res = await runSubcommand(callArgv, '')
    if (res.stdout !== '') outChunks.push(res.stdout)
    if (res.stderr !== '') errChunks.push(res.stderr)
    if (res.exitCode !== 0) exitCode = res.exitCode
  }
  return new ShellCommandOutput(exitCode, outChunks.join(''), errChunks.join(''))
}

function expandTrSet(spec: string): string[] {
  const chars: string[] = []
  const pushRange = (a: string, b: string): void => {
    const start = a.charCodeAt(0)
    const end = b.charCodeAt(0)
    const step = start <= end ? 1 : -1
    for (let c = start; step > 0 ? c <= end : c >= end; c += step) {
      chars.push(String.fromCharCode(c))
    }
  }

  const readEscaped = (s: string, pos: number): string[] => {
    if (s.charAt(pos) !== '\\' || pos + 1 >= s.length) {
      return [s.charAt(pos), `${pos + 1}`]
    }
    const nxt = s.charAt(pos + 1)
    if (nxt === 'n') return ['\n', `${pos + 2}`]
    if (nxt === 't') return ['\t', `${pos + 2}`]
    if (nxt === 'r') return ['\r', `${pos + 2}`]
    if (nxt === 'a') return ['\u0007', `${pos + 2}`]
    if (nxt === 'b') return ['\b', `${pos + 2}`]
    if (nxt === 'f') return ['\f', `${pos + 2}`]
    if (nxt === 'v') return ['\v', `${pos + 2}`]
    if (nxt === '\\') return ['\\', `${pos + 2}`]
    if (nxt >= '0' && nxt <= '7') {
      let oct = nxt
      let p = pos + 2
      while (p < s.length && oct.length < 3 && s.charAt(p) >= '0' && s.charAt(p) <= '7') {
        oct += s.charAt(p++)
      }
      return [String.fromCharCode(Number.parseInt(oct, 8) & 0xFF), `${p}`]
    }
    return [nxt, `${pos + 2}`]
  }

  let i = 0
  while (i < spec.length) {
    if (spec.startsWith('[:', i)) {
      const close = spec.indexOf(':]', i + 2)
      if (close > i + 2) {
        const cls = spec.substring(i + 2, close)
        if (cls === 'lower') pushRange('a', 'z')
        else if (cls === 'upper') pushRange('A', 'Z')
        else if (cls === 'digit') pushRange('0', '9')
        else if (cls === 'alpha') { pushRange('A', 'Z'); pushRange('a', 'z') }
        else if (cls === 'alnum') { pushRange('A', 'Z'); pushRange('a', 'z'); pushRange('0', '9') }
        else if (cls === 'xdigit') { pushRange('0', '9'); pushRange('A', 'F'); pushRange('a', 'f') }
        else if (cls === 'space') {
          const ws: string[] = [' ', '\t', '\n', '\r', '\f', '\v']
          for (let w = 0; w < ws.length; w++) chars.push(ws[w])
        } else if (cls === 'blank') {
          chars.push(' ')
          chars.push('\t')
        } else if (cls === 'punct') {
          const p = '!"#$%&\'()*+,-./:;<=>?@[\\]^_`{|}~'
          for (let k = 0; k < p.length; k++) chars.push(p.charAt(k))
        } else if (cls === 'print') {
          pushRange(' ', '~')
        }
        i = close + 2
        continue
      }
    }
    const first = readEscaped(spec, i)
    const ch1 = first[0]
    const nextPos = Number.parseInt(first[1], 10)
    if (nextPos + 1 < spec.length && spec.charAt(nextPos) === '-') {
      const second = readEscaped(spec, nextPos + 1)
      pushRange(ch1, second[0])
      i = Number.parseInt(second[1], 10)
      continue
    }
    chars.push(ch1)
    i = nextPos
  }
  return chars
}

export function executeTrCommand(args: string[], stdinData: string): ShellCommandOutput {
  let deleteMode = false
  let squeezeMode = false
  let complementMode = false
  const sets: string[] = []

  for (let i = 0; i < args.length; i++) {
    const a = args[i]
    if (a === '--') {
      for (let j = i + 1; j < args.length; j++) sets.push(args[j])
      break
    }
    if (a.startsWith('-') && a.length > 1 && sets.length === 0) {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === 'd') deleteMode = true
        else if (ch === 's') squeezeMode = true
        else if (ch === 'c' || ch === 'C') complementMode = true
        else if (ch === 't') { /* truncate set1 */ }
        else return new ShellCommandOutput(1, '', `tr: 无效选项 '-${ch}'\n`)
      }
    } else {
      sets.push(a)
    }
  }

  if (sets.length === 0) {
    return new ShellCommandOutput(1, '', 'tr: 缺少字符集操作数\n')
  }

  let set1 = expandTrSet(sets[0])
  if (complementMode) {
    const exclude = new Set<string>(set1)
    const comp: string[] = []
    for (let c = 0; c < 256; c++) {
      const ch = String.fromCharCode(c)
      if (!exclude.has(ch)) comp.push(ch)
    }
    set1 = comp
  }
  const set2 = sets.length > 1 ? expandTrSet(sets[1]) : []

  let result = ''
  if (deleteMode) {
    const delSet = new Set<string>(set1)
    const sqSet = squeezeMode ? new Set<string>(sets.length > 1 ? set2 : set1) : null
    let lastOut = ''
    for (let i = 0; i < stdinData.length; i++) {
      const ch = stdinData.charAt(i)
      if (delSet.has(ch)) continue
      if (sqSet !== null && sqSet.has(ch) && ch === lastOut) continue
      result += ch
      lastOut = ch
    }
    return new ShellCommandOutput(0, result, '')
  }

  if (sets.length === 1 && squeezeMode) {
    const sqSet = new Set<string>(set1)
    let lastOut = ''
    for (let i = 0; i < stdinData.length; i++) {
      const ch = stdinData.charAt(i)
      if (sqSet.has(ch) && ch === lastOut) continue
      result += ch
      lastOut = ch
    }
    return new ShellCommandOutput(0, result, '')
  }

  if (set2.length === 0) {
    return new ShellCommandOutput(1, '', 'tr: 转换模式下需要第二个字符集\n')
  }

  const transMap = new Map<string, string>()
  for (let i = 0; i < set1.length; i++) {
    const mapped = i < set2.length ? set2[i] : set2[set2.length - 1]
    transMap.set(set1[i], mapped)
  }
  const sqSet = squeezeMode ? new Set<string>(set2) : null
  let lastOut = ''
  for (let i = 0; i < stdinData.length; i++) {
    const orig = stdinData.charAt(i)
    const outCh = transMap.get(orig) ?? orig
    if (sqSet !== null && sqSet.has(outCh) && outCh === lastOut) continue
    result += outCh
    lastOut = outCh
  }
  return new ShellCommandOutput(0, result, '')
}

function splitTextLines(raw: string): string[] {
  if (raw === '') return []
  const norm = raw.replace(/\r\n/g, '\n')
  const trimmed = norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm
  return trimmed.split('\n')
}

export function executePasteCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let serial = false
  let delims = '\t'
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-s' || a === '--serial') serial = true
    else if ((a === '-d' || a === '--delimiters') && i + 1 < args.length) {
      delims = expandTrSet(args[++i]).join('')
      if (delims === '') delims = '\0'
    } else if (a.startsWith('-d') && a.length > 2) {
      delims = expandTrSet(a.substring(2)).join('')
    } else {
      files.push(a)
    }
    i++
  }

  try {
    const targets = files.length > 0 ? files : ['-']
    const stdinLines = splitTextLines(stdinData)
    let stdinCursor = 0

    if (serial) {
      const rows: string[] = []
      for (let f = 0; f < targets.length; f++) {
        const lines = targets[f] === '-' ? stdinLines : splitTextLines(vfs.readText(targets[f], cwd))
        let row = ''
        for (let k = 0; k < lines.length; k++) {
          if (k > 0) {
            const d = delims.charAt((k - 1) % delims.length)
            if (d !== '\0') row += d
          }
          row += lines[k]
        }
        rows.push(row)
      }
      return new ShellCommandOutput(0, rows.length > 0 ? `${rows.join('\n')}\n` : '', '')
    }

    const fileLinesList: (string[] | null)[] = []
    for (let f = 0; f < targets.length; f++) {
      if (targets[f] === '-') {
        fileLinesList.push(null)
      } else {
        fileLinesList.push(splitTextLines(vfs.readText(targets[f], cwd)))
      }
    }

    const rows: string[] = []
    let rowIdx = 0
    while (true) {
      let anyHasData = false
      const rowCells: string[] = []
      for (let f = 0; f < targets.length; f++) {
        const fl = fileLinesList[f]
        if (fl === null) {
          if (stdinCursor < stdinLines.length) {
            rowCells.push(stdinLines[stdinCursor++])
            anyHasData = true
          } else {
            rowCells.push('')
          }
        } else if (rowIdx < fl.length) {
          rowCells.push(fl[rowIdx])
          anyHasData = true
        } else {
          rowCells.push('')
        }
      }
      if (!anyHasData) break
      let combined = ''
      for (let c = 0; c < rowCells.length; c++) {
        if (c > 0) {
          const d = delims.charAt((c - 1) % delims.length)
          if (d !== '\0') combined += d
        }
        combined += rowCells[c]
      }
      rows.push(combined)
      rowIdx++
    }
    return new ShellCommandOutput(0, rows.length > 0 ? `${rows.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `paste: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeColumnCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let tableMode = false
  let sep = ''
  let outSep = '  '
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-t' || a === '--table') tableMode = true
    else if ((a === '-s' || a === '--separator') && i + 1 < args.length) sep = args[++i]
    else if ((a === '-o' || a === '--output-separator') && i + 1 < args.length) outSep = args[++i]
    else if (!a.startsWith('-') || a === '-') files.push(a)
    i++
  }

  try {
    const rawParts: string[] = []
    if (files.length === 0) {
      rawParts.push(stdinData)
    } else {
      for (let f = 0; f < files.length; f++) {
        rawParts.push(files[f] === '-' ? stdinData : vfs.readText(files[f], cwd))
      }
    }
    const lines = splitTextLines(rawParts.join('\n')).filter((l: string): boolean => l !== '')
    if (lines.length === 0) return new ShellCommandOutput(0, '', '')

    if (!tableMode) {
      return new ShellCommandOutput(0, `${lines.join('\t')}\n`, '')
    }

    const splitter = sep !== ''
      ? new RegExp(`[${sep.replace(/[-[\]{}()*+?.,\\^$|#\s]/g, '\\$&')}]+`)
      : /\s+/
    const grid: string[][] = []
    const colWidths: number[] = []

    for (let r = 0; r < lines.length; r++) {
      const trimmed = sep === '' ? lines[r].trim() : lines[r]
      const cols = trimmed === '' ? [] : trimmed.split(splitter)
      grid.push(cols)
      for (let c = 0; c < cols.length; c++) {
        while (colWidths.length <= c) colWidths.push(0)
        if (cols[c].length > colWidths[c]) colWidths[c] = cols[c].length
      }
    }

    const outLines: string[] = []
    for (let r = 0; r < grid.length; r++) {
      const cols = grid[r]
      const formatted: string[] = []
      for (let c = 0; c < cols.length; c++) {
        if (c === cols.length - 1) formatted.push(cols[c])
        else formatted.push(cols[c].padEnd(colWidths[c], ' '))
      }
      outLines.push(formatted.join(outSep))
    }
    return new ShellCommandOutput(0, `${outLines.join('\n')}\n`, '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `column: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeCommCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let sup1 = false
  let sup2 = false
  let sup3 = false
  const files: string[] = []

  for (let i = 0; i < args.length; i++) {
    const a = args[i]
    if (a.startsWith('-') && a.length > 1 && a !== '-') {
      for (let k = 1; k < a.length; k++) {
        const ch = a.charAt(k)
        if (ch === '1') sup1 = true
        else if (ch === '2') sup2 = true
        else if (ch === '3') sup3 = true
      }
    } else {
      files.push(a)
    }
  }

  if (files.length < 2) {
    return new ShellCommandOutput(1, '', '用法: comm [-123] FILE1 FILE2\n')
  }

  try {
    const lines1 = splitTextLines(files[0] === '-' ? stdinData : vfs.readText(files[0], cwd))
    const lines2 = splitTextLines(files[1] === '-' ? stdinData : vfs.readText(files[1], cwd))
    const prefix2 = sup1 ? '' : '\t'
    const prefix3 = `${sup1 ? '' : '\t'}${sup2 ? '' : '\t'}`
    const out: string[] = []
    let i = 0
    let j = 0
    while (i < lines1.length && j < lines2.length) {
      if (lines1[i] === lines2[j]) {
        if (!sup3) out.push(`${prefix3}${lines1[i]}`)
        i++
        j++
      } else if (lines1[i] < lines2[j]) {
        if (!sup1) out.push(lines1[i])
        i++
      } else {
        if (!sup2) out.push(`${prefix2}${lines2[j]}`)
        j++
      }
    }
    while (i < lines1.length) {
      if (!sup1) out.push(lines1[i])
      i++
    }
    while (j < lines2.length) {
      if (!sup2) out.push(`${prefix2}${lines2[j]}`)
      j++
    }
    return new ShellCommandOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `comm: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeJoinCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let sep = ''
  let field1 = 1
  let field2 = 1
  let showUnpaired1 = false
  let showUnpaired2 = false
  let onlyUnpaired1 = false
  let onlyUnpaired2 = false
  let ignoreCase = false
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-t' && i + 1 < args.length) sep = args[++i]
    else if (a === '-1' && i + 1 < args.length) field1 = Math.max(1, Number.parseInt(args[++i], 10) || 1)
    else if (a === '-2' && i + 1 < args.length) field2 = Math.max(1, Number.parseInt(args[++i], 10) || 1)
    else if (a === '-i' || a === '--ignore-case') ignoreCase = true
    else if (a === '-a' && i + 1 < args.length) {
      const fnum = args[++i]
      if (fnum === '1') showUnpaired1 = true
      if (fnum === '2') showUnpaired2 = true
    } else if (a === '-v' && i + 1 < args.length) {
      const fnum = args[++i]
      if (fnum === '1') { showUnpaired1 = true; onlyUnpaired1 = true }
      if (fnum === '2') { showUnpaired2 = true; onlyUnpaired2 = true }
    } else if (a === '-e' && i + 1 < args.length) {
      i++
    } else {
      files.push(a)
    }
    i++
  }

  if (files.length < 2) {
    return new ShellCommandOutput(1, '', '用法: join [-t SEP] [-1 FIELD] [-2 FIELD] FILE1 FILE2\n')
  }

  try {
    const splitFields = (line: string): string[] => {
      if (sep !== '') return line.split(sep)
      const t = line.trim()
      return t === '' ? [] : t.split(/\s+/)
    }
    const outSep = sep !== '' ? sep : ' '
    const lines1 = splitTextLines(files[0] === '-' ? stdinData : vfs.readText(files[0], cwd))
    const lines2 = splitTextLines(files[1] === '-' ? stdinData : vfs.readText(files[1], cwd))

    const rows2ByKey = new Map<string, string[][]>()
    const matched2 = new Set<number>()
    const parsed2: string[][] = []
    for (let r = 0; r < lines2.length; r++) {
      const cols = splitFields(lines2[r])
      parsed2.push(cols)
      const rawKey = field2 - 1 < cols.length ? cols[field2 - 1] : ''
      const key = ignoreCase ? rawKey.toLowerCase() : rawKey
      let bucket = rows2ByKey.get(key)
      if (bucket === undefined) {
        bucket = []
        rows2ByKey.set(key, bucket)
      }
      bucket.push(cols)
    }

    const matchedKeys = new Set<string>()
    const outLines: string[] = []
    const onlyUnpaired = onlyUnpaired1 || onlyUnpaired2

    for (let r = 0; r < lines1.length; r++) {
      const cols1 = splitFields(lines1[r])
      const rawKey = field1 - 1 < cols1.length ? cols1[field1 - 1] : ''
      const key = ignoreCase ? rawKey.toLowerCase() : rawKey
      const matches = rows2ByKey.get(key)
      if (matches !== undefined && matches.length > 0) {
        matchedKeys.add(key)
        if (!onlyUnpaired) {
          const rest1: string[] = []
          for (let c = 0; c < cols1.length; c++) {
            if (c !== field1 - 1) rest1.push(cols1[c])
          }
          for (let m = 0; m < matches.length; m++) {
            const cols2 = matches[m]
            const rest2: string[] = []
            for (let c = 0; c < cols2.length; c++) {
              if (c !== field2 - 1) rest2.push(cols2[c])
            }
            outLines.push([rawKey].concat(rest1).concat(rest2).join(outSep))
          }
        }
      } else if (showUnpaired1) {
        outLines.push(cols1.join(outSep))
      }
    }

    if (showUnpaired2) {
      for (let r = 0; r < parsed2.length; r++) {
        if (matched2.has(r)) continue
        const cols2 = parsed2[r]
        const rawKey = field2 - 1 < cols2.length ? cols2[field2 - 1] : ''
        const key = ignoreCase ? rawKey.toLowerCase() : rawKey
        if (!matchedKeys.has(key)) {
          outLines.push(cols2.join(outSep))
        }
      }
    }

    return new ShellCommandOutput(0, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `join: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeSimpleLineFilterCommand(
  cmdName: string,
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let width = cmdName === 'fmt' ? 75 : 80
  let breakAtSpaces = false
  let tabSize = 8
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-s' || a === '--spaces') breakAtSpaces = true
    else if ((a === '-w' || a === '--width') && i + 1 < args.length) width = Math.max(1, Number.parseInt(args[++i], 10) || 80)
    else if (a.startsWith('-w') && a.length > 2) width = Math.max(1, Number.parseInt(a.substring(2), 10) || 80)
    else if ((a === '-t' || a === '--tabs') && i + 1 < args.length) tabSize = Math.max(1, Number.parseInt(args[++i], 10) || 8)
    else if (a === '-a' || a === '--all') { /* unexpand -a */ }
    else if (!a.startsWith('-') || a === '-') files.push(a)
    i++
  }

  try {
    const targets = files.length > 0 ? files : ['-']
    const chunks: string[] = []
    for (let f = 0; f < targets.length; f++) {
      chunks.push(targets[f] === '-' ? stdinData : vfs.readText(targets[f], cwd))
    }
    const text = chunks.join('')
    if (text === '') return new ShellCommandOutput(0, '', '')

    if (cmdName === 'tac') {
      const lines = splitTextLines(text)
      lines.reverse()
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    }

    if (cmdName === 'rev') {
      const hasNl = text.endsWith('\n')
      const lines = splitTextLines(text)
      const out = lines.map((l: string): string => Array.from(l).reverse().join(''))
      return new ShellCommandOutput(0, `${out.join('\n')}${hasNl ? '\n' : ''}`, '')
    }

    if (cmdName === 'expand' || cmdName === 'unexpand') {
      const hasNl = text.endsWith('\n')
      const lines = splitTextLines(text)
      const out = lines.map((line: string): string => {
        if (cmdName === 'expand') {
          let col = 0
          let s = ''
          for (let k = 0; k < line.length; k++) {
            const ch = line.charAt(k)
            if (ch === '\t') {
              const spaces = tabSize - (col % tabSize)
              s += ' '.repeat(spaces)
              col += spaces
            } else {
              s += ch
              col++
            }
          }
          return s
        }
        // unexpand leading/runs of spaces
        const spaceTag = ' '.repeat(tabSize)
        return line.split(spaceTag).join('\t')
      })
      return new ShellCommandOutput(0, `${out.join('\n')}${hasNl ? '\n' : ''}`, '')
    }

    if (cmdName === 'fold') {
      const hasNl = text.endsWith('\n')
      const lines = splitTextLines(text)
      const out: string[] = []
      for (let l = 0; l < lines.length; l++) {
        let rem = lines[l]
        if (rem.length <= width) {
          out.push(rem)
          continue
        }
        while (rem.length > width) {
          let cut = width
          if (breakAtSpaces) {
            const sp = rem.lastIndexOf(' ', width)
            if (sp > 0) cut = sp + 1
          }
          out.push(rem.substring(0, cut))
          rem = rem.substring(cut)
        }
        if (rem.length > 0) out.push(rem)
      }
      return new ShellCommandOutput(0, `${out.join('\n')}${hasNl ? '\n' : ''}`, '')
    }

    // fmt: paragraph word wrapping
    const paragraphs = text.replace(/\r\n/g, '\n').split(/\n\s*\n/)
    const formattedParas: string[] = []
    for (let p = 0; p < paragraphs.length; p++) {
      const words = paragraphs[p].trim().split(/\s+/).filter((w: string): boolean => w !== '')
      if (words.length === 0) continue
      const pLines: string[] = []
      let cur = words[0]
      for (let w = 1; w < words.length; w++) {
        if (cur.length + 1 + words[w].length <= width) {
          cur += ` ${words[w]}`
        } else {
          pLines.push(cur)
          cur = words[w]
        }
      }
      pLines.push(cur)
      formattedParas.push(pLines.join('\n'))
    }
    return new ShellCommandOutput(0, formattedParas.length > 0 ? `${formattedParas.join('\n\n')}\n` : '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `${cmdName}: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeSplitCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let linesPerChunk = 1000
  let bytesPerChunk = 0
  let numericSuffix = false
  let suffixLen = 2
  const positional: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if ((a === '-l' || a === '--lines') && i + 1 < args.length) {
      linesPerChunk = Math.max(1, Number.parseInt(args[++i], 10) || 1000)
      bytesPerChunk = 0
    } else if ((a === '-b' || a === '--bytes') && i + 1 < args.length) {
      bytesPerChunk = Math.max(1, parseDdSizeSpec(args[++i]))
    } else if (a === '-d' || a === '--numeric-suffixes') {
      numericSuffix = true
    } else if ((a === '-a' || a === '--suffix-length') && i + 1 < args.length) {
      suffixLen = Math.max(1, Math.min(8, Number.parseInt(args[++i], 10) || 2))
    } else if (!a.startsWith('-') || a === '-') {
      positional.push(a)
    }
    i++
  }

  const makeSuffix = (idx: number): string => {
    if (numericSuffix) {
      return `${idx}`.padStart(suffixLen, '0')
    }
    let rem = idx
    let s = ''
    for (let k = 0; k < suffixLen; k++) {
      s = String.fromCharCode(97 + (rem % 26)) + s
      rem = Math.floor(rem / 26)
    }
    return s
  }

  try {
    const inTarget = positional.length > 0 ? positional[0] : '-'
    const prefix = positional.length > 1 ? positional[1] : 'x'

    if (bytesPerChunk > 0) {
      const bytes = inTarget === '-' ? latin1PipeToBytes(stdinData) : vfs.readBytes(inTarget, cwd)
      let chunkIdx = 0
      for (let off = 0; off < bytes.byteLength; off += bytesPerChunk) {
        const sub = bytes.subarray(off, Math.min(bytes.byteLength, off + bytesPerChunk))
        vfs.writeBytes(`${prefix}${makeSuffix(chunkIdx++)}`, cwd, sub)
      }
      return new ShellCommandOutput(0, '', '')
    }

    const srcText = inTarget === '-' ? stdinData : vfs.readText(inTarget, cwd)
    const lines = splitTextLines(srcText)
    let chunkIdx = 0
    for (let off = 0; off < lines.length; off += linesPerChunk) {
      const sub = lines.slice(off, off + linesPerChunk)
      vfs.writeText(`${prefix}${makeSuffix(chunkIdx++)}`, cwd, `${sub.join('\n')}\n`, false)
    }
    return new ShellCommandOutput(0, '', '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `split: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

// ============================================================================
// 5. Math & Generators (`bc`, `expr`, `seq`, `shuf`, `yes`)
// ============================================================================

class BcRuntime {
  scale: number = 0
  vars: Map<string, number> = new Map()
  outputs: string[] = []

  constructor(mathLib: boolean) {
    this.scale = mathLib ? 20 : 0
  }

  formatNumber(val: number): string {
    if (!Number.isFinite(val)) return '0'
    if (this.scale <= 0) {
      return `${Math.trunc(val)}`
    }
    const factor = Math.pow(10, Math.min(15, this.scale))
    const rounded = Math.round(val * factor) / factor
    let str = rounded.toFixed(Math.min(15, this.scale))
    if (this.scale > 15) {
      str += '0'.repeat(this.scale - 15)
    }
    // Trim excessive trailing zeros ONLY when result came from float math? Wait: standard bc -l keeps scale digits on division, or for general usability let's trim trailing zeros beyond significant digits if integer-exact, wait: `echo "scale=2; 10/3" | bc` -> `3.33`! `echo "2 + 3" | bc -l` -> `5`!
    // In real GNU bc: `+`, `-` use max(scale(a), scale(b)), `/` uses `scale`! Let's format cleanly: if `this.scale <= 12`, keep `toFixed(this.scale)` when division was used or trim redundant `.00000000000000000000` when `scale === 20` and integer!
    if (this.scale >= 16 && str.includes('.')) {
      str = str.replace(/0+$/, '')
      if (str.endsWith('.')) str = str.substring(0, str.length - 1)
    }
    return str
  }
}

class BcExprParser {
  private src: string
  private pos: number = 0
  private rt: BcRuntime
  usedDivisionOrFunc: boolean = false

  constructor(src: string, rt: BcRuntime) {
    this.src = src
    this.rt = rt
  }

  private skipWs(): void {
    while (this.pos < this.src.length) {
      const c = this.src.charAt(this.pos)
      if (c === ' ' || c === '\t' || c === '\r') {
        this.pos++
      } else if (c === '/' && this.pos + 1 < this.src.length && this.src.charAt(this.pos + 1) === '*') {
        const end = this.src.indexOf('*/', this.pos + 2)
        this.pos = end >= 0 ? end + 2 : this.src.length
      } else if (c === '#') {
        const nl = this.src.indexOf('\n', this.pos)
        this.pos = nl >= 0 ? nl : this.src.length
      } else {
        break
      }
    }
  }

  runAll(): void {
    while (this.pos < this.src.length) {
      this.skipWs()
      if (this.pos >= this.src.length) break
      const ch = this.src.charAt(this.pos)
      if (ch === ';' || ch === '\n') {
        this.pos++
        continue
      }
      if (this.src.startsWith('quit', this.pos) || this.src.startsWith('halt', this.pos)) {
        break
      }
      if (ch === '"') {
        this.pos++
        let s = ''
        while (this.pos < this.src.length && this.src.charAt(this.pos) !== '"') {
          s += this.src.charAt(this.pos++)
        }
        if (this.pos < this.src.length) this.pos++
        this.rt.outputs.push(s)
        continue
      }
      this.usedDivisionOrFunc = false
      const res = this.parseAssign()
      if (res !== null) {
        if (!this.usedDivisionOrFunc && Number.isInteger(res)) {
          this.rt.outputs.push(`${res}\n`)
        } else {
          this.rt.outputs.push(`${this.rt.formatNumber(res)}\n`)
        }
      }
      this.skipWs()
      if (this.pos < this.src.length && (this.src.charAt(this.pos) === ';' || this.src.charAt(this.pos) === '\n')) {
        this.pos++
      }
    }
  }

  private parseAssign(): number | null {
    this.skipWs()
    const save = this.pos
    const idMatch = /^[a-z_][a-z0-9_]*/.exec(this.src.substring(this.pos))
    if (idMatch !== null) {
      const name = idMatch[0]
      this.pos += name.length
      this.skipWs()
      const opMatch = /^(\+=|-=|\*=|\/=|%=|\^=|=)(?!=)/.exec(this.src.substring(this.pos))
      if (opMatch !== null) {
        const op = opMatch[1]
        this.pos += op.length
        const rhs = this.parseOr()
        const prev = name === 'scale' ? this.rt.scale : (this.rt.vars.get(name) ?? 0)
        let next = rhs
        if (op === '+=') next = prev + rhs
        else if (op === '-=') next = prev - rhs
        else if (op === '*=') next = prev * rhs
        else if (op === '/=') next = rhs === 0 ? 0 : prev / rhs
        else if (op === '%=') next = rhs === 0 ? 0 : prev % rhs
        else if (op === '^=') next = Math.pow(prev, rhs)
        if (name === 'scale') {
          this.rt.scale = Math.max(0, Math.min(60, Math.floor(next)))
        } else {
          this.rt.vars.set(name, next)
        }
        return null
      }
      this.pos = save
    }
    return this.parseOr()
  }

  private parseOr(): number {
    let v = this.parseAnd()
    while (true) {
      this.skipWs()
      if (this.src.startsWith('||', this.pos)) {
        this.pos += 2
        const r = this.parseAnd()
        v = (v !== 0 || r !== 0) ? 1 : 0
      } else {
        break
      }
    }
    return v
  }

  private parseAnd(): number {
    let v = this.parseCompare()
    while (true) {
      this.skipWs()
      if (this.src.startsWith('&&', this.pos)) {
        this.pos += 2
        const r = this.parseCompare()
        v = (v !== 0 && r !== 0) ? 1 : 0
      } else {
        break
      }
    }
    return v
  }

  private parseCompare(): number {
    let v = this.parseAdd()
    this.skipWs()
    const m = /^(==|!=|<=|>=|<|>)/.exec(this.src.substring(this.pos))
    if (m !== null) {
      const op = m[1]
      this.pos += op.length
      const r = this.parseAdd()
      if (op === '==') return v === r ? 1 : 0
      if (op === '!=') return v !== r ? 1 : 0
      if (op === '<=') return v <= r ? 1 : 0
      if (op === '>=') return v >= r ? 1 : 0
      if (op === '<') return v < r ? 1 : 0
      return v > r ? 1 : 0
    }
    return v
  }

  private parseAdd(): number {
    let v = this.parseMul()
    while (true) {
      this.skipWs()
      const ch = this.src.charAt(this.pos)
      if ((ch === '+' && this.src.charAt(this.pos + 1) !== '+') ||
        (ch === '-' && this.src.charAt(this.pos + 1) !== '-')) {
        this.pos++
        const r = this.parseMul()
        v = ch === '+' ? v + r : v - r
      } else {
        break
      }
    }
    return v
  }

  private parseMul(): number {
    let v = this.parsePow()
    while (true) {
      this.skipWs()
      const ch = this.src.charAt(this.pos)
      if (ch === '*' || ch === '/' || ch === '%') {
        this.pos++
        const r = this.parsePow()
        if (ch === '*') {
          v = v * r
        } else if (ch === '/') {
          if (r === 0) throw new Error('Runtime error (func=(main)): Divide by zero')
          this.usedDivisionOrFunc = true
          if (this.rt.scale === 0) v = Math.trunc(v / r)
          else v = v / r
        } else {
          if (r === 0) throw new Error('Runtime error: Modulo by zero')
          v = this.rt.scale === 0 ? (Math.trunc(v) % Math.trunc(r)) : (v % r)
        }
      } else {
        break
      }
    }
    return v
  }

  private parsePow(): number {
    const base = this.parseUnary()
    this.skipWs()
    if (this.src.charAt(this.pos) === '^') {
      this.pos++
      const exp = this.parsePow()
      return Math.pow(base, exp)
    }
    return base
  }

  private parseUnary(): number {
    this.skipWs()
    const ch = this.src.charAt(this.pos)
    if (ch === '-') {
      this.pos++
      return -this.parseUnary()
    }
    if (ch === '+') {
      this.pos++
      return this.parseUnary()
    }
    if (ch === '!') {
      this.pos++
      return this.parseUnary() === 0 ? 1 : 0
    }
    return this.parsePrimary()
  }

  private parsePrimary(): number {
    this.skipWs()
    if (this.src.charAt(this.pos) === '(') {
      this.pos++
      const v = this.parseOr()
      this.skipWs()
      if (this.src.charAt(this.pos) === ')') this.pos++
      return v
    }
    const numM = /^(?:[0-9]+\.?[0-9]*|\.[0-9]+)/.exec(this.src.substring(this.pos))
    if (numM !== null) {
      this.pos += numM[0].length
      if (numM[0].includes('.')) this.usedDivisionOrFunc = true
      return Number.parseFloat(numM[0])
    }
    const idM = /^[a-z_][a-z0-9_]*/.exec(this.src.substring(this.pos))
    if (idM !== null) {
      const name = idM[0]
      this.pos += name.length
      this.skipWs()
      if (this.src.charAt(this.pos) === '(') {
        this.pos++
        const arg = this.parseOr()
        this.skipWs()
        if (this.src.charAt(this.pos) === ')') this.pos++
        this.usedDivisionOrFunc = true
        if (name === 'sqrt') return Math.sqrt(arg)
        if (name === 's' || name === 'sin') return Math.sin(arg)
        if (name === 'c' || name === 'cos') return Math.cos(arg)
        if (name === 'a' || name === 'atan') return Math.atan(arg)
        if (name === 'l' || name === 'ln' || name === 'log') return Math.log(arg)
        if (name === 'e' || name === 'exp') return Math.exp(arg)
        if (name === 'abs') return Math.abs(arg)
        if (name === 'length') return `${Math.trunc(Math.abs(arg))}`.length
        throw new Error(`未知函数 '${name}()'`)
      }
      if (name === 'scale') return this.rt.scale
      if (name === 'pi') { this.usedDivisionOrFunc = true; return Math.PI }
      return this.rt.vars.get(name) ?? 0
    }
    return 0
  }
}

export function executeBcCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let mathLib = false
  const files: string[] = []
  for (let i = 0; i < args.length; i++) {
    const a = args[i]
    if (a === '-l' || a === '--mathlib') mathLib = true
    else if (a === '-q' || a === '--quiet' || a === '-s') { /* ok */ }
    else if (a.startsWith('-') && a.length > 1) {
      for (let k = 1; k < a.length; k++) {
        if (a.charAt(k) === 'l') mathLib = true
      }
    } else {
      files.push(a)
    }
  }

  try {
    const rt = new BcRuntime(mathLib)
    const chunks: string[] = []
    for (let f = 0; f < files.length; f++) {
      chunks.push(vfs.readText(files[f], cwd))
    }
    if (stdinData !== '') chunks.push(stdinData)
    new BcExprParser(chunks.join('\n'), rt).runAll()
    return new ShellCommandOutput(0, rt.outputs.join(''), '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `bc: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeExprCommand(args: string[]): ShellCommandOutput {
  if (args.length === 0) {
    return new ShellCommandOutput(2, '', 'expr: 缺少操作数\n')
  }
  let pos = 0
  const peek = (): string | undefined => (pos < args.length ? args[pos] : undefined)
  const next = (): string => args[pos++]

  const isInt = (s: string): boolean => /^-?[0-9]+$/.test(s.trim())

  const parsePrimary = (): string => {
    const t = peek()
    if (t === undefined) throw new Error('语法错误')
    if (t === '(') {
      next()
      const v = parseOr()
      if (peek() === ')') next()
      return v
    }
    if (t === '+') {
      next()
      return next() ?? ''
    }
    if (t === 'length') {
      next()
      return `${(next() ?? '').length}`
    }
    if (t === 'substr') {
      next()
      const str = next() ?? ''
      const p = Math.max(1, Number.parseInt(next() ?? '1', 10) || 1)
      const len = Math.max(0, Number.parseInt(next() ?? '0', 10) || 0)
      return str.substring(p - 1, p - 1 + len)
    }
    if (t === 'index') {
      next()
      const str = next() ?? ''
      const chars = next() ?? ''
      for (let i = 0; i < str.length; i++) {
        if (chars.includes(str.charAt(i))) return `${i + 1}`
      }
      return '0'
    }
    if (t === 'match') {
      next()
      const str = next() ?? ''
      const pat = next() ?? ''
      const m = new RegExp(`^${pat}`).exec(str)
      if (m === null) return m === null && pat.includes('(') ? '' : '0'
      return m.length > 1 ? (m[1] ?? '') : `${m[0].length}`
    }
    return next()
  }

  const parseColon = (): string => {
    let left = parsePrimary()
    while (peek() === ':') {
      next()
      const pat = parsePrimary()
      const m = new RegExp(`^${pat}`).exec(left)
      if (m === null) {
        left = pat.includes('(') ? '' : '0'
      } else {
        left = m.length > 1 ? (m[1] ?? '') : `${m[0].length}`
      }
    }
    return left
  }

  const parseMul = (): string => {
    let left = parseColon()
    while (peek() === '*' || peek() === '/' || peek() === '%') {
      const op = next()
      const right = parseColon()
      const a = Number.parseInt(left, 10)
      const b = Number.parseInt(right, 10)
      if (Number.isNaN(a) || Number.isNaN(b)) throw new Error('非整数参数')
      if ((op === '/' || op === '%') && b === 0) throw new Error('除以零')
      if (op === '*') left = `${a * b}`
      else if (op === '/') left = `${Math.trunc(a / b)}`
      else left = `${a % b}`
    }
    return left
  }

  const parseAdd = (): string => {
    let left = parseMul()
    while (peek() === '+' || peek() === '-') {
      const op = next()
      const right = parseMul()
      const a = Number.parseInt(left, 10)
      const b = Number.parseInt(right, 10)
      if (Number.isNaN(a) || Number.isNaN(b)) throw new Error('非整数参数')
      left = op === '+' ? `${a + b}` : `${a - b}`
    }
    return left
  }

  const parseCmp = (): string => {
    let left = parseAdd()
    const cmpOps: string[] = ['=', '==', '!=', '<', '<=', '>', '>=']
    while (peek() !== undefined && cmpOps.includes(peek()!)) {
      const op = next()
      const right = parseAdd()
      let ok = false
      if (isInt(left) && isInt(right)) {
        const a = Number.parseInt(left, 10)
        const b = Number.parseInt(right, 10)
        if (op === '=' || op === '==') ok = a === b
        else if (op === '!=') ok = a !== b
        else if (op === '<') ok = a < b
        else if (op === '<=') ok = a <= b
        else if (op === '>') ok = a > b
        else ok = a >= b
      } else {
        if (op === '=' || op === '==') ok = left === right
        else if (op === '!=') ok = left !== right
        else if (op === '<') ok = left < right
        else if (op === '<=') ok = left <= right
        else if (op === '>') ok = left > right
        else ok = left >= right
      }
      left = ok ? '1' : '0'
    }
    return left
  }

  const parseAnd = (): string => {
    let left = parseCmp()
    while (peek() === '&') {
      next()
      const right = parseCmp()
      const lTrue = left !== '' && left !== '0'
      const rTrue = right !== '' && right !== '0'
      left = (lTrue && rTrue) ? left : '0'
    }
    return left
  }

  const parseOr = (): string => {
    let left = parseAnd()
    while (peek() === '|') {
      next()
      const right = parseAnd()
      const lTrue = left !== '' && left !== '0'
      const rTrue = right !== '' && right !== '0'
      left = lTrue ? left : (rTrue ? right : '0')
    }
    return left
  }

  try {
    const val = parseOr()
    const isNullOrZero = val === '' || val === '0'
    return new ShellCommandOutput(isNullOrZero ? 1 : 0, `${val}\n`, '')
  } catch (e) {
    return new ShellCommandOutput(2, '', `expr: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeSeqCommand(args: string[]): ShellCommandOutput {
  let sep = '\n'
  let equalWidth = false
  const nums: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if ((a === '-s' || a === '--separator') && i + 1 < args.length) sep = args[++i]
    else if (a === '-w' || a === '--equal-width') equalWidth = true
    else if ((a === '-f' || a === '--format') && i + 1 < args.length) i++
    else nums.push(a)
    i++
  }

  if (nums.length === 0 || nums.length > 3) {
    return new ShellCommandOutput(1, '', '用法: seq [-w] [-s SEP] [FIRST [INCREMENT]] LAST\n')
  }

  const first = nums.length >= 2 ? Number.parseFloat(nums[0]) : 1
  const step = nums.length === 3 ? Number.parseFloat(nums[1]) : 1
  const last = Number.parseFloat(nums[nums.length - 1])
  if (Number.isNaN(first) || Number.isNaN(step) || Number.isNaN(last) || step === 0) {
    return new ShellCommandOutput(1, '', 'seq: 无效的数字参数\n')
  }

  const decPlaces = (s: string): number => {
    const dot = s.indexOf('.')
    return dot >= 0 ? s.length - dot - 1 : 0
  }
  const precision = Math.max(decPlaces(nums[0]), nums.length === 3 ? decPlaces(nums[1]) : 0, decPlaces(nums[nums.length - 1]))
  const out: string[] = []
  const maxItems = 100000
  let cur = first
  while ((step > 0 ? cur <= last + 1e-12 : cur >= last - 1e-12) && out.length < maxItems) {
    out.push(precision > 0 ? cur.toFixed(precision) : `${Math.round(cur)}`)
    cur += step
  }

  if (equalWidth && out.length > 0) {
    let maxW = 0
    for (let k = 0; k < out.length; k++) {
      if (out[k].length > maxW) maxW = out[k].length
    }
    for (let k = 0; k < out.length; k++) {
      if (out[k].startsWith('-')) {
        out[k] = `-${out[k].substring(1).padStart(maxW - 1, '0')}`
      } else {
        out[k] = out[k].padStart(maxW, '0')
      }
    }
  }

  return new ShellCommandOutput(0, out.length > 0 ? `${out.join(sep)}\n` : '', '')
}

export function executeShufCommand(
  args: string[],
  stdinData: string,
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  let count = -1
  let echoMode = false
  let rangeSpec = ''
  let outPath = ''
  const rest: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '-e' || a === '--echo') echoMode = true
    else if ((a === '-n' || a === '--head-count') && i + 1 < args.length) count = Math.max(0, Number.parseInt(args[++i], 10) || 0)
    else if ((a === '-i' || a === '--input-range') && i + 1 < args.length) rangeSpec = args[++i]
    else if ((a === '-o' || a === '--output') && i + 1 < args.length) outPath = args[++i]
    else rest.push(a)
    i++
  }

  try {
    let items: string[] = []
    if (echoMode) {
      items = rest.slice()
    } else if (rangeSpec !== '') {
      const dash = rangeSpec.indexOf('-')
      const lo = Number.parseInt(rangeSpec.substring(0, dash), 10)
      const hi = Number.parseInt(rangeSpec.substring(dash + 1), 10)
      if (Number.isNaN(lo) || Number.isNaN(hi) || hi < lo || hi - lo > 100000) {
        return new ShellCommandOutput(1, '', `shuf: 无效的范围 '${rangeSpec}'\n`)
      }
      for (let v = lo; v <= hi; v++) items.push(`${v}`)
    } else if (rest.length > 0 && rest[0] !== '-') {
      items = splitTextLines(vfs.readText(rest[0], cwd))
    } else {
      items = splitTextLines(stdinData)
    }

    for (let k = items.length - 1; k > 0; k--) {
      const j = Math.floor(Math.random() * (k + 1))
      const tmp = items[k]
      items[k] = items[j]
      items[j] = tmp
    }

    if (count >= 0 && count < items.length) {
      items = items.slice(0, count)
    }
    const text = items.length > 0 ? `${items.join('\n')}\n` : ''
    if (outPath !== '') {
      vfs.writeText(outPath, cwd, text, false)
      return new ShellCommandOutput(0, '', '')
    }
    return new ShellCommandOutput(0, text, '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `shuf: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}

export function executeYesCommand(args: string[]): ShellCommandOutput {
  const phrase = args.length > 0 ? args.join(' ') : 'y'
  const line = `${phrase}\n`
  return new ShellCommandOutput(0, line.repeat(2048), '')
}

// ============================================================================
// 6. Path, Filesystem & System Inspection Utilities
// ============================================================================

export function executePathUtilityCommand(
  cmdName: string,
  args: string[],
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  if (cmdName === 'basename') {
    let multiple = false
    let suffix = ''
    const pos: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-a' || a === '--multiple') multiple = true
      else if ((a === '-s' || a === '--suffix') && i + 1 < args.length) {
        multiple = true
        suffix = args[++i]
      } else {
        pos.push(a)
      }
      i++
    }
    if (pos.length === 0) return new ShellCommandOutput(1, '', 'basename: 缺少路径参数\n')
    const stripBase = (p: string, sfx: string): string => {
      let clean = p.replace(/\/+$/, '')
      if (clean === '') return '/'
      const slash = clean.lastIndexOf('/')
      let base = slash >= 0 ? clean.substring(slash + 1) : clean
      if (sfx !== '' && base.endsWith(sfx) && base.length > sfx.length) {
        base = base.substring(0, base.length - sfx.length)
      }
      return base
    }
    if (!multiple) {
      const sfx = pos.length > 1 ? pos[1] : suffix
      return new ShellCommandOutput(0, `${stripBase(pos[0], sfx)}\n`, '')
    }
    const lines = pos.map((p: string): string => stripBase(p, suffix))
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  if (cmdName === 'dirname') {
    if (args.length === 0) return new ShellCommandOutput(1, '', 'dirname: 缺少路径参数\n')
    const lines: string[] = []
    for (let i = 0; i < args.length; i++) {
      let clean = args[i].replace(/\/+$/, '')
      if (clean === '') {
        lines.push('/')
        continue
      }
      const slash = clean.lastIndexOf('/')
      if (slash < 0) lines.push('.')
      else if (slash === 0) lines.push('/')
      else lines.push(clean.substring(0, slash))
    }
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  if (cmdName === 'realpath' || cmdName === 'readlink') {
    let canonicalize = cmdName === 'realpath'
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a === '-f' || a === '-e' || a === '-m') canonicalize = true
      else if (!a.startsWith('-')) targets.push(a)
    }
    if (targets.length === 0) return new ShellCommandOutput(1, '', `${cmdName}: 缺少路径参数\n`)
    if (!canonicalize) {
      // Virtual FS has no symlinks that point elsewhere; non-canonical readlink exits 1
      return new ShellCommandOutput(1, '', '')
    }
    const out: string[] = []
    for (let i = 0; i < targets.length; i++) {
      out.push(vfs.resolve(targets[i], cwd).virtualPath)
    }
    return new ShellCommandOutput(0, `${out.join('\n')}\n`, '')
  }

  if (cmdName === 'mktemp') {
    let makeDir = false
    let baseDir = VIRTUAL_TMP_ROOT
    let template = 'tmp.XXXXXX'
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-d' || a === '--directory') makeDir = true
      else if ((a === '-p' || a === '--tmpdir') && i + 1 < args.length) baseDir = args[++i]
      else if (a.startsWith('--tmpdir=')) baseDir = a.substring(9)
      else if (a === '-t') { /* use baseDir */ }
      else if (!a.startsWith('-')) template = a
      i++
    }
    mktempSeq++
    const randPart = `${Date.now().toString(36)}${mktempSeq.toString(36)}`.slice(-6)
    const replaced = template.includes('XXX')
      ? template.replace(/X{3,}/, (m: string): string => (randPart + '000000').substring(0, m.length))
      : `${template}.${randPart}`
    const fullPath = replaced.includes('/') ? replaced : `${baseDir.replace(/\/+$/, '')}/${replaced}`
    try {
      if (makeDir) vfs.mkdir(fullPath, cwd, true)
      else vfs.writeText(fullPath, cwd, '', false)
      const resolved = vfs.resolve(fullPath, cwd).virtualPath
      return new ShellCommandOutput(0, `${resolved}\n`, '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `mktemp: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  if (cmdName === 'rmdir') {
    let parents = false
    let ignoreNonEmpty = false
    const dirs: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a === '-p' || a === '--parents') parents = true
      else if (a === '--ignore-fail-on-non-empty') ignoreNonEmpty = true
      else if (!a.startsWith('-')) dirs.push(a)
    }
    if (dirs.length === 0) return new ShellCommandOutput(1, '', 'rmdir: 缺少目录操作数\n')
    try {
      const removeSingleEmptyDir = (p: string): boolean => {
        if (!vfs.isDirectory(p, cwd)) {
          throw new Error(`${p}: 不是目录或不存在`)
        }
        const items = vfs.listDirectory(p, cwd)
        if (items.length > 0) {
          if (ignoreNonEmpty) return false
          throw new Error(`${p}: 目录非空`)
        }
        vfs.remove(p, cwd, true, false)
        return true
      }
      for (let d = 0; d < dirs.length; d++) {
        let cur = dirs[d].replace(/\/+$/, '')
        if (!removeSingleEmptyDir(cur)) continue
        if (parents) {
          while (cur.includes('/')) {
            const slash = cur.lastIndexOf('/')
            cur = cur.substring(0, slash)
            if (cur === '' || cur === VIRTUAL_WORKSPACE_ROOT || cur === VIRTUAL_TMP_ROOT) break
            if (!removeSingleEmptyDir(cur)) break
          }
        }
      }
      return new ShellCommandOutput(0, '', '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `rmdir: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  if (cmdName === 'chmod') {
    let recursive = false
    let modeSpec = ''
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (modeSpec === '' && (a === '-R' || a === '--recursive')) {
        recursive = true
      } else if (modeSpec === '' && (a === '-f' || a === '-v' || a === '-c')) {
        // compatibility flags
      } else if (modeSpec === '') {
        modeSpec = a
      } else {
        targets.push(a)
      }
    }
    if (modeSpec === '' || targets.length === 0) {
      return new ShellCommandOutput(1, '', '用法: chmod [-R] MODE FILE...\n')
    }
    try {
      for (let i = 0; i < targets.length; i++) {
        vfs.chmod(targets[i], cwd, modeSpec, recursive)
      }
      return new ShellCommandOutput(0, '', '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `chmod: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  if (cmdName === 'chown') {
    return new ShellCommandOutput(0, '', '')
  }

  if (cmdName === 'ln') {
    let force = false
    const pos: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('f')) force = true
      } else {
        pos.push(a)
      }
    }
    if (pos.length < 2) {
      return new ShellCommandOutput(1, '', '用法: ln [-sf] TARGET LINK_NAME\n')
    }
    try {
      const src = pos[0]
      let dst = pos[1]
      if (vfs.isDirectory(dst, cwd)) {
        const baseIdx = src.lastIndexOf('/')
        const base = baseIdx >= 0 ? src.substring(baseIdx + 1) : src
        dst = `${dst.replace(/\/+$/, '')}/${base}`
      }
      if (!force && vfs.exists(dst, cwd)) {
        return new ShellCommandOutput(1, '', `ln: 无法创建链接 '${dst}': 文件已存在\n`)
      }
      const bytes = vfs.readBytes(src, cwd)
      vfs.writeBytes(dst, cwd, bytes)
      const st = vfs.stat(src, cwd)
      if (st !== null && (st.mode & 0o111) !== 0) {
        vfs.chmod(dst, cwd, st.mode.toString(8), false)
      }
      return new ShellCommandOutput(0, '', '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `ln: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  return new ShellCommandOutput(127, '', `${cmdName}: 未实现\n`)
}

function formatHumanBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes}B`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)}K`
  if (bytes < 1024 * 1024 * 1024) return `${(bytes / (1024 * 1024)).toFixed(1)}M`
  return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)}G`
}

function formatDateOutput(now: Date, fmt: string, utc: boolean): string {
  const pad2 = (n: number): string => (n < 10 ? `0${n}` : `${n}`)
  const year = utc ? now.getUTCFullYear() : now.getFullYear()
  const month = (utc ? now.getUTCMonth() : now.getMonth()) + 1
  const day = utc ? now.getUTCDate() : now.getDate()
  const hours = utc ? now.getUTCHours() : now.getHours()
  const mins = utc ? now.getUTCMinutes() : now.getMinutes()
  const secs = utc ? now.getUTCSeconds() : now.getSeconds()
  const dow = utc ? now.getUTCDay() : now.getDay()
  const shortDays: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
  const shortMonths: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

  let out = ''
  let i = 0
  while (i < fmt.length) {
    if (fmt.charAt(i) === '%' && i + 1 < fmt.length) {
      const c = fmt.charAt(i + 1)
      i += 2
      if (c === '%') out += '%'
      else if (c === 'Y') out += `${year}`
      else if (c === 'y') out += `${year % 100}`.padStart(2, '0')
      else if (c === 'm') out += pad2(month)
      else if (c === 'd') out += pad2(day)
      else if (c === 'e') out += `${day}`.padStart(2, ' ')
      else if (c === 'H') out += pad2(hours)
      else if (c === 'I') out += pad2(((hours + 11) % 12) + 1)
      else if (c === 'M') out += pad2(mins)
      else if (c === 'S') out += pad2(secs)
      else if (c === 's') out += `${Math.floor(now.getTime() / 1000)}`
      else if (c === 'N') out += `${now.getMilliseconds()}`.padStart(3, '0') + '000000'
      else if (c === 'F') out += `${year}-${pad2(month)}-${pad2(day)}`
      else if (c === 'T') out += `${pad2(hours)}:${pad2(mins)}:${pad2(secs)}`
      else if (c === 'R') out += `${pad2(hours)}:${pad2(mins)}`
      else if (c === 'a') out += shortDays[dow]
      else if (c === 'b' || c === 'h') out += shortMonths[month - 1]
      else if (c === 'p') out += hours < 12 ? 'AM' : 'PM'
      else if (c === 'Z') out += utc ? 'UTC' : 'CST'
      else if (c === 'z') {
        if (utc) out += '+0000'
        else {
          const offMin = -now.getTimezoneOffset()
          const sign = offMin >= 0 ? '+' : '-'
          const abs = Math.abs(offMin)
          out += `${sign}${pad2(Math.floor(abs / 60))}${pad2(abs % 60)}`
        }
      } else if (c === 'n') out += '\n'
      else if (c === 't') out += '\t'
      else if (c === 'u') out += `${dow === 0 ? 7 : dow}`
      else if (c === 'w') out += `${dow}`
      else out += `%${c}`
    } else {
      out += fmt.charAt(i++)
    }
  }
  return out
}

export async function executeSystemInspectionCommand(
  cmdName: string,
  args: string[],
  vfs: TerminalVirtualFs,
  state: PosixShellState,
  runSubcommand: SubcommandInvoker
): Promise<ShellCommandOutput> {
  const cwd = state.cwd

  if (cmdName === 'uname') {
    let all = false
    let showS = false
    let showN = false
    let showR = false
    let showV = false
    let showM = false
    let showO = false
    if (args.length === 0) showS = true
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a === '--all') all = true
      else if (a === '--kernel-name') showS = true
      else if (a === '--nodename') showN = true
      else if (a === '--kernel-release') showR = true
      else if (a === '--kernel-version') showV = true
      else if (a === '--machine') showM = true
      else if (a === '--operating-system') showO = true
      else if (a.startsWith('-')) {
        for (let k = 1; k < a.length; k++) {
          const c = a.charAt(k)
          if (c === 'a') all = true
          else if (c === 's') showS = true
          else if (c === 'n') showN = true
          else if (c === 'r') showR = true
          else if (c === 'v') showV = true
          else if (c === 'm' || c === 'p' || c === 'i') showM = true
          else if (c === 'o') showO = true
        }
      }
    }
    if (all) {
      return new ShellCommandOutput(0, 'Linux xcube-sandbox 6.6.0-xcube #1 SMP PREEMPT_DYNAMIC aarch64 GNU/Linux\n', '')
    }
    const parts: string[] = []
    if (showS) parts.push('Linux')
    if (showN) parts.push('xcube-sandbox')
    if (showR) parts.push('6.6.0-xcube')
    if (showV) parts.push('#1 SMP PREEMPT_DYNAMIC')
    if (showM) parts.push('aarch64')
    if (showO) parts.push('GNU/Linux')
    return new ShellCommandOutput(0, `${parts.join(' ')}\n`, '')
  }

  if (cmdName === 'hostname') {
    if (args.includes('-i') || args.includes('-I')) return new ShellCommandOutput(0, '127.0.0.1\n', '')
    return new ShellCommandOutput(0, 'xcube-sandbox\n', '')
  }

  if (cmdName === 'arch') {
    return new ShellCommandOutput(0, 'aarch64\n', '')
  }

  if (cmdName === 'nproc') {
    return new ShellCommandOutput(0, '4\n', '')
  }

  if (cmdName === 'id') {
    const nameMode = args.includes('-n')
    if (args.includes('-u')) return new ShellCommandOutput(0, nameMode ? 'sandbox\n' : '1000\n', '')
    if (args.includes('-g') || args.includes('-G')) return new ShellCommandOutput(0, nameMode ? 'sandbox\n' : '1000\n', '')
    return new ShellCommandOutput(0, 'uid=1000(sandbox) gid=1000(sandbox) groups=1000(sandbox)\n', '')
  }

  if (cmdName === 'groups') {
    return new ShellCommandOutput(0, 'sandbox\n', '')
  }

  if (cmdName === 'uptime') {
    const upSec = Math.max(1, Math.floor((Date.now() - BOOT_EPOCH_MS) / 1000))
    const mins = Math.floor(upSec / 60)
    const hrs = Math.floor(mins / 60)
    if (args.includes('-p')) {
      return new ShellCommandOutput(0, `up ${hrs > 0 ? `${hrs} hours, ` : ''}${mins % 60} minutes\n`, '')
    }
    const nowStr = formatDateOutput(new Date(), '%H:%M:%S', false)
    return new ShellCommandOutput(0, ` ${nowStr} up ${mins} min,  1 user,  load average: 0.08, 0.05, 0.01\n`, '')
  }

  if (cmdName === 'lscpu') {
    const info: string[] = [
      'Architecture:            aarch64',
      'CPU op-mode(s):          64-bit',
      'Byte Order:              Little Endian',
      'CPU(s):                  4',
      'Vendor ID:               HarmonyOS-Sandbox',
      'Model name:              XCube Virtual Sandbox CPU (Pyodide WASM / ArkWeb V8)',
      'Thread(s) per core:      1',
      'Core(s) per socket:      4',
      'Socket(s):               1'
    ]
    return new ShellCommandOutput(0, `${info.join('\n')}\n`, '')
  }

  if (cmdName === 'free') {
    const human = args.includes('-h')
    const mega = args.includes('-m')
    const fmt = (kb: number): string => {
      if (human) return formatHumanBytes(kb * 1024).padStart(11, ' ')
      if (mega) return `${Math.round(kb / 1024)}`.padStart(11, ' ')
      return `${kb}`.padStart(11, ' ')
    }
    const rows: string[] = [
      '               total        used        free      shared  buff/cache   available',
      `Mem:     ${fmt(4194304)} ${fmt(917504)} ${fmt(2621440)} ${fmt(16384)} ${fmt(655360)} ${fmt(3145728)}`,
      `Swap:    ${fmt(0)} ${fmt(0)} ${fmt(0)}`
    ]
    return new ShellCommandOutput(0, `${rows.join('\n')}\n`, '')
  }

  if (cmdName === 'df') {
    const human = args.includes('-h')
    const showType = args.includes('-T')
    const wsFiles = vfs.listWorkspaceFiles()
    let wsUsed = 0
    for (let i = 0; i < wsFiles.length; i++) wsUsed += wsFiles[i].size
    const tmpFiles = vfs.snapshotTmpData()
    let tmpUsed = 0
    for (let i = 0; i < tmpFiles.length; i++) tmpUsed += tmpFiles[i].size
    const wsQuota = 64 * 1024 * 1024
    const tmpQuota = 32 * 1024 * 1024

    const fmtSz = (b: number): string => (human ? formatHumanBytes(b) : `${Math.ceil(b / 1024)}`).padStart(9, ' ')
    const pct = (u: number, tot: number): string => `${Math.min(100, Math.ceil((u / tot) * 100))}%`.padStart(5, ' ')
    const typeHdr = showType ? ' Type    ' : ''
    const lines: string[] = [
      `Filesystem    ${typeHdr}     Size      Used     Avail Use% Mounted on`,
      `workspace     ${showType ? ' xcubefs ' : ''}${fmtSz(wsQuota)} ${fmtSz(wsUsed)} ${fmtSz(Math.max(0, wsQuota - wsUsed))} ${pct(wsUsed, wsQuota)} ${VIRTUAL_WORKSPACE_ROOT}`,
      `tmpfs         ${showType ? ' tmpfs   ' : ''}${fmtSz(tmpQuota)} ${fmtSz(tmpUsed)} ${fmtSz(Math.max(0, tmpQuota - tmpUsed))} ${pct(tmpUsed, tmpQuota)} ${VIRTUAL_TMP_ROOT}`,
      `attachments   ${showType ? ' rofs    ' : ''}${fmtSz(0)} ${fmtSz(0)} ${fmtSz(0)}    0% ${VIRTUAL_ATTACHMENTS_ROOT}`,
      `output        ${showType ? ' outfs   ' : ''}${fmtSz(tmpQuota)} ${fmtSz(0)} ${fmtSz(tmpQuota)}    0% ${VIRTUAL_OUTPUT_ROOT}`
    ]
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  if (cmdName === 'du') {
    let human = false
    let summaryOnly = false
    let showAllFiles = false
    let showGrandTotal = false
    let maxDepth = 999
    const targets: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-d' && i + 1 < args.length) maxDepth = Math.max(0, Number.parseInt(args[++i], 10) || 0)
      else if (a.startsWith('--max-depth=')) maxDepth = Math.max(0, Number.parseInt(a.substring(12), 10) || 0)
      else if (a.startsWith('-') && a.length > 1) {
        for (let k = 1; k < a.length; k++) {
          const ch = a.charAt(k)
          if (ch === 'h') human = true
          else if (ch === 's') summaryOnly = true
          else if (ch === 'a') showAllFiles = true
          else if (ch === 'c') showGrandTotal = true
        }
      } else {
        targets.push(a)
      }
      i++
    }
    if (summaryOnly) maxDepth = 0
    if (targets.length === 0) targets.push('.')

    try {
      const outLines: string[] = []
      let grandTotal = 0
      const fmtDu = (bytes: number): string => (human ? formatHumanBytes(bytes) : `${Math.max(1, Math.ceil(bytes / 1024))}`)

      const measure = (p: string, label: string, depth: number): number => {
        const st = vfs.stat(p, cwd)
        if (st === null) throw new Error(`${p}: 没有那个文件或目录`)
        if (!st.isDirectory) {
          if (depth === 0 || (showAllFiles && depth <= maxDepth)) {
            outLines.push(`${fmtDu(st.size)}\t${label}`)
          }
          return st.size
        }
        const children = vfs.listDirectory(st.virtualPath, cwd)
        let sum = 0
        for (let c = 0; c < children.length; c++) {
          const child = children[c]
          const childLabel = label === '.' ? `./${child.name}` : `${label.replace(/\/+$/, '')}/${child.name}`
          sum += measure(child.virtualPath, childLabel, depth + 1)
        }
        if (depth <= maxDepth) {
          outLines.push(`${fmtDu(sum)}\t${label}`)
        }
        return sum
      }

      for (let t = 0; t < targets.length; t++) {
        grandTotal += measure(targets[t], targets[t], 0)
      }
      if (showGrandTotal) {
        outLines.push(`${fmtDu(grandTotal)}\ttotal`)
      }
      return new ShellCommandOutput(0, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `du: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  if (cmdName === 'date') {
    let utc = false
    let rfcMode = false
    let isoMode = ''
    let customSpec = ''
    let fmt = ''

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-u' || a === '--utc' || a === '--universal') utc = true
      else if (a === '-R' || a === '--rfc-email' || a === '--rfc-2822') rfcMode = true
      else if (a === '-I' || a === '--iso-8601') isoMode = 'date'
      else if (a.startsWith('-I')) isoMode = a.substring(2) || 'date'
      else if (a.startsWith('--iso-8601=')) isoMode = a.substring(11)
      else if ((a === '-d' || a === '--date') && i + 1 < args.length) customSpec = args[++i]
      else if (a.startsWith('--date=')) customSpec = a.substring(7)
      else if (a.startsWith('+')) fmt = a.substring(1)
      i++
    }

    let targetDate = new Date()
    if (customSpec !== '') {
      const trimmed = customSpec.trim()
      if (trimmed.startsWith('@')) {
        const sec = Number.parseFloat(trimmed.substring(1))
        if (Number.isNaN(sec)) return new ShellCommandOutput(1, '', `date: 无效的时间戳 '${customSpec}'\n`)
        targetDate = new Date(sec * 1000)
      } else {
        const relMatch = /^([+-]?\d+)\s*(second|min|minute|hour|day|week)s?(?:\s+ago)?$/i.exec(trimmed)
        if (relMatch !== null) {
          let amt = Number.parseInt(relMatch[1], 10)
          if (trimmed.toLowerCase().endsWith('ago') && amt > 0) amt = -amt
          const unit = relMatch[2].toLowerCase()
          let mult = 1000
          if (unit.startsWith('min')) mult = 60 * 1000
          else if (unit.startsWith('hour')) mult = 3600 * 1000
          else if (unit.startsWith('day')) mult = 86400 * 1000
          else if (unit.startsWith('week')) mult = 7 * 86400 * 1000
          targetDate = new Date(Date.now() + amt * mult)
        } else {
          const parsed = Date.parse(trimmed)
          if (Number.isNaN(parsed)) return new ShellCommandOutput(1, '', `date: 无法解析日期 '${customSpec}'\n`)
          targetDate = new Date(parsed)
        }
      }
    }

    if (fmt === '') {
      if (rfcMode) fmt = '%a, %d %b %Y %H:%M:%S %z'
      else if (isoMode === 'seconds') fmt = '%Y-%m-%dT%H:%M:%S%z'
      else if (isoMode !== '') fmt = '%Y-%m-%d'
      else fmt = '%a %b %e %H:%M:%S %Z %Y'
    }
    return new ShellCommandOutput(0, `${formatDateOutput(targetDate, fmt, utc)}\n`, '')
  }

  if (cmdName === 'sleep') {
    if (args.length === 0) return new ShellCommandOutput(1, '', 'sleep: 缺少时间操作数\n')
    let totalMs = 0
    for (let i = 0; i < args.length; i++) {
      const m = /^([0-9]*\.?[0-9]+)(ms|s|m|h)?$/.exec(args[i].trim())
      if (m === null) return new ShellCommandOutput(1, '', `sleep: 无效的时间间隔 '${args[i]}'\n`)
      const val = Number.parseFloat(m[1])
      const u = m[2] ?? 's'
      if (u === 'ms') totalMs += val
      else if (u === 'm') totalMs += val * 60000
      else if (u === 'h') totalMs += val * 3600000
      else totalMs += val * 1000
    }
    const cappedMs = Math.max(0, Math.min(10000, Math.round(totalMs)))
    const stepMs = 50
    let waited = 0
    while (waited < cappedMs) {
      if (state.isCancelled()) {
        return new ShellCommandOutput(130, '', 'sleep: 已取消\n')
      }
      const chunk = Math.min(stepMs, cappedMs - waited)
      await new Promise<void>((resolve) => {
        setTimeout(() => resolve(), chunk)
      })
      waited += chunk
    }
    return new ShellCommandOutput(0, '', '')
  }

  if (cmdName === 'time') {
    let cmdStart = 0
    while (cmdStart < args.length && args[cmdStart] === '-p') cmdStart++
    if (cmdStart >= args.length) {
      return new ShellCommandOutput(0, '', 'real\t0m0.000s\nuser\t0m0.000s\nsys\t0m0.000s\n')
    }
    const t0 = Date.now()
    const res = await runSubcommand(args.slice(cmdStart), '')
    const elapsedSec = ((Date.now() - t0) / 1000).toFixed(3)
    const timing = `\nreal\t0m${elapsedSec}s\nuser\t0m${elapsedSec}s\nsys\t0m0.001s\n`
    return new ShellCommandOutput(res.exitCode, res.stdout, `${res.stderr}${timing}`)
  }

  if (cmdName === 'timeout') {
    let idx = 0
    while (idx < args.length && args[idx].startsWith('-')) {
      if ((args[idx] === '-k' || args[idx] === '-s') && idx + 1 < args.length) idx += 2
      else idx++
    }
    if (idx + 1 >= args.length) {
      return new ShellCommandOutput(125, '', '用法: timeout DURATION COMMAND [ARG...]\n')
    }
    const durSpec = args[idx]
    const subArgv = args.slice(idx + 1)
    const m = /^([0-9]*\.?[0-9]+)(ms|s|m|h)?$/.exec(durSpec)
    if (m === null) {
      return new ShellCommandOutput(125, '', `timeout: 无效的时长 '${durSpec}'\n`)
    }
    const val = Number.parseFloat(m[1])
    const u = m[2] ?? 's'
    const timeoutMs = Math.max(10, Math.min(60000, Math.round(
      u === 'ms' ? val : (u === 'm' ? val * 60000 : (u === 'h' ? val * 3600000 : val * 1000))
    )))

    let timerId = -1
    const timeoutPromise = new Promise<ShellCommandOutput>((resolve) => {
      timerId = setTimeout(() => {
        resolve(new ShellCommandOutput(124, '', ''))
      }, timeoutMs)
    })
    const res = await Promise.race([runSubcommand(subArgv, ''), timeoutPromise])
    if (timerId !== -1) clearTimeout(timerId)
    return res
  }

  if (cmdName === 'ps') {
    const lines: string[] = [
      '  PID TTY          TIME CMD',
      '    1 pts/0    00:00:00 bash',
      '   12 pts/0    00:00:00 pyodide-worker',
      '   42 pts/0    00:00:00 ps'
    ]
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  if (cmdName === 'top') {
    const nowStr = formatDateOutput(new Date(), '%H:%M:%S', false)
    const lines: string[] = [
      `top - ${nowStr} up 1 min,  1 user,  load average: 0.08, 0.05, 0.01`,
      'Tasks:   3 total,   1 running,   2 sleeping,   0 stopped,   0 zombie',
      'MiB Mem :   4096.0 total,   2560.0 free,    896.0 used,    640.0 buff/cache',
      '',
      '  PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND',
      '    1 sandbox   20   0   16.0m   4.2m   2.8m S   0.0   0.1   0:00.05 bash',
      '   12 sandbox   20   0  256.0m  64.0m  18.0m S   0.2   1.5   0:00.40 pyodide-v8',
      '   43 sandbox   20   0    8.0m   2.1m   1.5m R   0.1   0.1   0:00.01 top'
    ]
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  if (cmdName === 'jobs') {
    return new ShellCommandOutput(0, '', '')
  }

  if (cmdName === 'kill') {
    if (args.includes('-l')) {
      return new ShellCommandOutput(0, '1) SIGHUP  2) SIGINT  9) SIGKILL  15) SIGTERM\n', '')
    }
    return new ShellCommandOutput(1, '', 'kill: 沙箱终端无驻留后台守护进程可终止\n')
  }

  return new ShellCommandOutput(127, '', `${cmdName}: 未找到命令\n`)
}

export function isSupportedDevToolBinary(name: string): boolean {
  return SUPPORTED_VIRTUAL_BINARIES.includes(name)
}
