import Foundation
import FoundationNetworking
final class NSUbiquitousKeyValueStore: NSObject, @unchecked Sendable {
  static let `default` = NSUbiquitousKeyValueStore()
  static let didChangeExternallyNotification = Notification.Name("x")
  @discardableResult func synchronize() -> Bool { true }
  func array(forKey: String) -> [Any]? { nil }; func data(forKey: String) -> Data? { nil }; func string(forKey: String) -> String? { nil }
  func set(_ v: Any?, forKey: String) {}; func removeObject(forKey: String) {}
}
struct FakeBytes: AsyncSequence { typealias Element = UInt8
  struct AsyncIterator: AsyncIteratorProtocol { mutating func next() async throws -> UInt8? { nil } }
  let task: URLSessionDataTask
  func makeAsyncIterator() -> AsyncIterator { AsyncIterator() } }
extension URLSession { func bytes(for r: URLRequest) async throws -> (FakeBytes, URLResponse) { fatalError() } }

func sysctlbyname(_ n: String, _ p: UnsafeMutableRawPointer?, _ s: UnsafeMutablePointer<Int>?, _ q: UnsafeMutableRawPointer?, _ r: Int) -> Int32 { 0 }
