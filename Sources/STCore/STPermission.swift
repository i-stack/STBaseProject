//
//  STPermission.swift
//  STCore
//

import Foundation

/// 权限种类标识。
///
/// 与 `STErrorDomain` 一致，用结构体而非枚举承载，业务方可按需扩展：
/// ```swift
/// extension STPermissionKind {
///     static let bluetooth: STPermissionKind = "bluetooth"
/// }
/// ```
public struct STPermissionKind: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }
}

public extension STPermissionKind {

    /// 相机。
    static let camera: STPermissionKind = "camera"
    /// 麦克风。
    static let microphone: STPermissionKind = "microphone"
    /// 相册读写。
    static let photoLibrary: STPermissionKind = "photoLibrary"
    /// 相册仅写入。
    static let photoLibraryAddOnly: STPermissionKind = "photoLibrary.addOnly"
    /// 通知。
    static let notifications: STPermissionKind = "notifications"
    /// 使用期间定位。
    static let locationWhenInUse: STPermissionKind = "location.whenInUse"
    /// 始终定位。
    static let locationAlways: STPermissionKind = "location.always"
    /// 通讯录。
    static let contacts: STPermissionKind = "contacts"
    /// 广告标识符追踪。
    static let tracking: STPermissionKind = "tracking"
}

/// 权限授权状态。
public enum STPermissionStatus: String, Sendable, CaseIterable {

    /// 尚未询问。
    case notDetermined

    /// 已授权。
    case authorized

    /// 部分授权（如相册仅选中部分照片、通讯录仅选中部分联系人）。
    case limited

    /// 临时授权（如静默通知）。
    case provisional

    /// 用户已拒绝。
    case denied

    /// 系统限制（如家长控制、MDM 策略），用户无法自行更改。
    case restricted

    /// 是否已获得授权（含部分授权与临时授权）。
    ///
    /// 调用方若要求完整权限，应只判断 `authorized`。
    public var isGranted: Bool {
        switch self {
        case .authorized, .limited, .provisional:
            return true
        case .notDetermined, .denied, .restricted:
            return false
        }
    }
}

/// 系统权限的统一抽象。
///
/// 框架只提供协议与常用实现，权限实例由宿主按需注册到 `STPermissionCenter`；
/// 未注册的权限不会被访问，也不会触发系统弹窗。
///
/// 所有成员在主线程调用。
@MainActor
public protocol STPermission: AnyObject {

    /// 权限种类，用于注册与查询。
    var kind: STPermissionKind { get }

    /// 申请前 Info.plist 中必须存在的用途描述键；为空表示无需声明。
    var requiredInfoPlistKeys: [String] { get }

    /// 查询当前授权状态，不触发系统弹窗。
    func status() async -> STPermissionStatus

    /// 申请授权，返回申请后的最终状态；已决定过时系统不会重复弹窗。
    func request() async -> STPermissionStatus
}

public extension STPermission {

    var requiredInfoPlistKeys: [String] { [] }
}

/// Info.plist 用途描述检查。
///
/// 缺少用途描述时，相机 / 麦克风等能力会直接终止 App，定位等则静默拒绝；
/// 因此在真正申请前先校验，可给出可定位的错误而不是运行期崩溃。
public enum STPermissionInfoPlist {

    /// 指定键是否已在主 Bundle 中声明且非空。
    public static func isDeclared(_ key: String) -> Bool {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return false
        }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
