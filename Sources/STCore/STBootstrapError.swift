//
//  STBootstrapError.swift
//  STCore
//

import Foundation

/// 启动过程中单个模块的失败记录。
public struct STModuleFailure: Equatable, Sendable {

    public let identifier: String
    public let message: String

    public init(identifier: String, message: String) {
        self.identifier = identifier
        self.message = message
    }
}

/// 启动编排错误。
public enum STBootstrapError: Error, LocalizedError {

    /// 模块标识重复。
    case duplicateModule(String)
    /// 模块启动已开始，注册已关闭。
    case registrationClosed
    /// 单个模块启动失败（failFast 策略）。
    case moduleFailed(STModuleFailure)
    /// 多个模块启动失败（continue 策略）。
    case modulesFailed([STModuleFailure])

    public var errorDescription: String? {
        switch self {
        case .duplicateModule(let identifier):
            return "模块标识重复: \(identifier)"
        case .registrationClosed:
            return "模块启动已开始，无法继续注册"
        case .moduleFailed(let failure):
            return "模块启动失败: \(failure.identifier) - \(failure.message)"
        case .modulesFailed(let failures):
            let detail = failures.map { "\($0.identifier): \($0.message)" }.joined(separator: "; ")
            return "\(failures.count) 个模块启动失败: \(detail)"
        }
    }
}

extension STBootstrapError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .duplicateModule:  code = 0
        case .moduleFailed:     code = 1
        case .modulesFailed:    code = 2
        case .registrationClosed: code = 3
        }
        return STError(
            domain: .module,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}
