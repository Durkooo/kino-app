import Foundation
public class AVAudioSession: NSObject { public static func sharedInstance() -> AVAudioSession { AVAudioSession() }
 public enum Category { case playback }; public enum Mode { case moviePlayback }
 public func setCategory(_ c: Category, mode: Mode) throws {} }
import CoreMedia
public class AVDisplayCriteria: NSObject { public init(refreshRate: Float, formatDescription: CMFormatDescription) {} }
