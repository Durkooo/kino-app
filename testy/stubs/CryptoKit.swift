import Foundation
public struct SHA256Digest: Sequence { public func makeIterator() -> AnyIterator<UInt8> { AnyIterator { nil } } }
public protocol HashFunction {}
public struct SHA256: HashFunction { public static func hash<D: DataProtocol>(data: D) -> SHA256Digest { SHA256Digest() } }
public struct SymmetricKey {}
public struct SharedSecret {
    public func hkdfDerivedSymmetricKey<H: HashFunction, Salt: DataProtocol, SI: DataProtocol>(using: H.Type, salt: Salt, sharedInfo: SI, outputByteCount: Int) -> SymmetricKey { SymmetricKey() }
}
public enum P256 { public enum KeyAgreement {
    public struct PublicKey { public init<B: ContiguousBytes>(x963Representation: B) throws {}; public var x963Representation: Data { Data() } }
    public struct PrivateKey { public init(compactRepresentable: Bool = true) {}; public var publicKey: PublicKey { fatalError() }; public func sharedSecretFromKeyAgreement(with: PublicKey) throws -> SharedSecret { SharedSecret() } }
} }
public enum AES { public enum GCM {
    public struct Nonce {}
    public struct SealedBox { public var combined: Data? { nil } }
    public static func seal<P: DataProtocol>(_ message: P, using: SymmetricKey, nonce: Nonce? = nil) throws -> SealedBox { SealedBox() }
} }
public enum Insecure {
    public struct MD5Digest: Sequence { public func makeIterator() -> AnyIterator<UInt8> { AnyIterator { nil } } }
    public struct MD5: HashFunction { public static func hash<D: DataProtocol>(data: D) -> MD5Digest { MD5Digest() } }
    public struct SHA1Digest: Sequence { public func makeIterator() -> AnyIterator<UInt8> { AnyIterator { nil } } }
    public struct SHA1: HashFunction { public static func hash<D: DataProtocol>(data: D) -> SHA1Digest { SHA1Digest() } }
}
