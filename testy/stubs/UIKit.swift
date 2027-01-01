@_exported import Foundation
@_exported import FoundationNetworking
public typealias CGFloat = Foundation.CGFloat
public struct Selector { public init(_ s: String) {} }
open class NSObjectX: NSObject {}
extension NSObject { public func responds(to: Selector!) -> Bool { true }
  @discardableResult public func perform(_ s: Selector!, with: Any!) -> Unmanaged<AnyObject>! { nil } }
@MainActor open class UIResponder: NSObject { public override init() {} }
public class UIColor: NSObject { nonisolated(unsafe) public static let black = UIColor() }
@MainActor open class UIView: UIResponder {
  public override init() {}
  public var backgroundColor: UIColor?; public var isUserInteractionEnabled = true
  public var window: UIWindow? { nil }
  open func didMoveToWindow() {}
  public func addGestureRecognizer(_ g: UIGestureRecognizer) {}
  public func removeGestureRecognizer(_ g: UIGestureRecognizer) {}
}
@MainActor open class UIWindow: UIView { public var rootViewController: UIViewController? }
@MainActor open class UIViewController: UIResponder { public var presentedViewController: UIViewController? { nil }
  public func setNeedsUpdateOfSupportedInterfaceOrientations() {} }
public class UIPress: NSObject { public enum PressType: Int { case upArrow, downArrow, leftArrow, rightArrow, select, menu, playPause } }
@MainActor public protocol UIGestureRecognizerDelegate: AnyObject {
  func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool
  func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool }
@MainActor open class UIGestureRecognizer: NSObject { public enum State: Int { case possible, began, changed, ended, cancelled, failed }
  public var view: UIView? { nil }; public var allowedPressTypes: [NSNumber] = []; public var allowedTouchTypes: [NSNumber] = []; public var state: State { .possible }
  public var cancelsTouchesInView = true; public var delaysTouchesBegan = false; public var delaysTouchesEnded = true; public weak var delegate: UIGestureRecognizerDelegate? }
@MainActor open class UITapGestureRecognizer: UIGestureRecognizer { public init(target: Any?, action: Selector?) {} }
@MainActor open class UILongPressGestureRecognizer: UIGestureRecognizer { public init(target: Any?, action: Selector?) {}; public var minimumPressDuration: TimeInterval = 0.5 }
public struct UIInterfaceOrientationMask: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
  public static let landscape = Self(rawValue: 1), portrait = Self(rawValue: 2), allButUpsideDown = Self(rawValue: 3), all = Self(rawValue: 7) }
@MainActor public class UIDevice: NSObject { public static let current = UIDevice(); public enum Idiom { case phone, pad, tv }
  public var userInterfaceIdiom: Idiom { .phone }; public var model: String { "iPhone" }; public var systemName: String { "iOS" }; public var systemVersion: String { "17" } }
#if IOS
@MainActor public class UIPasteboard: NSObject { public class var general: UIPasteboard { UIPasteboard() }; public var string: String? }
#endif
@MainActor public class UIScreen: NSObject { public class var main: UIScreen { UIScreen() }; public var nativeBounds: CGRect { .zero } }
@MainActor open class UIScene: UIResponder {}
@MainActor public class UIWindowScene: UIScene { public var keyWindow: UIWindow? { nil }
  public class GeometryPreferences: NSObject { public class iOSPrefs: GeometryPreferences {}
    public static func iOS(interfaceOrientations: UIInterfaceOrientationMask) -> GeometryPreferences { GeometryPreferences() } }
  public func requestGeometryUpdate(_ p: GeometryPreferences, errorHandler: ((any Error) -> Void)? = nil) {} }
@MainActor public class UIApplication: UIResponder { public static let shared = UIApplication(); public var isIdleTimerDisabled = false
  public var connectedScenes: Set<UIScene> { [] } }
@MainActor public protocol UIApplicationDelegate: AnyObject {}

public func NSSelectorFromString(_ s: String) -> Selector { Selector(s) }
extension UIWindow { public func responds(to s: Selector) -> Bool { true } }

public class CGImage_: @unchecked Sendable {}
public typealias CGImage = CGImage_
public final class UIImage: NSObject, @unchecked Sendable { public init?(data: Data) { nil }; public var size: CGSize { .zero }; public var scale: CGFloat { 1 }; public var cgImage: CGImage? { nil }
  public func preparingThumbnail(of size: CGSize) -> UIImage? { nil }; public func preparingForDisplay() -> UIImage? { nil } }
public class CGColorSpace {}
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace() }
public enum CGImageAlphaInfo: UInt32 { case none, premultipliedLast }
public enum CGInterpolationQuality { case `default`, none, low, medium, high }
public class CGContext { public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {}
  public var interpolationQuality: CGInterpolationQuality = .default; public func draw(_ i: CGImage, in r: CGRect) {} }
extension URLCache { public convenience init(memoryCapacity: Int, diskCapacity: Int, directory: URL? = nil) { self.init(memoryCapacity: memoryCapacity, diskCapacity: diskCapacity, diskPath: nil) } }

public struct UITextContentType: Hashable, Sendable { public static let username = Self(), password = Self(), emailAddress = Self() }
