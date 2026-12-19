//
//  STEnvironmentConfigurationTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STEnvironmentConfigurationTests: XCTestCase {
    private static let auth: STEndpointKey = "auth"
    private static let partner: STCredentialKey = "partner"

    func testValidationAcceptsMatchingEnvironmentShapes() throws {
        let configurations = STEnvironmentConfigurations(
            debug: makeValues(name: "dev"),
            adhoc: makeValues(name: "stage"),
            release: makeValues(name: "prod")
        )

        XCTAssertNoThrow(try configurations.validate())
        XCTAssertEqual(
            configurations[.release].endpoints[.main]?.absoluteString,
            "https://prod.example.com"
        )
    }

    func testValidationReportsMissingEndpointKey() {
        let incomplete = STEnvironmentConfiguration(
            endpoints: [.main: URL(string: "https://stage.example.com")!],
            credentials: [.default: "stage-default", Self.partner: "stage-partner"],
            minimumLogLevel: .info,
            httpLogEnabled: true
        )
        let configurations = STEnvironmentConfigurations(
            debug: makeValues(name: "dev"),
            adhoc: incomplete,
            release: makeValues(name: "prod")
        )

        XCTAssertThrowsError(try configurations.validate()) { error in
            guard case let STConfigurationError.inconsistentEndpointKeys(
                environment,
                missing,
                unexpected
            ) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(environment, .adhoc)
            XCTAssertEqual(missing, [Self.auth])
            XCTAssertTrue(unexpected.isEmpty)
        }
    }

    func testValidationTreatsProviderAsCredentialValue() throws {
        let providerValues = STEnvironmentConfiguration(
            endpoints: makeValues(name: "stage").endpoints,
            credentials: [.default: "stage-default"],
            credentialProviders: [Self.partner: { "runtime-partner" }],
            minimumLogLevel: .info,
            httpLogEnabled: true
        )
        let configurations = STEnvironmentConfigurations(
            debug: makeValues(name: "dev"),
            adhoc: providerValues,
            release: makeValues(name: "prod")
        )

        XCTAssertNoThrow(try configurations.validate())
    }

    private func makeValues(name: String) -> STEnvironmentConfiguration {
        STEnvironmentConfiguration(
            endpoints: [
                .main: URL(string: "https://\(name).example.com")!,
                Self.auth: URL(string: "https://auth.\(name).example.com")!
            ],
            credentials: [
                .default: "\(name)-default",
                Self.partner: "\(name)-partner"
            ],
            minimumLogLevel: .debug,
            httpLogEnabled: true
        )
    }
}
