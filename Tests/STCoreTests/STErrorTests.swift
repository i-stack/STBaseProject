//
//  STErrorTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STErrorTests: XCTestCase {

    // MARK: - 初始化默认值

    func testDefaultValues() {
        let error = STError(domain: .networkHTTP, code: 3, message: "boom")
        XCTAssertEqual(error.domain, .networkHTTP)
        XCTAssertEqual(error.code, 3)
        XCTAssertEqual(error.message, "boom")
        XCTAssertNil(error.underlying)
        XCTAssertFalse(error.isRetryable)
        XCTAssertTrue(error.metadata.isEmpty)
    }

    func testWrappingErrorUsesLocalizedDescription() {
        let nsError = NSError(domain: "com.test.origin", code: 42)
        let error = STError(wrapping: nsError)
        XCTAssertEqual(error.domain, .unknown)
        XCTAssertEqual(error.code, 0)
        XCTAssertEqual(error.message, nsError.localizedDescription)
        XCTAssertFalse(error.isRetryable)
        XCTAssertNotNil(error.underlying)
    }

    func testWrappingErrorHonorsExplicitParameters() {
        let nsError = NSError(domain: "com.test.origin", code: 42)
        let error = STError(
            wrapping: nsError,
            domain: .data,
            code: 9,
            isRetryable: true,
            metadata: ["path": "/tmp/a.json"]
        )
        XCTAssertEqual(error.domain, .data)
        XCTAssertEqual(error.code, 9)
        XCTAssertTrue(error.isRetryable)
        XCTAssertEqual(error.metadata["path"], "/tmp/a.json")
    }

    // MARK: - 文案与描述

    func testErrorDescriptionEqualsMessage() {
        let error = STError(domain: .validation, code: 1, message: "手机号格式不正确")
        XCTAssertEqual(error.errorDescription, "手机号格式不正确")
        XCTAssertEqual(error.localizedDescription, "手机号格式不正确")
    }

    func testDescriptionFormat() {
        let error = STError(domain: .mediaImage, code: 2, message: "坏数据")
        XCTAssertEqual(error.description, "[media.image:2] 坏数据")
    }

    func testDebugDescriptionContainsStableFields() {
        let error = STError(
            domain: .networkHTTP,
            code: 4,
            message: "Server error: 503",
            metadata: ["statusCode": "503", "attempt": "2"]
        )
        let debug = error.debugDescription
        XCTAssertTrue(debug.hasPrefix("STError("))
        XCTAssertTrue(debug.contains("domain=network.http"))
        XCTAssertTrue(debug.contains("code=4"))
        XCTAssertTrue(debug.contains("retryable=false"))
        XCTAssertTrue(debug.contains("metadata={attempt=2, statusCode=503}"))
    }

    // MARK: - 域

    func testStringLiteralDomain() {
        let domain: STErrorDomain = "location"
        XCTAssertEqual(domain.rawValue, "location")
        XCTAssertEqual(domain, STErrorDomain(rawValue: "location"))
        XCTAssertNotEqual(domain, .unknown)
    }

    // MARK: - Error.stError 归一

    func testSTErrorPassthrough() {
        let original = STError(domain: .timer, code: 7, message: "tick")
        let converted = (original as any Error).stError
        XCTAssertEqual(converted.domain, .timer)
        XCTAssertEqual(converted.code, 7)
        XCTAssertEqual(converted.message, "tick")
    }

    func testConvertibleTakesPrecedence() {
        let converted = ConvertibleTestError().stError
        XCTAssertEqual(converted.domain, "custom.domain")
        XCTAssertEqual(converted.code, 7)
        XCTAssertEqual(converted.message, "custom")
    }

    func testForeignErrorIsWrappedAsUnknown() {
        let nsError = NSError(domain: "com.test.foreign", code: 500)
        let converted = (nsError as any Error).stError
        XCTAssertEqual(converted.domain, .unknown)
        XCTAssertEqual(converted.code, 0)
        XCTAssertEqual(converted.message, nsError.localizedDescription)

        let underlying = converted.underlying as NSError?
        XCTAssertEqual(underlying?.domain, "com.test.foreign")
        XCTAssertEqual(underlying?.code, 500)
    }
}

// MARK: - 测试辅助

private struct ConvertibleTestError: Error, STErrorConvertible {

    var stError: STError {
        STError(domain: "custom.domain", code: 7, message: "custom")
    }
}
