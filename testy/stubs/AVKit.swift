import Foundation
import UIKit
import CoreMedia
import AVFoundation
@MainActor public class AVDisplayManager: NSObject {
  public var preferredDisplayCriteria: AVDisplayCriteria?; public var isDisplayCriteriaMatchingEnabled: Bool { true }; public var isDisplayModeSwitchInProgress: Bool { false } }
extension UIWindow { public var avDisplayManager: AVDisplayManager { AVDisplayManager() } }
