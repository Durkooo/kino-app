import Foundation
import FoundationNetworking
// Len pre skúšky na Linuxe: URLSessionTask.cancel() tu uviazne, keď otázka práve dobieha (zámok úlohy proti frontu
// swift-corelibs-foundation; na zariadeniach Apple je iná knižnica). Otázka preto dobehne a zrušenie sa ohlási až potom.
extension URLSession {
    func dataL(from url: URL) async throws -> (Data, URLResponse) { try await dataL(for: URLRequest(url: url)) }
    func dataL(for request: URLRequest) async throws -> (Data, URLResponse) {
        let work = Task { try await self.data(for: request) }
        let r = try await work.value
        try Task.checkCancellation()
        return r
    }
}
// Druh pripojenia v skúškach určuje skúška sama (Network na Linuxe nie je).
extension ConnectionSpeed.Link { nonisolated(unsafe) static var test: ConnectionSpeed.Link?; static var current: ConnectionSpeed.Link? { test } }
// CryptoKit na Linuxe nie je. Skutočný výpočet, overuje ho skúška podľa openssl.
enum Insecure {
  fileprivate static func blocks(_ d: Data, big: Bool) -> [[UInt32]] {
    var b = [UInt8](d)
    let bits = UInt64(b.count) * 8
    b.append(0x80)
    while b.count % 64 != 56 { b.append(0) }
    for i in 0..<8 { let shift: Int = big ? 56 - 8 * i : 8 * i; b.append(UInt8(truncatingIfNeeded: bits >> UInt64(shift))) }
    var out: [[UInt32]] = []
    var o = 0
    while o < b.count {
      var m: [UInt32] = []
      for w in 0..<16 {
        var v: UInt32 = 0
        for k in 0..<4 { let shift: Int = big ? 24 - 8 * k : 8 * k; let x = UInt32(b[o + w * 4 + k]); v |= x << UInt32(shift) }
        m.append(v)
      }
      out.append(m)
      o += 64
    }
    return out
  }
  fileprivate static func rol(_ x: UInt32, _ n: UInt32) -> UInt32 { let a = x << n, b = x >> (32 - n); return a | b }
  fileprivate static func bytes(_ h: [UInt32], big: Bool) -> [UInt8] {
    var out: [UInt8] = []
    for v in h { for k in 0..<4 { let shift: Int = big ? 24 - 8 * k : 8 * k; out.append(UInt8(truncatingIfNeeded: v >> UInt32(shift))) } }
    return out
  }
  enum MD5 {
    private static let K: [UInt32] = (0..<64).map { (i: Int) -> UInt32 in let x: Double = sin(Double(i + 1)); return UInt32(abs(x) * 4294967296.0) }
    private static let R: [[UInt32]] = [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]]
    static func hash(data: Data) -> [UInt8] {
      var h: [UInt32] = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476]
      for m in Insecure.blocks(data, big: false) {
        var a = h[0], b = h[1], c = h[2], d = h[3]
        for i in 0..<64 {
          var f: UInt32, g: Int
          switch i / 16 {
          case 0: f = b & c; f |= ~b & d; g = i
          case 1: f = d & b; f |= ~d & c; g = (5 * i + 1) % 16
          case 2: f = b ^ c; f ^= d; g = (3 * i + 5) % 16
          default: f = b | ~d; f ^= c; g = 7 * i % 16
          }
          var sum = a &+ f; sum = sum &+ K[i]; sum = sum &+ m[g]
          let t = d; d = c; c = b; b = b &+ Insecure.rol(sum, R[i / 16][i % 4]); a = t
        }
        h[0] = h[0] &+ a; h[1] = h[1] &+ b; h[2] = h[2] &+ c; h[3] = h[3] &+ d
      }
      return Insecure.bytes(h, big: false)
    }
  }
  enum SHA1 {
    static func hash(data: Data) -> [UInt8] {
      var h: [UInt32] = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0]
      for m in Insecure.blocks(data, big: true) {
        var w = m
        for i in 16..<80 { var x = w[i - 3] ^ w[i - 8]; x ^= w[i - 14]; x ^= w[i - 16]; w.append(Insecure.rol(x, 1)) }
        var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4]
        for i in 0..<80 {
          var f: UInt32, k: UInt32
          switch i / 20 {
          case 0: f = b & c; f |= ~b & d; k = 0x5A827999
          case 1: f = b ^ c; f ^= d; k = 0x6ED9EBA1
          case 2: f = b & c; f |= b & d; f |= c & d; k = 0x8F1BBCDC
          default: f = b ^ c; f ^= d; k = 0xCA62C1D6
          }
          var t = Insecure.rol(a, 5) &+ f; t = t &+ e; t = t &+ k; t = t &+ w[i]
          e = d; d = c; c = Insecure.rol(b, 30); b = a; a = t
        }
        h[0] = h[0] &+ a; h[1] = h[1] &+ b; h[2] = h[2] &+ c; h[3] = h[3] &+ d; h[4] = h[4] &+ e
      }
      return Insecure.bytes(h, big: true)
    }
  }
}
