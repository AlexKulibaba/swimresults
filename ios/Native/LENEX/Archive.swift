import Compression
import Foundation

/// LXF is a ZIP containing a .lef member. Read its directory so ZIPs with data descriptors work too.
func extractLEF(_ data: Data) throws -> Data {
  let bad = CocoaError(.fileReadCorruptFile)
  func word(_ i: Int) -> Int { Int(data[i]) | Int(data[i + 1]) << 8 }
  func dword(_ i: Int) -> Int { word(i) | word(i + 2) << 16 }
  guard data.count >= 22 else { throw bad }
  guard
    let end = stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1).first(
      where: { dword($0) == 0x0605_4b50 && $0 + 22 + word($0 + 20) == data.count })
  else { throw bad }
  var i = dword(end + 16)
  for _ in 0..<word(end + 10) {
    guard i + 46 <= end, dword(i) == 0x0201_4b50 else { throw bad }
    let n = word(i + 28)
    let next = i + 46 + n + word(i + 30) + word(i + 32)
    guard next <= end else { throw bad }
    defer { i = next }
    guard String(decoding: data[i + 46..<i + 46 + n], as: UTF8.self).lowercased().hasSuffix(".lef")
    else { continue }
    let offset = dword(i + 42)
    let size = dword(i + 24)
    let packed = dword(i + 20)
    let method = word(i + 10)
    guard word(i + 8) & 1 == 0, offset + 30 <= data.count, dword(offset) == 0x0403_4b50, size > 0,
      size <= 128 * 1024 * 1024
    else { throw bad }
    let start = offset + 30 + word(offset + 26) + word(offset + 28)
    guard packed > 0, start + packed <= data.count else { throw bad }
    let bytes = data.subdata(in: start..<start + packed)
    if method == 0, packed == size { return bytes }
    guard method == 8 else { throw bad }
    var result = Data(count: size + 1)
    let decoded = result.withUnsafeMutableBytes { dest in
      bytes.withUnsafeBytes { src in
        compression_decode_buffer(
          dest.bindMemory(to: UInt8.self).baseAddress!, size + 1,
          src.bindMemory(to: UInt8.self).baseAddress!, packed, nil, COMPRESSION_ZLIB)
      }
    }
    guard decoded == size else { throw bad }
    result.removeLast()
    return result
  }
  throw bad
}
