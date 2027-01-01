@_exported import Foundation
@_exported import Combine
@_exported import UIKit
import Observation
@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Body { get } }
extension Never: View { public var body: Never { fatalError() } }
public protocol Prim: View where Body == Never {}
extension Prim { public var body: Never { fatalError() } }
struct Mod_<T>: Prim { nonisolated init(_ t: T) {} }
public struct EmptyView: Prim { nonisolated public init() {} }
public struct TupleView<T>: Prim { nonisolated init(_ t: T) {} }
public struct _Cond<A: View, B: View>: Prim { nonisolated init() {} }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
@resultBuilder public struct ViewBuilder {
  public static func buildExpression<C: View>(_ c: C) -> C { c }
  public static func buildBlock() -> EmptyView { EmptyView() }
  public static func buildBlock<C: View>(_ c: C) -> C { c }
  public static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { TupleView((repeat each c)) }
  public static func buildIf<C: View>(_ c: C?) -> C? { c }
  public static func buildEither<A: View, B: View>(first: A) -> _Cond<A, B> { _Cond() }
  public static func buildEither<A: View, B: View>(second: B) -> _Cond<A, B> { _Cond() }
}
public protocol DynamicProperty {}
@propertyWrapper public struct State<V>: DynamicProperty { public init(wrappedValue: V) { b = Box(wrappedValue) }; public init(initialValue: V) { b = Box(initialValue) }
  final class Box { var v: V; init(_ v: V) { self.v = v } }; let b: Box
  public var wrappedValue: V { get { b.v } nonmutating set { b.v = newValue } }; public var projectedValue: Binding<V> { Binding(get: { b.v }, set: { b.v = $0 }) } }
extension State where V: ExpressibleByNilLiteral { public init() { self.init(wrappedValue: nil) } }
@propertyWrapper @dynamicMemberLookup public struct Binding<V> { let g: () -> V, s: (V) -> Void
  public init(get: @escaping () -> V, set: @escaping (V) -> Void) { g = get; s = set }
  public var wrappedValue: V { get { g() } nonmutating set { s(newValue) } }; public var projectedValue: Binding<V> { self }
  public subscript<T>(dynamicMember k: WritableKeyPath<V, T>) -> Binding<T> { fatalError() } }
@MainActor @preconcurrency @propertyWrapper public struct StateObject<O: ObservableObject>: DynamicProperty { let o: O
  nonisolated public init(wrappedValue: @autoclosure @escaping () -> O) { o = wrappedValue() }; public var wrappedValue: O { o } }
@MainActor @preconcurrency @propertyWrapper public struct EnvironmentObject<O: ObservableObject>: DynamicProperty { nonisolated public init() {}; public var wrappedValue: O { fatalError() } }
@propertyWrapper public struct Environment<V>: DynamicProperty { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public var wrappedValue: V { fatalError() } }
extension Environment { public init(_ t: V.Type) where V: AnyObject & Observable {} }
@propertyWrapper public struct AppStorage<V>: DynamicProperty { init(x: Int) {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<V> { fatalError() } }
extension AppStorage where V: RawRepresentable, V.RawValue == Int { public init(wrappedValue: V, _ k: String, store: UserDefaults? = nil) {} }
extension AppStorage where V == Bool { public init(wrappedValue: V, _ k: String, store: UserDefaults? = nil) {} }
@propertyWrapper public struct FocusState<V: Hashable>: DynamicProperty { public init() where V == Bool {}; public init<T: Hashable>() where V == T? {}
  public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public struct Binding { public var wrappedValue: V { get { fatalError() } nonmutating set {} } }; public var projectedValue: Binding { Binding() } }
#if IOS
@MainActor @preconcurrency @propertyWrapper public struct UIApplicationDelegateAdaptor<D: NSObject & UIApplicationDelegate>: DynamicProperty { public init(_ t: D.Type = D.self) {}; public var wrappedValue: D { fatalError() } }
#endif
public enum ColorScheme { case light, dark }
public enum UserInterfaceSizeClass { case compact, regular }
extension NotificationCenter { public struct Publisher {}; public func publisher(for n: Notification.Name, object: AnyObject? = nil) -> Publisher { Publisher() } }
extension Binding { public static func constant(_ v: V) -> Binding<V> { fatalError() } }
public struct VerticalEdge_: Sendable { public init() {} }
public struct TimelineViewDefaultContext { public var date: Date { Date() } }
public protocol TimelineSchedule {}
public struct EveryMinuteTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: Self { Self() } }
public struct TimelineView<S: TimelineSchedule, C: View>: Prim { nonisolated public init(_ s: S, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> C) {} }
public protocol DynamicViewContent: View {}
extension ForEach: DynamicViewContent {}
public struct Moved_<V: View>: DynamicViewContent, Prim {}
extension DynamicViewContent { nonisolated public func onMove(perform: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { Moved_<Self>() } }
extension MutableCollection { public mutating func move(fromOffsets s: IndexSet, toOffset d: Int) {} }
#if IOS
public enum EditMode { case inactive, active }
extension EnvironmentValues { public var editMode: Binding<EditMode>? { get { nil } set {} } }
#endif
@MainActor @preconcurrency public struct DismissAction { public func callAsFunction() {} }
public struct EnvironmentValues { public var scenePhase: ScenePhase { .active }; public var colorScheme: ColorScheme = .dark; public var isFocused: Bool { false }; public var displayScale: CGFloat = 2; public var dismiss: DismissAction { fatalError() }
#if IOS
  public var horizontalSizeClass: UserInterfaceSizeClass?
#endif
}
@MainActor @preconcurrency public protocol Scene { associatedtype Body; var body: Body { get } }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
@MainActor @preconcurrency public protocol App { associatedtype B: Scene; var body: B { get }; init() }
extension App { public static func main() {} }
public protocol ShapeStyle: Sendable {}
public struct HierarchicalShapeStyle: ShapeStyle {}
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var primary: Self { Self() }; public static var secondary: Self { Self() }; public static var tertiary: Self { Self() } }
public struct Color: ShapeStyle, Prim, Hashable { nonisolated public init(red: Double, green: Double, blue: Double) {}; init() {}
  public func opacity(_ o: Double) -> Color { self }
  nonisolated(unsafe) public static let white = Color(), black = Color(), clear = Color(), gray = Color(), blue = Color(), yellow = Color(), red = Color() }
extension ShapeStyle where Self == Color { public static var white: Color { Color() }; public static var black: Color { Color() }; public static var clear: Color { Color() }; public static var gray: Color { Color() }; public static var blue: Color { Color() }; public static var yellow: Color { Color() }; public static var red: Color { Color() } }
extension ShapeStyle { public func opacity(_ o: Double) -> some ShapeStyle { self } }
extension Color { nonisolated public init(_ s: String) {} }
public struct UnitPoint: Hashable, Sendable { public static let top = Self(), bottom = Self(), topLeading = Self(), bottomTrailing = Self(), leading = Self(), trailing = Self(), center = Self() }
public struct Gradient: Hashable { public struct Stop: Hashable { public init(color: Color, location: CGFloat) {} } }
public struct LinearGradient: ShapeStyle, Prim { nonisolated public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; nonisolated public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {} }
public protocol Shape: View, Sendable {}
public struct AnyShapeV: Prim { nonisolated init() {} }
extension Shape { public var body: AnyShapeV { AnyShapeV() }
  nonisolated public func fill<S: ShapeStyle>(_ s: S) -> some View { AnyShapeV() } }
public protocol InsettableShape: Shape {}
public struct Angle: Sendable { nonisolated public static func degrees(_ d: Double) -> Angle { Angle() } }
public struct StubTrimmed: Shape {}
public enum StubLineCap: Sendable { case butt, round, square }
public struct StrokeStyle: Sendable { nonisolated public init(lineWidth: CGFloat = 1, lineCap: StubLineCap = .butt) {} }
extension Shape {
    nonisolated public func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { AnyShapeV() }
    nonisolated public func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { AnyShapeV() }
    nonisolated public func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { StubTrimmed() }
}
extension InsettableShape { nonisolated public func strokeBorder<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { AnyShapeV() } }
public struct Rectangle: InsettableShape { nonisolated public init() {} }
public struct Circle: InsettableShape { nonisolated public init() {} }
public struct Capsule: InsettableShape { nonisolated public init() {} }
public struct RoundedRectangle: InsettableShape { nonisolated public init(cornerRadius: CGFloat) {} }
public struct UnevenRoundedRectangle: InsettableShape { nonisolated public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0) {} }
public enum HorizontalAlignment { case leading, center, trailing }
public enum VerticalAlignment { case top, center, bottom, firstTextBaseline }
public struct Alignment: Sendable { public static let center = Self(), leading = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), topTrailing = Self(), bottomLeading = Self(), bottomTrailing = Self() }
public enum Edge { case top, leading, bottom, trailing; public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
  public static let all = Self(rawValue: 15), top = Self(rawValue: 1), bottom = Self(rawValue: 2), leading = Self(rawValue: 4), trailing = Self(rawValue: 8), horizontal = Self(rawValue: 12), vertical = Self(rawValue: 3) } }
public enum Axis { case horizontal, vertical; public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Self(rawValue: 1), vertical = Self(rawValue: 2) } }
public enum TextAlignment { case leading, center, trailing }
public enum ContentMode { case fill, fit }
public struct AnyTransition { public static func move(edge: Edge) -> Self { Self() }; public static var opacity: Self { Self() } }
public struct Animation: Equatable, Sendable { public static func linear(duration: Double) -> Self { Self() }; public static func easeOut(duration: Double) -> Self { Self() }; public static func easeInOut(duration: Double) -> Self { Self() }
  public func repeatForever(autoreverses: Bool = true) -> Self { self }; public static var `default`: Self { Self() } }
@discardableResult public func withAnimation<R>(_ a: Animation? = .default, _ b: () throws -> R) rethrows -> R { try b() }
public struct Font: Hashable, Sendable { public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), body = Font(), callout = Font(), footnote = Font(), caption = Font(), caption2 = Font(), subheadline = Font()
  public enum Weight { case regular, medium, semibold, bold, heavy }; public static func system(size: CGFloat, weight: Weight? = nil) -> Font { Font() }; public func weight(_ w: Weight) -> Font { self }; public func bold() -> Font { self }; public func monospaced() -> Font { self }; public func monospacedDigit() -> Font { self } }
public struct Text: Prim { nonisolated public init<T: StringProtocol>(_ s: T) {} }
public struct Image: Prim { nonisolated public init(systemName: String) {}; nonisolated public init(uiImage: UIImage) {}; nonisolated public func resizable() -> Image { self } }
public struct Label<T: View, I: View>: Prim { nonisolated public init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {} }
extension Label where T == Text, I == Image { nonisolated public init<X: StringProtocol>(_ s: X, systemImage: String) {} }
public struct ButtonRole: Equatable, Sendable { public static let destructive = Self(), cancel = Self() }
public struct Button<L: View>: Prim { nonisolated public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}
  nonisolated public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {} }
extension Button where L == Text { nonisolated public init<X: StringProtocol>(_ s: X, action: @escaping @MainActor () -> Void) {}; nonisolated public init<X: StringProtocol>(_ s: X, role: ButtonRole?, action: @escaping @MainActor () -> Void) {} }
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ButtonStyleConfiguration }
public struct ButtonStyleConfiguration { public struct Label: Prim {}; public let label: Label; public let isPressed: Bool }
@MainActor @preconcurrency public protocol PrimitiveButtonStyle {}
public struct PlainButtonStyle: PrimitiveButtonStyle {}; public struct BorderlessButtonStyle: PrimitiveButtonStyle {}
public struct BorderedButtonStyle: PrimitiveButtonStyle {}; public struct BorderedProminentButtonStyle: PrimitiveButtonStyle {}
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { public static var bordered: Self { Self() } }
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle { public static var borderedProminent: Self { Self() } }
public enum ControlSize { case mini, small, regular, large, extraLarge }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: Self { Self() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: Self { Self() } }
public struct VStack<C: View>: Prim { nonisolated public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct HStack<C: View>: Prim { nonisolated public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ZStack<C: View>: Prim { nonisolated public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
public struct LazyVStack<C: View>: Prim { nonisolated public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct LazyHStack<C: View>: Prim { nonisolated public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct GridItem { public enum Size { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ s: Size = .flexible(), spacing: CGFloat? = nil) {} }
public struct LazyVGrid<C: View>: Prim { nonisolated public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ScrollView<C: View>: Prim { nonisolated public init(_ a: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> C) {} }
public struct ViewThatFits<C: View>: Prim { nonisolated public init(in a: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {} }
public struct Group<C: View>: Prim { nonisolated public init(@ViewBuilder content: () -> C) {} }
public struct Section<C: View>: Prim { nonisolated public init<H: View, F: View>(@ViewBuilder content: () -> C, @ViewBuilder header: () -> H, @ViewBuilder footer: () -> F) {}; nonisolated public init<X: StringProtocol>(_ s: X, @ViewBuilder content: () -> C) {}; nonisolated public init(@ViewBuilder content: () -> C) {}; nonisolated public init<F: View>(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> F) {} }
public struct List<C: View>: Prim { nonisolated public init(@ViewBuilder content: () -> C) {} }
public struct NavigationStack<C: View>: Prim { nonisolated public init(@ViewBuilder root: () -> C) {}
  nonisolated public init<D: MutableCollection & RandomAccessCollection & RangeReplaceableCollection>(path: Binding<D>, @ViewBuilder root: () -> C) where D.Element: Hashable {} }
public struct NavigationLink<L: View, D: View>: Prim { nonisolated public init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {} }
extension NavigationLink where D == Never { nonisolated public init<P: Hashable>(value: P?, @ViewBuilder label: () -> L) {} }
public struct TabView<C: View>: Prim { nonisolated public init(@ViewBuilder content: () -> C) {} }
public struct Spacer: Prim { nonisolated public init(minLength: CGFloat? = nil) {} }
public struct Divider: Prim { nonisolated public init() {} }
public struct Menu<L: View, C: View>: Prim { nonisolated public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Menu where L == Text { nonisolated public init<X: StringProtocol>(_ s: X, @ViewBuilder content: () -> C) {} }
public struct ForEach<D: RandomAccessCollection, I: Hashable, C: View>: Prim { nonisolated public init(_ d: D, id: KeyPath<D.Element, I>, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where D.Element: Identifiable, I == D.Element.ID { nonisolated public init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
public struct ProgressView: Prim { nonisolated public init() {}; nonisolated public init<X: StringProtocol>(_ s: X) {}; nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) {} }
public struct EdgeInsets { public var top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat }
public struct GeometryProxy { public var size: CGSize { .zero }; public var safeAreaInsets: EdgeInsets { EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0) }; public func frame(in s: CoordinateSpace) -> CGRect { .zero } }
public enum CoordinateSpace { case local, global, named(AnyHashable) }
@MainActor @preconcurrency public struct ScrollViewProxy { public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {} }
public struct ScrollViewReader<C: View>: Prim { nonisolated public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> C) {} }
public struct ScrollTarget { public var rect: CGRect; public var anchor: UnitPoint? }
public struct ScrollTargetBehaviorContext { public let originalTarget: ScrollTarget; public let velocity: CGVector_; public let contentSize: CGSize, containerSize: CGSize }
public struct CGVector_ { public var dx: CGFloat, dy: CGFloat }
public protocol ScrollTargetBehavior { func updateTarget(_ target: inout ScrollTarget, context: TargetContext); typealias TargetContext = ScrollTargetBehaviorContext }
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior { public enum LimitBehavior { case automatic, always, never }
  public init(limitBehavior: LimitBehavior = .automatic) {}; public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {} }
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior { public static var viewAligned: Self { Self() }; public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> Self { Self() } }
public enum Visibility { case automatic, visible, hidden }
public struct ToolbarPlacement { public static var navigationBar: Self { Self() }; public static var tabBar: Self { Self() }; public static var automatic: Self { Self() } }
public struct DefaultFocusEvaluationPriority: Sendable { public static let automatic = Self(), userInitiated = Self() }
public struct AccessibilityChildBehavior: Hashable { public static let ignore = Self(), contain = Self(), combine = Self() }
public struct GeometryReader<C: View>: Prim { nonisolated public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
public struct SubmitTriggers { public static let text = Self(), search = Self() }
public struct SecureField: Prim { nonisolated public init<X: StringProtocol>(_ s: X, text: Binding<String>) {} }
public struct TextField: Prim { nonisolated public init<X: StringProtocol>(_ s: X, text: Binding<String>) {} }
public struct Toggle<L: View>: Prim { nonisolated public init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Text { nonisolated public init<S: StringProtocol>(_ t: S, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text("") } } }
public enum AsyncImagePhase { case empty, success(Image), failure(any Error) }
public struct AsyncImage<C: View>: Prim { nonisolated public init(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (AsyncImagePhase) -> C) {} }
public struct _Loaded<I: View, P: View>: Prim { nonisolated init() {} }
extension AsyncImage { nonisolated public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where C == _Loaded<I, P> { self.init(url: url, scale: scale) { _ in _Loaded<I, P>() } } }
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType: UIView; associatedtype Coordinator = Void
  func makeUIView(context: Context) -> UIViewType; func updateUIView(_ v: UIViewType, context: Context); func makeCoordinator() -> Coordinator
  static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator); typealias Context = UIViewRepresentableContext<Self> }
extension UIViewRepresentable { public var body: Never { fatalError() }; public static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator) {} }
extension UIViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public struct UIViewRepresentableContext<R: UIViewRepresentable> { public let coordinator: R.Coordinator }
#if TVOS
public enum MoveCommandDirection { case up, down, left, right }
#endif
#if IOS
@MainActor public struct Slider: Prim { nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in b: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
public protocol ToolbarContent {}
@resultBuilder public struct ToolbarContentBuilder { public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildExpression<C: ToolbarContent>(_ c: C) -> C { c } }
public struct ToolbarItemPlacement { public static let topBarTrailing = Self(), topBarLeading = Self(), principal = Self() }
public struct ToolbarItem<C: View>: ToolbarContent { public init(placement: ToolbarItemPlacement, @ViewBuilder content: () -> C) {} }
public struct NavigationBarItem { public enum TitleDisplayMode { case automatic, inline, large } }
public struct PresentationDetent: Hashable, Sendable { let i: Int; public static let medium = Self(i: 0), large = Self(i: 1) }
public struct TextInputAutocapitalization { public static var never: Self { Self() } }
public enum UIKeyboardType { case URL }
#endif

public enum ScenePhase { case background, inactive, active }

@MainActor @propertyWrapper public struct ObservedObject<T: ObservableObject> {
  public var wrappedValue: T
  public init(wrappedValue: T) { self.wrappedValue = wrappedValue }
}
extension Color { public static var green: Color { .red }; public static var orange: Color { .red }; public static var primary: Color { .red } }
public struct _ViewModifier_Content<M>: Prim { }
@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; typealias Content = _ViewModifier_Content<Self>; @ViewBuilder func body(content: Content) -> Body }
extension View { nonisolated public func modifier<M: ViewModifier>(_ m: M) -> some View { self } }

public struct AccessibilityTraits: SetAlgebra {
    public init() {}
    public static let isSelected = AccessibilityTraits(); public static let isHeader = AccessibilityTraits()
    public static let isButton = AccessibilityTraits()
    public func contains(_ member: AccessibilityTraits) -> Bool { false }
    public func union(_ other: AccessibilityTraits) -> AccessibilityTraits { self }
    public func intersection(_ other: AccessibilityTraits) -> AccessibilityTraits { self }
    public func symmetricDifference(_ other: AccessibilityTraits) -> AccessibilityTraits { self }
    public mutating func insert(_ n: AccessibilityTraits) -> (inserted: Bool, memberAfterInsert: AccessibilityTraits) { (true, n) }
    public mutating func remove(_ m: AccessibilityTraits) -> AccessibilityTraits? { nil }
    public mutating func update(with n: AccessibilityTraits) -> AccessibilityTraits? { nil }
    public mutating func formUnion(_ other: AccessibilityTraits) {}
    public mutating func formIntersection(_ other: AccessibilityTraits) {}
    public mutating func formSymmetricDifference(_ other: AccessibilityTraits) {}
}

public struct ContentMarginPlacement { public static var automatic: Self { Self() }; public static var scrollContent: Self { Self() }; public static var scrollIndicators: Self { Self() } }
