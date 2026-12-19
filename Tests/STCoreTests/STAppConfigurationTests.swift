//
//  STAppConfigurationTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STAppConfigurationTests: XCTestCase {
    private static let auth: STEndpointKey = "auth"
    private static let partner: STCredentialKey = "partner"

    override func setUp() {
        super.setUp()
        STConfigurationCenter.shared.reset()
    }

    override func tearDown() {
        STConfigurationCenter.shared.reset()
        super.tearDown()
    }

    func testResolveSelectsInstalledEnvironmentValues() throws {
        try installValidConfiguration()

        let configuration = try STAppConfiguration.resolve(
            launchArguments: [],
            processEnvironment: ["ST_ENVIRONMENT_NAME": "AdHoc"],
            isDebugBuild: false
        )

        XCTAssertEqual(configuration.environment, .adhoc)
        XCTAssertEqual(try configuration.endpoint(.main).absoluteString, "https://stage.example.com")
        XCTAssertEqual(try configuration.endpoint(Self.auth).absoluteString, "https://auth.stage.example.com")
        XCTAssertEqual(try configuration.credential(Self.partner), "stage-partner")
        XCTAssertEqual(configuration.minimumLogLevel, .info)
        XCTAssertTrue(configuration.httpLogEnabled)
    }

    func testLaunchArgumentOverridesDebugEnvironment() throws {
        try installValidConfiguration()

        let configuration = try STAppConfiguration.resolve(
            launchArguments: ["-STEnvironment=Release"],
            processEnvironment: ["ST_ENVIRONMENT_NAME": "Debug"],
            isDebugBuild: true
        )

        XCTAssertEqual(configuration.environment, .release)
        XCTAssertFalse(configuration.httpLogEnabled)
    }

    func testReleaseIgnoresLaunchArgumentOverride() throws {
        try installValidConfiguration()

        let configuration = try STAppConfiguration.resolve(
            launchArguments: ["-STEnvironment=AdHoc"],
            processEnvironment: ["ST_ENVIRONMENT_NAME": "Release"],
            isDebugBuild: false
        )

        XCTAssertEqual(configuration.environment, .release)
    }

    func testResolveFailsBeforeInstallation() {
        XCTAssertThrowsError(
            try STAppConfiguration.resolve(
                launchArguments: [],
                processEnvironment: [:],
                isDebugBuild: true
            )
        ) { error in
            XCTAssertEqual(error as? STConfigurationError, .notInstalled)
        }
    }

    func testCredentialProviderOverridesStaticValue() throws {
        let values = makeValues(
            name: "dev",
            level: .debug,
            httpLogEnabled: true,
            credentialProviders: [Self.partner: { "runtime-partner" }]
        )
        let configuration = STAppConfiguration(environment: .debug, values: values)

        XCTAssertEqual(try configuration.credential(Self.partner), "runtime-partner")
    }

    func testMissingNamedValueThrows() {
        let configuration = STAppConfiguration(
            environment: .debug,
            values: STEnvironmentConfiguration(
                endpoints: [.main: URL(string: "https://dev.example.com")!],
                minimumLogLevel: .debug,
                httpLogEnabled: true
            )
        )

        XCTAssertThrowsError(try configuration.endpoint(Self.auth))
        XCTAssertThrowsError(try configuration.credential(Self.partner))
    }

    func testBootstrapContextAcceptsExplicitConfiguration() throws {
        let configuration = STAppConfiguration(
            environment: .adhoc,
            values: makeValues(name: "stage", level: .info, httpLogEnabled: true)
        )

        let context = STBootstrapContext(configuration: configuration)

        let resolved = try XCTUnwrap(context.configuration)
        XCTAssertEqual(resolved.environment, .adhoc)
        XCTAssertEqual(try resolved.credential(Self.partner), "stage-partner")
    }

    private func installValidConfiguration() throws {
        try STAppConfiguration.install(
            debug: makeValues(name: "dev", level: .debug, httpLogEnabled: true),
            adhoc: makeValues(name: "stage", level: .info, httpLogEnabled: true),
            release: makeValues(name: "prod", level: .warning, httpLogEnabled: false)
        )
    }

    private func makeValues(
        name: String,
        level: STAppLogLevel,
        httpLogEnabled: Bool,
        credentialProviders: [STCredentialKey: @Sendable () -> String?] = [:]
    ) -> STEnvironmentConfiguration {
        STEnvironmentConfiguration(
            endpoints: [
                .main: URL(string: "https://\(name).example.com")!,
                Self.auth: URL(string: "https://auth.\(name).example.com")!
            ],
            credentials: [
                .default: "\(name)-default",
                Self.partner: "\(name)-partner"
            ],
            credentialProviders: credentialProviders,
            minimumLogLevel: level,
            httpLogEnabled: httpLogEnabled
        )
    }
}
