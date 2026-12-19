//
//  STAppConfiguration.swift
//  STCore
//

import Foundation

public enum STAppLogLevel: String, Sendable, CaseIterable {
    case debug
    case info
    case warning
    case error
    case fatal
}

public struct STEndpointKey: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
}

public struct STCredentialKey: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
}

public extension STEndpointKey {
    static let main: Self = "main"
}

public extension STCredentialKey {
    static let `default`: Self = "default"
}

/// 凭证运行时取值闭包；初始化配置快照时解析一次并固化结果。
/// 返回 nil 或空串表示不覆盖静态凭证值。
public typealias STCredentialProvider = @Sendable () -> String?

/// 宿主注入的只读配置快照，由 `STBootstrapContext.configuration` 分发给各模块。
/// 骨架不感知环境名称与环境数量，端点、凭证与日志策略完全使用宿主提供的值。
public struct STAppConfiguration: Sendable {
    public let endpoints: [STEndpointKey: URL]
    public let credentials: [STCredentialKey: String]
    public let minimumLogLevel: STAppLogLevel
    public let httpLogEnabled: Bool

    public init(
        endpoints: [STEndpointKey: URL] = [:],
        credentials: [STCredentialKey: String] = [:],
        credentialProviders: [STCredentialKey: STCredentialProvider] = [:],
        minimumLogLevel: STAppLogLevel = .warning,
        httpLogEnabled: Bool = false
    ) {
        self.endpoints = endpoints
        var resolvedCredentials = credentials
        for (key, provider) in credentialProviders {
            if let value = provider(), !value.isEmpty {
                resolvedCredentials[key] = value
            }
        }
        self.credentials = resolvedCredentials
        self.minimumLogLevel = minimumLogLevel
        self.httpLogEnabled = httpLogEnabled
    }

    /// 宿主未注入配置时的空配置：保证无配置启动路径可用，不抛配置错误。
    /// 端点/凭证为空，调用 `endpoint(_:)` / `credential(_:)` 仍会报明确错误。
    public static let fallback = STAppConfiguration()

    public func endpoint(_ key: STEndpointKey) throws -> URL {
        guard let value = endpoints[key] else {
            throw STConfigurationError.missingEndpoint(key)
        }
        return value
    }

    public func credential(_ key: STCredentialKey) throws -> String {
        guard let value = credentials[key], !value.isEmpty else {
            throw STConfigurationError.missingCredential(key)
        }
        return value
    }
}

public enum STConfigurationError: Error, Sendable, Equatable {
    case missingEndpoint(STEndpointKey)
    case missingCredential(STCredentialKey)
}

extension STConfigurationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .missingEndpoint(key):
            return "Missing endpoint '\(key.rawValue)'."
        case let .missingCredential(key):
            return "Missing credential '\(key.rawValue)'."
        }
    }
}
