//
//  STErrorBridgeTests.swift
//  STBaseProjectTests
//

import XCTest
@testable import STBaseProject

final class STErrorBridgeTests: XCTestCase {

    // MARK: - 安全

    func testCryptoErrorMapping() {
        XCTAssertEqual(STCryptoError.invalidData.stError.domain, .securityCrypto)
        XCTAssertEqual(STCryptoError.invalidData.stError.code, 0)
        XCTAssertEqual(STCryptoError.invalidTag.stError.code, 6)
        XCTAssertEqual(STCryptoError.invalidIterations.stError.code, 10)
    }

    func testKeychainErrorMapping() {
        let notFound = STKeychainError.itemNotFound.stError
        XCTAssertEqual(notFound.domain, .securityKeychain)
        XCTAssertEqual(notFound.code, 0)

        let unhandled = STKeychainError.unhandledError(status: -25300).stError
        XCTAssertEqual(unhandled.code, 4)
        XCTAssertEqual(unhandled.metadata["osStatus"], "-25300")

        XCTAssertEqual(STKeychainError.biometricNotInteractive.stError.code, 9)
    }

    // MARK: - 网络

    func testHTTPErrorMapping() {
        XCTAssertEqual(STHTTPError.invalidURL.stError.code, 0)
        XCTAssertEqual(STHTTPError.noData.stError.code, 1)
        XCTAssertEqual(STHTTPError.decodingError.stError.code, 2)
        XCTAssertEqual(STHTTPError.networkError(URLError(.badServerResponse)).stError.code, 3)
        XCTAssertEqual(STHTTPError.serverError(500).stError.code, 4)
        XCTAssertEqual(STHTTPError.timeout.stError.code, 5)
        XCTAssertEqual(STHTTPError.cancelled.stError.code, 6)
        let all: [STHTTPError] = [.invalidURL, .noData, .decodingError, .serverError(500), .timeout, .cancelled]
        for error in all {
            XCTAssertEqual(error.stError.domain, .networkHTTP)
        }
    }

    func testHTTPErrorRetrySemantics() {
        XCTAssertTrue(STHTTPError.networkError(URLError(.notConnectedToInternet)).stError.isRetryable)
        XCTAssertTrue(STHTTPError.timeout.stError.isRetryable)
        XCTAssertFalse(STHTTPError.cancelled.stError.isRetryable)
        XCTAssertFalse(STHTTPError.invalidURL.stError.isRetryable)
        XCTAssertFalse(STHTTPError.serverError(404).stError.isRetryable)
        XCTAssertTrue(STHTTPError.serverError(503).stError.isRetryable)
    }

    func testHTTPErrorMetadataAndUnderlying() {
        let server = STHTTPError.serverError(404).stError
        XCTAssertEqual(server.metadata["statusCode"], "404")

        let urlError = URLError(.notConnectedToInternet)
        let network = STHTTPError.networkError(urlError).stError
        XCTAssertTrue(network.underlying is URLError)
        XCTAssertEqual((network.underlying as? URLError)?.code, .notConnectedToInternet)
    }

    func testSSLPinningErrorMapping() {
        XCTAssertEqual(STSSLPinningConfigError.invalidCertificateData.stError.domain, .networkSSL)
        XCTAssertEqual(STSSLPinningConfigError.invalidCertificateData.stError.code, 0)
        XCTAssertEqual(STSSLPinningConfigError.publicKeyExtractionFailed.stError.code, 1)
    }

    func testWebSocketErrorMapping() {
        XCTAssertEqual(STWebSocketError.invalidURL.stError.code, 0)
        XCTAssertFalse(STWebSocketError.invalidURL.stError.isRetryable)
        XCTAssertEqual(STWebSocketError.notConnected.stError.code, 1)
        XCTAssertEqual(STWebSocketError.sendFailed(underlying: URLError(.networkConnectionLost)).stError.code, 2)
        XCTAssertTrue(STWebSocketError.sendFailed(underlying: URLError(.networkConnectionLost)).stError.isRetryable)
        XCTAssertEqual(STWebSocketError.receiveFailed(underlying: URLError(.networkConnectionLost)).stError.code, 3)
        XCTAssertEqual(STWebSocketError.heartbeatTimeout.stError.code, 4)
        XCTAssertEqual(STWebSocketError.encodingFailed.stError.code, 5)
        XCTAssertFalse(STWebSocketError.encodingFailed.stError.isRetryable)

        let all: [STWebSocketError] = [
            .invalidURL, .notConnected,
            .sendFailed(underlying: URLError(.unknown)),
            .receiveFailed(underlying: URLError(.unknown)),
            .heartbeatTimeout, .encodingFailed
        ]
        for error in all {
            XCTAssertEqual(error.stError.domain, .networkWebSocket)
            XCTAssertFalse(error.stError.message.isEmpty)
        }
    }

    // MARK: - 媒体 / 工具 / 配置

    func testImageErrorMapping() {
        XCTAssertEqual(STImageError.invalidData.stError.domain, .mediaImage)
        XCTAssertEqual(STImageError.invalidData.stError.code, 0)
        XCTAssertEqual(STImageError.photoLibraryPermissionDenied.stError.code, 1)
    }

    func testJSONErrorMapping() {
        XCTAssertEqual(STJSONError.invalidJSON.stError.domain, .json)
        XCTAssertEqual(STJSONError.invalidJSON.stError.code, 0)
        XCTAssertEqual(STJSONError.fileWriteFailed.stError.code, 6)
    }

    func testCountdownTimerErrorMapping() {
        typealias CountdownError = STCountdownTimer.STCountdownTimerError
        XCTAssertEqual(CountdownError.timerAlreadyRunning.stError.domain, .timer)
        XCTAssertEqual(CountdownError.timerAlreadyRunning.stError.code, 0)
        XCTAssertEqual(CountdownError.systemInterruption.stError.code, 3)
    }

    func testOrientationErrorMapping() {
        XCTAssertEqual(STOrientationError.windowSceneUnavailable.stError.domain, .configOrientation)
        XCTAssertEqual(STOrientationError.windowSceneUnavailable.stError.code, 0)

        let cause = URLError(.unknown)
        let geometry = STOrientationError.geometryUpdateFailed(cause).stError
        XCTAssertEqual(geometry.code, 1)
        XCTAssertTrue(geometry.underlying is URLError)
    }

    // MARK: - 业务层

    func testBaseErrorMapping() {
        XCTAssertEqual(STBaseError.success.stError.domain, .business)
        XCTAssertEqual(STBaseError.success.stError.code, 0)

        let network = STBaseError.networkError("超时").stError
        XCTAssertEqual(network.domain, .network)
        XCTAssertEqual(network.code, -1001)
        XCTAssertTrue(network.isRetryable)

        XCTAssertEqual(STBaseError.dataError("坏数据").stError.code, -1002)
        XCTAssertEqual(STBaseError.dataError("坏数据").stError.domain, .data)
        XCTAssertEqual(STBaseError.validationError("格式错").stError.code, -1003)
        XCTAssertEqual(STBaseError.validationError("格式错").stError.domain, .validation)

        let business = STBaseError.businessError(code: 1001, message: "账户被冻结").stError
        XCTAssertEqual(business.domain, .business)
        XCTAssertEqual(business.code, 1001)
        XCTAssertEqual(business.message, "账户被冻结")

        let reason = STBaseError.originErrorDescription(reason: "解析失败").stError
        XCTAssertEqual(reason.domain, .unknown)
        XCTAssertEqual(reason.code, -1005)
        XCTAssertEqual(reason.message, "解析失败")

        XCTAssertEqual(STBaseError.unknown.stError.code, -9999)
    }

    func testBaseErrorOriginDelegatesToInnerError() {
        let inner = STKeychainError.itemNotFound
        let converted = STBaseError.origin(error: inner).stError
        XCTAssertEqual(converted.domain, .securityKeychain)
        XCTAssertEqual(converted.code, 0)
        XCTAssertEqual(converted.message, inner.localizedDescription)
    }

    // MARK: - 文案一致性守卫

    /// 桥接不得改变原有面向用户的文案：
    /// 除 `STWebSocketError`（未实现 LocalizedError）外，`stError.message` 必须等于原 `localizedDescription`。
    func testMessageMatchesLocalizedDescription() {
        let samples: [any Error] = [
            STCryptoError.decryptionFailed,
            STKeychainError.biometricLockout,
            STHTTPError.serverError(500),
            STHTTPError.timeout,
            STSSLPinningConfigError.invalidCertificateData,
            STImageError.photoLibraryPermissionDenied,
            STJSONError.decodingFailed,
            STCountdownTimer.STCountdownTimerError.invalidDuration,
            STOrientationError.windowSceneUnavailable,
            STBaseError.networkError("超时"),
            STBaseError.businessError(code: 1001, message: "账户被冻结"),
            STBaseError.unknown
        ]
        for sample in samples {
            XCTAssertEqual(
                sample.stError.message,
                sample.localizedDescription,
                "\(type(of: sample)) 的桥接文案与原文案不一致"
            )
        }
    }
}
