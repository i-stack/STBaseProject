//
//  STErrorConvertible.swift
//  STCore
//

import Foundation

/// 既有错误类型归一到 `STError` 的适配协议。
///
/// 实现方应在扩展中提供映射，保持原有 `localizedDescription` 不变。
public protocol STErrorConvertible {

    /// 归一后的统一错误。
    var stError: STError { get }
}

public extension Error {

    /// 归一到 `STError`：
    /// - `STError` 原样返回；
    /// - 遵循 `STErrorConvertible` 的走其实现；
    /// - 其余包装为 `unknown` 域、码值 `0`。
    var stError: STError {
        if let error = self as? STError {
            return error
        }
        if let convertible = self as? any STErrorConvertible {
            return convertible.stError
        }
        return STError(wrapping: self)
    }
}
