//
//  STAppConfiguration.swift
//  STCore
//

import Foundation

/// 负责安装宿主配置、选择当前环境，并向各模块分发解析后的配置。
public struct STAppConfiguration: Sendable {
    public let environment: STAppEnvironment
    public let endpoints: [STEndpointKey: URL]
    public let credentials: [STCredentialKey: String]
    public let minimumLogLevel: STAppLogLevel
    public let httpLogEnabled: Bool

    public init(environment: STAppEnvironment, values: STEnvironmentConfiguration) {
        self.environment = environment
        endpoints = values.endpoints
        credentials = values.resolvedCredentials()
        minimumLogLevel = values.minimumLogLevel
        httpLogEnabled = values.httpLogEnabled
    }

    /// 宿主未安装配置时的空配置：保证无配置启动路径可用，不抛 `notInstalled`。
    /// 端点/凭证为空，调用 `endpoint(_:)` / `credential(_:)` 仍会报明确错误。
    public static let fallback = STAppConfiguration(
        environment: {
            #if DEBUG
            return .debug
            #else
            return .release
            #endif
        }(),
        values: STEnvironmentConfiguration(
            endpoints: [:],
            minimumLogLevel: .warning,
            httpLogEnabled: false
        )
    )

    public static func install(
        debug: STEnvironmentConfiguration,
        adhoc: STEnvironmentConfiguration,
        release: STEnvironmentConfiguration
    ) throws {
        let configurations = STEnvironmentConfigurations(
            debug: debug,
            adhoc: adhoc,
            release: release
        )
        try configurations.validate()
        STConfigurationCenter.shared.install(configurations)
    }

    public static func resolve(
        launchArguments: [String] = ProcessInfo.processInfo.arguments,
        processEnvironment: [String: String] = ProcessInfo.processInfo.environment,
        isDebugBuild: Bool = {
            #if DEBUG
            return true
            #else
            return false
            #endif
        }()
    ) throws -> STAppConfiguration {
        let info = Bundle.main.infoDictionary ?? [:]
        var environment = STAppEnvironment(
            rawValue: stringValue(info["STEnvironment"])
                ?? processEnvironment["ST_ENVIRONMENT_NAME"]
                ?? ""
        ) ?? (isDebugBuild ? .debug : .release)

        let overrideAllowed = isDebugBuild
            || boolValue(info["STAllowRuntimeEnvOverride"])
            || environment != .release
        if overrideAllowed, let overridden = overrideEnvironment(from: launchArguments) {
            environment = overridden
        }

        guard let configurations = STConfigurationCenter.shared.currentConfigurations() else {
            throw STConfigurationError.notInstalled
        }
        return STAppConfiguration(environment: environment, values: configurations[environment])
    }

    public func endpoint(_ key: STEndpointKey) throws -> URL {
        guard let value = endpoints[key] else {
            throw STConfigurationError.missingEndpoint(key, environment: environment)
        }
        return value
    }

    public func credential(_ key: STCredentialKey) throws -> String {
        guard let value = credentials[key], !value.isEmpty else {
            throw STConfigurationError.missingCredential(key, environment: environment)
        }
        return value
    }

    private static func overrideEnvironment(from arguments: [String]) -> STAppEnvironment? {
        for argument in arguments {
            for prefix in ["-STEnvironment=", "--STEnvironment="] where argument.hasPrefix(prefix) {
                let rawValue = String(argument.dropFirst(prefix.count))
                return STAppEnvironment(rawValue: rawValue)
                    ?? STAppEnvironment(rawValue: rawValue.capitalized)
            }
        }
        return nil
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func boolValue(_ value: Any?) -> Bool {
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            return ["1", "yes", "true"].contains(string.lowercased())
        }
        return false
    }
}

final class STConfigurationCenter: @unchecked Sendable {
    static let shared = STConfigurationCenter()

    private let lock = NSLock()
    private var configurations: STEnvironmentConfigurations?

    private init() {}

    func install(_ configurations: STEnvironmentConfigurations) {
        lock.lock()
        defer { lock.unlock() }
        self.configurations = configurations
    }

    func currentConfigurations() -> STEnvironmentConfigurations? {
        lock.lock()
        defer { lock.unlock() }
        return configurations
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        configurations = nil
    }
}
