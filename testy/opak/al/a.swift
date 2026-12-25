import Foundation
// Ruší sa `async let`, na ktorého výsledok sa už čakalo v n-tici?
func work(_ n: Int, _ v: Int?) async -> Int? {
    await withTaskCancellationHandler { try? await Task.sleep(nanoseconds: UInt64(n) * 20_000_000); return v } onCancel: { print("zrusene", n) }
}
func tuple() async -> Int? {
    async let a = work(1, 1)
    async let b = work(2, 2)
    async let c = work(3, nil)
    async let d = work(6, 4)
    guard case let (x?, y?, z?, w?) = await (a, b, c, d) else { return nil }
    return x + y + z + w
}
func separate() async -> Int? {
    async let a = work(1, 1)
    async let c = work(3, nil)
    async let d = work(6, 4)
    let r = await (a, c, d)
    guard let x = r.0, let z = r.1, let w = r.2 else { return nil }
    return x + z + w
}
print("n-tica v guard case"); _ = await tuple(); print("n-tica do premennej"); _ = await separate(); print("koniec")
