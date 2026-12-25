public final class AnyCancellable { public func cancel() {} }
public protocol ObservableObject: AnyObject {}
@propertyWrapper public struct Published<Value> {
    public init(wrappedValue: Value) { v = wrappedValue }
    public init(initialValue: Value) { v = initialValue }
    var v: Value
    public var wrappedValue: Value { get { v } set { v = newValue } }
    public struct Publisher { public func sink(receiveValue: @escaping (Value) -> Void) -> AnyCancellable { AnyCancellable() } }
    public var projectedValue: Publisher { Publisher() }
}
