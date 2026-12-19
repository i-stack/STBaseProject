//
//  STEnvironmentConfiguration.swift
//  STCore
//

import Foundation

public enum STAppEnvironment: String, Sendable, CaseIterable {
    case debug = "Debug"
    case adhoc = "AdHoc"
    case release = "Release"
}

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

/// 一个环境下由宿主提供的完整配置值集合。
public struct STEnvironmentConfiguration: Sendable {
    public let endpoints: [STEndpointKey: URL]
    public let credentials: [STCredentialKey: String]
    public let credentialProviders: [STCredentialKey: @Sendable () -> String?]
    public let minimumLogLevel: STAppLogLevel
    public let httpLogEnabled: Bool

    public init(
        endpoints: [STEndpointKey: URL],
        credentials: [STCredentialKey: String] = [:],
        credentialProviders: [STCredentialKey: @Sendable () -> String?] = [:],
        minimumLogLevel: STAppLogLevel,
        httpLogEnabled: Bool
    ) {
        self.endpoints = endpoints
        self.credentials = credentials
        self.credentialProviders = credentialProviders
        self.minimumLogLevel = minimumLogLevel
        self.httpLogEnabled = httpLogEnabled
    }

    var credentialKeys: Set<STCredentialKey> {
        Set(credentials.keys).union(credentialProviders.keys)
    }

    func resolvedCredentials() -> [STCredentialKey: String] {
        var values = credentials
        for (key, provider) in credentialProviders {
            if let value = provider(), !value.isEmpty {
                values[key] = value
            }
        }
        return values
    }
}

public enum STConfigurationError: Error, Sendable, Equatable {
    case notInstalled
    case inconsistentEndpointKeys(
        environment: STAppEnvironment,
        missing: Set<STEndpointKey>,
        unexpected: Set<STEndpointKey>
    )
    case inconsistentCredentialKeys(
        environment: STAppEnvironment,
        missing: Set<STCredentialKey>,
        unexpected: Set<STCredentialKey>
    )
    case missingEndpoint(STEndpointKey, environment: STAppEnvironment)
    case missingCredential(STCredentialKey, environment: STAppEnvironment)
}

extension STConfigurationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "STAppConfiguration.install(...) must be called before resolving configuration."
        case let .inconsistentEndpointKeys(environment, missing, unexpected):
            return Self.keyMismatchDescription(
                category: "endpoint",
                environment: environment,
                missing: missing.map(\.rawValue),
                unexpected: unexpected.map(\.rawValue)
            )
        case let .inconsistentCredentialKeys(environment, missing, unexpected):
            return Self.keyMismatchDescription(
                category: "credential",
                environment: environment,
                missing: missing.map(\.rawValue),
                unexpected: unexpected.map(\.rawValue)
            )
        case let .missingEndpoint(key, environment):
            return "Missing endpoint '\(key.rawValue)' for \(environment.rawValue)."
        case let .missingCredential(key, environment):
            return "Missing credential '\(key.rawValue)' for \(environment.rawValue)."
        }
    }

    private static func keyMismatchDescription(
        category: String,
        environment: STAppEnvironment,
        missing: [String],
        unexpected: [String]
    ) -> String {
        "Inconsistent \(category) keys for \(environment.rawValue). "
            + "Missing: \(missing.sorted()); unexpected: \(unexpected.sorted())."
    }
}

struct STEnvironmentConfigurations: Sendable {
    let debug: STEnvironmentConfiguration
    let adhoc: STEnvironmentConfiguration
    let release: STEnvironmentConfiguration

    subscript(environment: STAppEnvironment) -> STEnvironmentConfiguration {
        switch environment {
        case .debug: debug
        case .adhoc: adhoc
        case .release: release
        }
    }

    func validate() throws {
        let expectedEndpoints = Set(debug.endpoints.keys)
        let expectedCredentials = debug.credentialKeys

        for environment in [STAppEnvironment.adhoc, .release] {
            let values = self[environment]
            let endpointKeys = Set(values.endpoints.keys)
            guard endpointKeys == expectedEndpoints else {
                throw STConfigurationError.inconsistentEndpointKeys(
                    environment: environment,
                    missing: expectedEndpoints.subtracting(endpointKeys),
                    unexpected: endpointKeys.subtracting(expectedEndpoints)
                )
            }

            let credentialKeys = values.credentialKeys
            guard credentialKeys == expectedCredentials else {
                throw STConfigurationError.inconsistentCredentialKeys(
                    environment: environment,
                    missing: expectedCredentials.subtracting(credentialKeys),
                    unexpected: credentialKeys.subtracting(expectedCredentials)
                )
            }
        }
    }
}
