import UIKit
public class VLCTime: NSObject { public init!(int: Int32) {}; public var intValue: Int32 { 0 } }
public class VLCMedia: NSObject { public init(url: URL) {}; public func addOption(_ o: String) {}; public func storeCookie(_ cookie: String, forHost host: String, path: String) -> Int32 { 0 }; public var length: VLCTime { VLCTime(int: 0) }; public var tracksInformation: [Any] { [] } }
public let VLCMediaTracksInformationCodec: String = "Codec"
public let VLCMediaTracksInformationTypeAudio: String = "TypeAudio"
public let VLCMediaTracksInformationVideoWidth: String = "VideoWidth"
public let VLCMediaTracksInformationVideoHeight: String = "VideoHeight"
public let VLCMediaTracksInformationAudioChannelsNumber: String = "AudioChannelsNumber"
public let VLCMediaTracksInformationType: String = "VLCMediaTracksInformationType"
public let VLCMediaTracksInformationTypeVideo: String = "VLCMediaTracksInformationTypeVideo"
public let VLCMediaTracksInformationFrameRate: String = "VLCMediaTracksInformationFrameRate"
public let VLCMediaTracksInformationFrameRateDenominator: String = "VLCMediaTracksInformationFrameRateDenominator"
public enum VLCMediaPlayerState: Int { case stopped, opening, buffering, ended, error, playing, paused, esAdded }
public enum VLCMediaPlaybackSlaveType { case subtitle, audio }
public protocol VLCMediaPlayerDelegate: AnyObject { func mediaPlayerStateChanged(_ n: Notification); func mediaPlayerLoudnessChanged(_ n: Notification) }
public class VLCMediaLoudness: NSObject { public var loudnessValue: Double { 0 } }
public class VLCAudioEqualizer: NSObject {
 public class Band: NSObject { public var amplification: Float = 0; public var frequency: Float { 0 }; public var index: UInt32 { 0 } }
 public override init() {}; public var preAmplification: Float = 0; public var bands: [Band] { [] }
}
public class VLCMediaPlayer: NSObject {
 public override init() {}
 public init!(options: [Any]!) {}
 public var equalizer: VLCAudioEqualizer?; public var momentaryLoudness: VLCMediaLoudness? { nil }; public var videoSize: CGSize { .zero }
 public var drawable: Any?; public var media: VLCMedia?; public weak var delegate: VLCMediaPlayerDelegate?
 public var time: VLCTime! ; public var state: VLCMediaPlayerState { .playing }; public var isPlaying: Bool { true }
 public func play() {}; public func pause() {}; public func stop() {}
 public var currentAudioTrackIndex: Int32 = 0; public var currentVideoSubTitleIndex: Int32 = 0; public var currentVideoSubTitleDelay = 0
 public var audioTrackNames: [Any]! { [] }; public var audioTrackIndexes: [Any]! { [] }
 public var videoSubTitlesNames: [Any]! { [] }; public var videoSubTitlesIndexes: [Any]! { [] }
 public func addPlaybackSlave(_ u: URL, type: VLCMediaPlaybackSlaveType, enforce: Bool) -> Int32 { 0 }
}
