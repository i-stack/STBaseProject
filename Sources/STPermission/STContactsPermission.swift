//
//  STContactsPermission.swift
//  STBaseProject
//

import Contacts
import STCore

/// 通讯录权限。
///
/// Info.plist 需声明 `NSContactsUsageDescription`。
@MainActor
public final class STContactsPermission: STPermission {

    private let store = CNContactStore()

    public init() {}

    public var kind: STPermissionKind { .contacts }

    public var requiredInfoPlistKeys: [String] { ["NSContactsUsageDescription"] }

    public func status() async -> STPermissionStatus {
        Self.map(CNContactStore.authorizationStatus(for: .contacts))
    }

    public func request() async -> STPermissionStatus {
        _ = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            store.requestAccess(for: .contacts) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
        return await status()
    }

    nonisolated static func map(_ status: CNAuthorizationStatus) -> STPermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        default:
            // iOS 18 起新增「仅选中部分联系人」的 limited 状态。
            if #available(iOS 18.0, *), status == .limited {
                return .limited
            }
            return .denied
        }
    }
}
