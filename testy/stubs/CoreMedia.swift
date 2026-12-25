import Foundation
public class CFAllocator {}; public class CFDictionary {}
public typealias CFString = String
public let kCFAllocatorDefault: CFAllocator? = nil
public let kCMFormatDescriptionExtension_ColorPrimaries: CFString = "a", kCMFormatDescriptionColorPrimaries_ITU_R_709_2: CFString = "b"
public let kCMFormatDescriptionExtension_TransferFunction: CFString = "c", kCMFormatDescriptionTransferFunction_ITU_R_709_2: CFString = "d"
public let kCMFormatDescriptionExtension_YCbCrMatrix: CFString = "e", kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2: CFString = "f"
public class CMFormatDescription {}
public typealias CMVideoFormatDescription = CMFormatDescription
public typealias CMVideoCodecType = UInt32; public typealias OSStatus = Int32
public let kCMVideoCodecType_H264: CMVideoCodecType = 1
@discardableResult public func CMVideoFormatDescriptionCreate(allocator: CFAllocator?, codecType: CMVideoCodecType, width: Int32, height: Int32, extensions: CFDictionary?, formatDescriptionOut: UnsafeMutablePointer<CMVideoFormatDescription?>) -> OSStatus { 0 }
