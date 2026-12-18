//
//  STTrackingPermission.swift
//  STBaseProject
//

import AppTrackingTransparency
import STCore

/// 广告标识符追踪权限（ATT）。
///
/// Info.plist 需声明 `NSUserTrackingUsageDescription`。
/// 系统要求 App 处于前台时才可弹出追踪授权。
@MainActor
public final class STTrackingPermission: STPermission {

    public init() {}

    public var kind: STPermissionKind { .tracking }

    public var requiredInfoPlistKeys: [String] { ["NSUserTrackingUsageDescription"] }

    public func status() async -> STPermissionStatus {
        Self.map(ATTrackingManager.trackingAuthorizationStatus)
    }

    public func request() async -> STPermissionStatus {
        let current = ATTrackingManager.trackingAuthorizationStatus
        guard current == .notDetermined else {
            return Self.map(current)
        }
        _ = await ATTrackingManager.requestTrackingAuthorization()
        return Self.map(ATTrackingManager.trackingAuthorizationStatus)
    }

    nonisolated static func map(_ status: ATTrackingManager.AuthorizationStatus) -> STPermissionStatus {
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
