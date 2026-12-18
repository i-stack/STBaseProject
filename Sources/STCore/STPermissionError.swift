//
//  STPermissionError.swift
//  STCore
//

import Foundation

/// 权限注册与申请错误。
public enum STPermissionError: Error, LocalizedError, Equatable {

    /// 权限未注册到 `STPermissionCenter`。
    case notRegistered(STPermissionKind)
    /// Info.plist 缺少必要的用途描述。
    case missingUsageDescription(String)

    public var errorDescription: String? {
        switch self {
        case .notRegistered(let kind):
            return "权限未注册: \(kind.rawValue)"
        case .missingUsageDescription(let key):
            return "Info.plist 缺少用途描述: \(key)"
        }
    }
}

extension STPermissionError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .notRegistered:        code = 0
        case .missingUsageDescription: code = 1
        }
        return STError(
            domain: .permission,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}
