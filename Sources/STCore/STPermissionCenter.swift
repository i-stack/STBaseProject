//
//  STPermissionCenter.swift
//  STCore
//

import Foundation

/// 权限注册中心。
///
/// 按需接入：只注册宿主真正需要的权限，未注册的种类查询或申请都会抛出
/// `STPermissionError.notRegistered`，不会触碰系统 API。
///
/// ```swift
/// let center = STPermissionCenter.shared
/// center.register(STCameraPermission())
/// center.register(STPhotoLibraryPermission())
///
/// let status = try await center.request(.camera)
/// ```
///
/// 所有成员在主线程调用。
@MainActor
public final class STPermissionCenter {

    /// 全局共享中心。
    public static let shared = STPermissionCenter()

    private var permissions: [STPermissionKind: any STPermission] = [:]

    public init() {}

    // MARK: - 注册

    /// 注册权限；同一种类重复注册会覆盖之前的实例。
    public func register(_ permission: any STPermission) {
        permissions[permission.kind] = permission
    }

    /// 移除指定种类的权限。
    public func unregister(_ kind: STPermissionKind) {
        permissions[kind] = nil
    }

    /// 清空所有注册。
    public func removeAll() {
        permissions.removeAll()
    }

    /// 已注册的种类（按原始值排序，便于断言与调试）。
    public var registeredKinds: [STPermissionKind] {
        permissions.keys.sorted { $0.rawValue < $1.rawValue }
    }

    /// 查找指定种类的权限实例。
    public func permission(for kind: STPermissionKind) -> (any STPermission)? {
        permissions[kind]
    }

    // MARK: - 查询

    /// 查询当前授权状态，不触发系统弹窗。
    public func status(for kind: STPermissionKind) async throws -> STPermissionStatus {
        guard let permission = permissions[kind] else {
            throw STPermissionError.notRegistered(kind)
        }
        return await permission.status()
    }

    /// 是否已获得授权（含部分授权与临时授权）。
    public func isGranted(_ kind: STPermissionKind) async throws -> Bool {
        let status = try await status(for: kind)
        return status.isGranted
    }

    // MARK: - 申请

    /// 申请授权。
    ///
    /// 申请前会校验 `requiredInfoPlistKeys`，缺少用途描述时直接抛错，
    /// 避免访问相机等能力时被系统终止。
    @discardableResult
    public func request(_ kind: STPermissionKind) async throws -> STPermissionStatus {
        guard let permission = permissions[kind] else {
            throw STPermissionError.notRegistered(kind)
        }
        if let missing = permission.requiredInfoPlistKeys.first(where: { !STPermissionInfoPlist.isDeclared($0) }) {
            throw STPermissionError.missingUsageDescription(missing)
        }
        return await permission.request()
    }
}
