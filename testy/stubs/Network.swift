import Foundation
import Dispatch
public enum NWError: Error { case posix(Int32) }
public class NWParameters { public init() {}; public class var tcp: NWParameters { NWParameters() }; public var allowLocalEndpointReuse = false }
public enum NWEndpoint { public struct Port: Hashable { public init?(rawValue: UInt16) {}; public static let any = Port(rawValue: 0)! } }
public final class NWListener {
    public enum State { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    public init(using: NWParameters, on: NWEndpoint.Port = .any) throws {}
    public var stateUpdateHandler: (@Sendable (State) -> Void)?
    public var newConnectionHandler: (@Sendable (NWConnection) -> Void)?
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
}
public final class NWConnection: @unchecked Sendable {
    public class ContentContext { public static let defaultMessage = ContentContext() }
    public enum SendCompletion { case contentProcessed(@Sendable (NWError?) -> Void), idempotent }
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
    public func receive(minimumIncompleteLength: Int, maximumLength: Int, completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {}
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage, isComplete: Bool = true, completion: SendCompletion) {}
}
public struct NWPath: Sendable {
    public enum Status: Sendable { case satisfied, unsatisfied, requiresConnection }
    public var status: Status { .satisfied }
    public enum InterfaceType: Sendable { case other, wifi, cellular, wiredEthernet, loopback }
    public func usesInterfaceType(_ t: InterfaceType) -> Bool { false }
}
public final class NWPathMonitor: @unchecked Sendable {
    public init() {}
    public var currentPath: NWPath { NWPath() }
    public func start(queue: DispatchQueue) {}
    public func cancel() {}
}
