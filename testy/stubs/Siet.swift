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
