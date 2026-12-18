//
//  STError.swift
//  STCore
//

import Foundation

/// 统一错误模型。
///
/// 设计约定：
/// - `domain` + `code` 是稳定的机器可判定标识，供上报、埋点与重试策略使用；
/// - `message` 是面向用户与日志的可读文案；
/// - `underlying` 保留原始错误，便于按类型恢复（如 `URLError`）；
/// - 该类型未声明 `Sendable`：`underlying` 持有任意 `Error`，跨并发域传递前请先降级为文案与码值。
public struct STError: Error, LocalizedError, CustomStringConvertible, CustomDebugStringConvertible {

    /// 错误域。
    public let domain: STErrorDomain
    /// 域内稳定的错误码，发布后不再调整。
    public let code: Int
    /// 可读文案。
    public let message: String
    /// 原始错误（若有）。
    public let underlying: (any Error)?
    /// 是否值得重试。
    public let isRetryable: Bool
    /// 诊断用附加信息（如 HTTP 状态码、OSStatus）。
    public let metadata: [String: String]

    public init(
        domain: STErrorDomain,
        code: Int,
        message: String,
        underlying: (any Error)? = nil,
        isRetryable: Bool = false,
        metadata: [String: String] = [:]
    ) {
        self.domain = domain
        self.code = code
        self.message = message
        self.underlying = underlying
        self.isRetryable = isRetryable
        self.metadata = metadata
    }

    /// 将任意错误包装为 `STError`，文案沿用原错误的 `localizedDescription`。
    public init(
        wrapping error: any Error,
        domain: STErrorDomain = .unknown,
        code: Int = 0,
        isRetryable: Bool = false,
        metadata: [String: String] = [:]
    ) {
        self.init(
            domain: domain,
            code: code,
            message: error.localizedDescription,
            underlying: error,
            isRetryable: isRetryable,
            metadata: metadata
        )
    }

    public var errorDescription: String? { message }

    public var description: String {
        "[\(domain.rawValue):\(code)] \(message)"
    }

    public var debugDescription: String {
        var parts = [
            "domain=\(domain.rawValue)",
            "code=\(code)",
            "message=\(message)",
            "retryable=\(isRetryable)"
        ]
        if !metadata.isEmpty {
            let sorted = metadata.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
            parts.append("metadata={\(sorted.joined(separator: ", "))}")
        }
        if let underlying {
            parts.append("underlying=\(String(reflecting: underlying))")
        }
        return "STError(\(parts.joined(separator: ", ")))"
    }
}
