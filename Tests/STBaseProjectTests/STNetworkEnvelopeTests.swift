//
//  STNetworkEnvelopeTests.swift
//  STBaseProjectTests
//

import XCTest
@testable import STBaseProject

final class STNetworkEnvelopeTests: XCTestCase {

    private let config = STResponseEnvelopeConfig(
        codeKey: "status",
        messageKey: "msg",
        dataKey: "payload",
        successCodes: [0, 200],
        authExpiredCodes: [401, 10001]
    )

    private func envelope(code: Int, message: String, payload: String) -> Data {
        let json = """
        {"status":\(code),"msg":"\(message)","payload":"\(payload)"}
        """
        return Data(json.utf8)
    }

    // MARK: - 可配置字段名与码值

    func testParseSuccessWithCustomKeysReplacesInnerData() throws {
        let data = envelope(code: 0, message: "ok", payload: "hello")
        let result = STEnvelopeParser.parse(data: data, config: config)
        XCTAssertNil(result.error)
        XCTAssertFalse(result.isAuthExpired)
        XCTAssertEqual(result.code, 0)
        let decoded = try XCTUnwrap(result.data)
        XCTAssertEqual(String(data: decoded, encoding: .utf8), "\"hello\"")
    }

    func testParseAuthExpiredCode() {
        let data = envelope(code: 10001, message: "login expired", payload: "")
        let result = STEnvelopeParser.parse(data: data, config: config)
        XCTAssertTrue(result.isAuthExpired)
        XCTAssertEqual(result.code, 10001)
        guard case .business(let code, let message) = result.error else {
            return XCTFail("expected business error")
        }
        XCTAssertEqual(code, 10001)
        XCTAssertEqual(message, "login expired")
    }

    func testParseBusinessFailureCode() {
        let data = envelope(code: 5001, message: "参数错误", payload: "")
        let result = STEnvelopeParser.parse(data: data, config: config)
        XCTAssertFalse(result.isAuthExpired)
        guard case .business(let code, let message) = result.error else {
            return XCTFail("expected business error")
        }
        XCTAssertEqual(code, 5001)
        XCTAssertEqual(message, "参数错误")
    }

    // MARK: - 裸响应透传

    func testNilConfigPassesThrough() {
        let data = envelope(code: 0, message: "ok", payload: "hello")
        let result = STEnvelopeParser.parse(data: data, config: nil)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.data, data)
    }

    func testMissingCodeKeyPassesThroughAsBareResponse() {
        let data = Data(#"{"data":{"id":1}}"#.utf8)
        let result = STEnvelopeParser.parse(data: data, config: config)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.data, data)
    }

    func testNonJSONObjectPassesThrough() {
        let data = Data("plain text".utf8)
        let result = STEnvelopeParser.parse(data: data, config: config)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.data, data)
    }

    // MARK: - 错误桥接

    func testBusinessErrorBridgeMapping() {
        let error = STHTTPError.business(code: 5001, message: "参数错误")
        let stError = error.stError
        XCTAssertEqual(stError.domain, .networkHTTP)
        XCTAssertEqual(stError.code, 5001)
        XCTAssertFalse(stError.isRetryable)
        XCTAssertEqual(stError.metadata["message"], "参数错误")
    }
}
