//
//  STAppConfigurationTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STAppConfigurationTests: XCTestCase {
    private static let auth: STEndpointKey = "auth"
    private static let partner: STCredentialKey = "partner"

    func testInitExposesEndpointsCredentialsAndLoggingPolicy() throws {
        let configuration = makeConfiguration()

        XCTAssertEqual(configuration.endpoints[.main]?.absoluteString, "https://dev.example.com")
        XCTAssertEqual(try configuration.endpoint(Self.auth).absoluteString, "https://auth.dev.example.com")
        XCTAssertEqual(try configuration.credential(.default), "dev-default")
        XCTAssertEqual(try configuration.credential(Self.partner), "dev-partner")
        XCTAssertEqual(configuration.minimumLogLevel, .debug)
        XCTAssertTrue(configuration.httpLogEnabled)
    }

    func testCredentialProviderOverridesStaticValue() throws {
        let configuration = STAppConfiguration(
            endpoints: [.main: URL(string: "https://dev.example.com")!],
            credentials: [.default: "static-default", Self.partner: "static-partner"],
            credentialProviders: [Self.partner: { "runtime-partner" }],
            minimumLogLevel: .debug,
            httpLogEnabled: true
        )

        XCTAssertEqual(try configuration.credential(Self.partner), "runtime-partner")
        XCTAssertEqual(try configuration.credential(.default), "static-default")
    }

    func testNilOrEmptyProviderDoesNotOverrideCredentials() throws {
        let configuration = STAppConfiguration(
            endpoints: [.main: URL(string: "https://dev.example.com")!],
            credentials: [Self.partner: "static-partner"],
            credentialProviders: [
                Self.partner: { nil },
                "empty": { "" }
            ],
            minimumLogLevel: .debug,
            httpLogEnabled: true
        )

        XCTAssertEqual(try configuration.credential(Self.partner), "static-partner")
        XCTAssertNil(configuration.credentials["empty"])
    }

    func testMissingNamedValueThrows() {
        let configuration = makeConfiguration(endpoints: [:], credentials: [:])

        XCTAssertThrowsError(try configuration.endpoint(Self.auth)) { error in
            XCTAssertEqual(error as? STConfigurationError, .missingEndpoint(Self.auth))
        }
        XCTAssertThrowsError(try configuration.credential(Self.partner)) { error in
            XCTAssertEqual(error as? STConfigurationError, .missingCredential(Self.partner))
        }
    }

    func testFallbackHasNoValuesAndSafeLoggingDefaults() {
        XCTAssertTrue(STAppConfiguration.fallback.endpoints.isEmpty)
        XCTAssertTrue(STAppConfiguration.fallback.credentials.isEmpty)
        XCTAssertEqual(STAppConfiguration.fallback.minimumLogLevel, .warning)
        XCTAssertFalse(STAppConfiguration.fallback.httpLogEnabled)
        XCTAssertThrowsError(try STAppConfiguration.fallback.endpoint(.main))
        XCTAssertThrowsError(try STAppConfiguration.fallback.credential(.default))
    }

    func testBootstrapContextDefaultsToFallbackAndAcceptsInjectedConfiguration() throws {
        XCTAssertEqual(STBootstrapContext().configuration.minimumLogLevel, .warning)

        let configuration = makeConfiguration()
        let context = STBootstrapContext(configuration: configuration)

        XCTAssertEqual(context.configuration.minimumLogLevel, .debug)
        XCTAssertEqual(
            try context.configuration.endpoint(Self.auth).absoluteString,
            "https://auth.dev.example.com"
        )
    }

    func testBootstrapDeliversInjectedConfigurationToModules() async throws {
        let bootstrap = STBootstrap(container: STContainer())
        let module = ConfigurationCaptureModule()
        try bootstrap.register(module)

        let configuration = makeConfiguration()
        try await bootstrap.start(context: STBootstrapContext(configuration: configuration))

        XCTAssertEqual(module.configuration?.minimumLogLevel, .debug)
        XCTAssertEqual(
            module.configuration?.endpoints[.main]?.absoluteString,
            "https://dev.example.com"
        )
    }

    private func makeConfiguration(
        endpoints: [STEndpointKey: URL]? = nil,
        credentials: [STCredentialKey: String]? = nil
    ) -> STAppConfiguration {
        STAppConfiguration(
            endpoints: endpoints ?? [
                .main: URL(string: "https://dev.example.com")!,
                Self.auth: URL(string: "https://auth.dev.example.com")!
            ],
            credentials: credentials ?? [
                .default: "dev-default",
                Self.partner: "dev-partner"
            ],
            minimumLogLevel: .debug,
            httpLogEnabled: true
        )
    }
}

private final class ConfigurationCaptureModule: STModule, @unchecked Sendable {
    private let lock = NSLock()
    private var storedConfiguration: STAppConfiguration?

    var configuration: STAppConfiguration? {
        lock.lock()
        defer { lock.unlock() }
        return storedConfiguration
    }

    func start(context: STBootstrapContext, container: STContainer) async throws {
        lock.lock()
        storedConfiguration = context.configuration
        lock.unlock()
    }
}
