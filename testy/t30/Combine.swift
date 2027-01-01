/// Na rozdiel od spoločnej náhrady naozaj hlási zmeny: hneď po prihlásení a potom tesne pred každou.
public final class AnyCancellable { public func cancel() {} }
public protocol ObservableObject: AnyObject {}
public final class ObservableObjectPublisher { public func send() {} }
extension ObservableObject { public var objectWillChange: ObservableObjectPublisher { ObservableObjectPublisher() } }
public final class PublishedBox<Value> { var v: Value; var subs: [(Value) -> Void] = []; init(_ v: Value) { self.v = v } }
@propertyWrapper public struct Published<Value> {
    let box: PublishedBox<Value>
    public init(wrappedValue: Value) { box = PublishedBox(wrappedValue) }
    public init(initialValue: Value) { box = PublishedBox(initialValue) }
    public var wrappedValue: Value { get { box.v } nonmutating set { box.subs.forEach { $0(newValue) }; box.v = newValue } }
    public struct Publisher { let box: PublishedBox<Value>
        public func sink(receiveValue f: @escaping (Value) -> Void) -> AnyCancellable { f(box.v); box.subs.append(f); return AnyCancellable() } }
    public var projectedValue: Publisher { Publisher(box: box) }
}
