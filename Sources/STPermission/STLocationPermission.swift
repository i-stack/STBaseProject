//
//  STLocationPermission.swift
//  STBaseProject
//

import CoreLocation
import STCore

/// 定位权限。
///
/// - `.whenInUse` 需 `NSLocationWhenInUseUsageDescription`；
/// - `.always` 需 `NSLocationAlwaysAndWhenInUseUsageDescription`。
///
/// 首次申请 `.always` 时，用户可能只选择「使用期间」；此时状态为已授权，
/// 需要在后续合适时机再次调用 `request()`，系统才会引导升级为始终允许。
@MainActor
public final class STLocationPermission: NSObject, STPermission {

    /// 定位授权范围。
    public enum Scope {
        /// 使用 App 期间。
        case whenInUse
        /// 始终。
        case always
    }

    public let scope: Scope

    private let manager: CLLocationManager
    private var pendingRequest: CheckedContinuation<STPermissionStatus, Never>?

    public init(scope: Scope = .whenInUse) {
        self.scope = scope
        self.manager = CLLocationManager()
        super.init()
        manager.delegate = self
    }

    public var kind: STPermissionKind {
        switch scope {
        case .whenInUse:
            return .locationWhenInUse
        case .always:
            return .locationAlways
        }
    }

    public var requiredInfoPlistKeys: [String] {
        switch scope {
        case .whenInUse:
            return ["NSLocationWhenInUseUsageDescription"]
        case .always:
            return ["NSLocationAlwaysAndWhenInUseUsageDescription"]
        }
    }

    public func status() async -> STPermissionStatus {
        Self.map(manager.authorizationStatus)
    }

    public func request() async -> STPermissionStatus {
        let current = manager.authorizationStatus
        guard current == .notDetermined else {
            return Self.map(current)
        }

        return await withCheckedContinuation { continuation in
            pendingRequest = continuation
            switch scope {
            case .whenInUse:
                manager.requestWhenInUseAuthorization()
            case .always:
                manager.requestAlwaysAuthorization()
            }
        }
    }

    /// 等待中的申请只结算一次。
    private func complete(with status: STPermissionStatus) {
        pendingRequest?.resume(returning: status)
        pendingRequest = nil
    }

    /// 授权状态映射；供实现与测试共用。
    nonisolated static func map(_ status: CLAuthorizationStatus) -> STPermissionStatus {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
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

extension STLocationPermission: CLLocationManagerDelegate {

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        // 设置代理时会立即回调一次，未决定前不结算。
        guard status != .notDetermined else { return }
        let mapped = STLocationPermission.map(status)
        Task { @MainActor in
            self.complete(with: mapped)
        }
    }
}
