//
//  STNotificationPermission.swift
//  STBaseProject
//

import STCore
import UserNotifications

/// 通知权限。
///
/// 无需 Info.plist 声明；申请时默认请求横幅、声音与角标。
@MainActor
public final class STNotificationPermission: STPermission {

    /// 申请时请求的授权选项。
    public let options: UNAuthorizationOptions

    public init(options: UNAuthorizationOptions = [.alert, .sound, .badge]) {
        self.options = options
    }

    public var kind: STPermissionKind { .notifications }

    public func status() async -> STPermissionStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return Self.map(settings.authorizationStatus)
    }

    public func request() async -> STPermissionStatus {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: options)
        // 申请结果不含「临时授权」等细分状态，统一回读设置。
        return await status()
    }

    static func map(_ status: UNAuthorizationStatus) -> STPermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .provisional:
            return .provisional
        case .ephemeral:
            // App Clip 的临时授权，按已授权处理。
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }
}
