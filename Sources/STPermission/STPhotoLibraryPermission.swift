//
//  STPhotoLibraryPermission.swift
//  STBaseProject
//

import Photos
import STCore

/// 相册权限。
///
/// 按使用场景选择访问级别：
/// - 只需保存图片 / 视频时用 `.addOnly`，弹窗更轻，且无需读取用户相册；
/// - 需要读取相册时用 `.readWrite`。
///
/// `.readWrite` 需 `NSPhotoLibraryUsageDescription`，
/// `.addOnly` 需 `NSPhotoLibraryAddUsageDescription`。
@MainActor
public final class STPhotoLibraryPermission: STPermission {

    /// 相册访问级别。
    public enum AccessLevel {
        /// 读取与写入。
        case readWrite
        /// 仅写入。
        case addOnly
    }

    public let accessLevel: AccessLevel

    public init(accessLevel: AccessLevel = .readWrite) {
        self.accessLevel = accessLevel
    }

    public var kind: STPermissionKind {
        switch accessLevel {
        case .readWrite:
            return .photoLibrary
        case .addOnly:
            return .photoLibraryAddOnly
        }
    }

    public var requiredInfoPlistKeys: [String] {
        switch accessLevel {
        case .readWrite:
            return ["NSPhotoLibraryUsageDescription"]
        case .addOnly:
            return ["NSPhotoLibraryAddUsageDescription"]
        }
    }

    public func status() async -> STPermissionStatus {
        Self.map(PHPhotoLibrary.authorizationStatus(for: platformAccessLevel))
    }

    public func request() async -> STPermissionStatus {
        await withCheckedContinuation { (continuation: CheckedContinuation<STPermissionStatus, Never>) in
            PHPhotoLibrary.requestAuthorization(for: platformAccessLevel) { status in
                continuation.resume(returning: Self.map(status))
            }
        }
    }

    private var platformAccessLevel: PHAccessLevel {
        switch accessLevel {
        case .readWrite:
            return .readWrite
        case .addOnly:
            return .addOnly
        }
    }

    static func map(_ status: PHAuthorizationStatus) -> STPermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .limited:
            return .limited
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
