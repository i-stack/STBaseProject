//
//  STContainerError.swift
//  STCore
//

import Foundation

/// 依赖注入容器错误。
public enum STContainerError: Error, LocalizedError, Equatable {

    /// 类型未注册。
    case notRegistered(String)
    /// 工厂返回类型与解析键不一致。
    case typeMismatch(String)
    /// 检测到循环依赖，关联值为解析路径。
    case circularDependency([String])

    public var errorDescription: String? {
        switch self {
        case .notRegistered(let name):
            return "依赖未注册: \(name)"
        case .typeMismatch(let name):
            return "依赖类型不匹配: \(name)"
        case .circularDependency(let path):
            return "检测到循环依赖: \(path.joined(separator: " -> "))"
        }
    }
}

extension STContainerError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .notRegistered:    code = 0
        case .typeMismatch:     code = 1
        case .circularDependency: code = 2
        }
        return STError(
            domain: .container,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}
