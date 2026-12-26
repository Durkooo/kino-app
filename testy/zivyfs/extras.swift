import Foundation
import FoundationNetworking
/// Umelý iCloud: každé zariadenie má vlastnú kópiu, `sync` ich vymieňa po kľúčoch (platí celý kľúč, ako naozaj).
final class Cloud { var data: [String: (value: Any, version: Int)] = [:]; var version = 0 }
final class NSUbiquitousKeyValueStore: NSObject, @unchecked Sendable {
  nonisolated(unsafe) static var `default` = NSUbiquitousKeyValueStore()
  static let didChangeExternallyNotification = Notification.Name("x")
  var local: [String: Any] = [:], pending = Set<String>(), seen: [String: Int] = [:], writes = 0
  @discardableResult func synchronize() -> Bool { true }
  func array(forKey k: String) -> [Any]? { local[k] as? [Any] }
  func data(forKey k: String) -> Data? { local[k] as? Data }
  func string(forKey k: String) -> String? { local[k] as? String }
  func set(_ v: Any?, forKey k: String) { local[k] = v; pending.insert(k); writes += 1 }
  func removeObject(forKey k: String) { local[k] = nil; pending.insert(k) }
  /// `loses` = moje neodoslané zmeny prehrajú, ak je v oblaku niečo, čo som ešte nevidel.
  func sync(_ c: Cloud, loses: Bool = false) -> Bool {
    for k in pending {
      if loses, let r = c.data[k], r.version > (seen[k] ?? 0) { continue }
      c.version += 1; c.data[k] = (local[k] as Any, c.version); seen[k] = c.version
    }
    pending = []
    var changed = false
    for (k, r) in c.data where r.version > (seen[k] ?? 0) { local[k] = r.value; seen[k] = r.version; changed = true }
    return changed
  }
}
enum TestDefaults { nonisolated(unsafe) static var current = UserDefaults(suiteName: "t0")! }
/// Umelý server pošle len kúsok, preto sa dá prečítať naraz.
struct DataBytes: AsyncSequence { typealias Element = UInt8
  struct AsyncIterator: AsyncIteratorProtocol { var i = 0; let data: [UInt8]; mutating func next() async throws -> UInt8? { guard i < data.count else { return nil }; i += 1; return data[i - 1] } }
  struct Job { func cancel() {} }
  let task = Job()
  let data: [UInt8]
  func makeAsyncIterator() -> AsyncIterator { AsyncIterator(data: data) } }
extension URLSession { func bytes(for r: URLRequest) async throws -> (DataBytes, URLResponse) { let (d, resp) = try await dataL(for: r); return (DataBytes(data: Array(d)), resp) } }
