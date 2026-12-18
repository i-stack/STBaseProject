//
//  STAVCapturePermission.swift
//  STBaseProject
//

import AVFoundation
import STCore

/// 相机权限。
///
/// Info.plist 需声明 `NSCameraUsageDescription`。
@MainActor
public final class STCameraPermission: STPermission {

    public init() {}

    public var kind: STPermissionKind { .camera }

    public var requiredInfoPlistKeys: [String] { ["NSCameraUsageDescription"] }

    public func status() async -> STPermissionStatus {
        STAVCapture.status(for: .video)
    }

    public func request() async -> STPermissionStatus {
        await STAVCapture.request(for: .video)
    }
}

/// 麦克风权限。
///
/// Info.plist 需声明 `NSMicrophoneUsageDescription`。
@MainActor
public final class STMicrophonePermission: STPermission {

    public init() {}

    public var kind: STPermissionKind { .microphone }

    public var requiredInfoPlistKeys: [String] { ["NSMicrophoneUsageDescription"] }

    public func status() async -> STPermissionStatus {
        STAVCapture.status(for: .audio)
    }

    public func request() async -> STPermissionStatus {
        await STAVCapture.request(for: .audio)
    }
}

/// AVFoundation 采集权限的公共查询、申请与状态映射。
enum STAVCapture {

    static func status(for mediaType: AVMediaType) -> STPermissionStatus {
        map(AVCaptureDevice.authorizationStatus(for: mediaType))
    }

    static func request(for mediaType: AVMediaType) async -> STPermissionStatus {
        // 已决定过时系统不会再弹窗，直接回读状态。
        guard AVCaptureDevice.authorizationStatus(for: mediaType) == .notDetermined else {
            return status(for: mediaType)
        }
        _ = await AVCaptureDevice.requestAccess(for: mediaType)
        return status(for: mediaType)
    }

    static func map(_ status: AVAuthorizationStatus) -> STPermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
    }
}
