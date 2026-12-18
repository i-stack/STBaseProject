//
//  STErrorBridge.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import Foundation

// MARK: - 安全模块

extension STCryptoError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .invalidData:          code = 0
        case .encryptionFailed:     code = 1
        case .decryptionFailed:     code = 2
        case .invalidSignature:     code = 3
        case .invalidKey:           code = 4
        case .invalidNonce:         code = 5
        case .invalidTag:           code = 6
        case .keyGenerationFailed:  code = 7
        case .unsupportedAlgorithm: code = 8
        case .invalidSalt:          code = 9
        case .invalidIterations:    code = 10
        }
        return STError(
            domain: .securityCrypto,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}

extension STKeychainError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        var metadata: [String: String] = [:]
        switch self {
        case .itemNotFound:             code = 0
        case .duplicateItem:            code = 1
        case .invalidData:              code = 2
        case .unexpectedPasswordData:   code = 3
        case .unhandledError(let status):
            code = 4
            metadata["osStatus"] = "\(status)"
        case .accessDenied:             code = 5
        case .biometricNotAvailable:    code = 6
        case .biometricNotEnrolled:     code = 7
        case .biometricLockout:         code = 8
        case .biometricNotInteractive:  code = 9
        }
        return STError(
            domain: .securityKeychain,
            code: code,
            message: errorDescription ?? "",
            underlying: self,
            metadata: metadata
        )
    }
}

// MARK: - 网络模块

extension STHTTPError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        let isRetryable: Bool
        var underlying: (any Error)?
        var metadata: [String: String] = [:]
        switch self {
        case .invalidURL:
            code = 0
            isRetryable = false
        case .noData:
            code = 1
            isRetryable = false
        case .decodingError:
            code = 2
            isRetryable = false
        case .networkError(let error):
            code = 3
            isRetryable = true
            underlying = error
        case .serverError(let statusCode):
            code = 4
            // 5xx 视为服务端瞬时故障，可重试；4xx 为请求侧问题，重试无意义。
            isRetryable = statusCode >= 500
            metadata["statusCode"] = "\(statusCode)"
        case .timeout:
            code = 5
            isRetryable = true
        case .cancelled:
            code = 6
            isRetryable = false
        }
        return STError(
            domain: .networkHTTP,
            code: code,
            message: errorDescription ?? "",
            underlying: underlying ?? self,
            isRetryable: isRetryable,
            metadata: metadata
        )
    }
}

extension STSSLPinningConfigError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .invalidCertificateData:       code = 0
        case .publicKeyExtractionFailed:    code = 1
        }
        return STError(
            domain: .networkSSL,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}

extension STWebSocketError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        let message: String
        let isRetryable: Bool
        var underlying: (any Error)?
        switch self {
        case .invalidURL:
            code = 0
            message = "无效的 WebSocket 地址"
            isRetryable = false
        case .notConnected:
            code = 1
            message = "WebSocket 未连接"
            isRetryable = true
        case .sendFailed(let error):
            code = 2
            message = "WebSocket 发送失败: \(error.localizedDescription)"
            isRetryable = true
            underlying = error
        case .receiveFailed(let error):
            code = 3
            message = "WebSocket 接收失败: \(error.localizedDescription)"
            isRetryable = true
            underlying = error
        case .heartbeatTimeout:
            code = 4
            message = "WebSocket 心跳超时"
            isRetryable = true
        case .encodingFailed:
            code = 5
            message = "WebSocket 消息编码失败"
            isRetryable = false
        }
        return STError(
            domain: .networkWebSocket,
            code: code,
            message: message,
            underlying: underlying ?? self,
            isRetryable: isRetryable
        )
    }
}

// MARK: - 媒体模块

extension STImageError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .invalidData:                  code = 0
        case .photoLibraryPermissionDenied: code = 1
        }
        return STError(
            domain: .mediaImage,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}

// MARK: - 工具与配置

extension STJSONError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .invalidJSON:      code = 0
        case .encodingFailed:   code = 1
        case .decodingFailed:   code = 2
        case .invalidPath:      code = 3
        case .fileNotFound:     code = 4
        case .fileReadFailed:   code = 5
        case .fileWriteFailed:  code = 6
        }
        return STError(
            domain: .json,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}

extension STCountdownTimer.STCountdownTimerError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .timerAlreadyRunning:  code = 0
        case .timerNotRunning:      code = 1
        case .invalidDuration:      code = 2
        case .systemInterruption:   code = 3
        }
        return STError(
            domain: .timer,
            code: code,
            message: errorDescription ?? "",
            underlying: self
        )
    }
}

extension STOrientationError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        var underlying: (any Error)?
        switch self {
        case .windowSceneUnavailable:
            code = 0
        case .geometryUpdateFailed(let error):
            code = 1
            underlying = error
        }
        return STError(
            domain: .configOrientation,
            code: code,
            message: errorDescription ?? "",
            underlying: underlying ?? self
        )
    }
}

// MARK: - 业务层

extension STBaseError: STErrorConvertible {

    /// 映射约定：
    /// - 复用既有 `errorCode`（-1001 / -1002 / -1003 / -1005 / -9999）与 `businessError` 透传的码值；
    /// - `.origin` 直接采用内层错误的归一结果（域与码来自内层）；
    /// - `.businessError` 的域为 `business`，码为服务端下发码。
    public var stError: STError {
        switch self {
        case .success:
            return STError(domain: .business, code: 0, message: errorDescription ?? "", underlying: self)
        case .networkError:
            return STError(domain: .network, code: errorCode, message: errorDescription ?? "", underlying: self, isRetryable: true)
        case .dataError:
            return STError(domain: .data, code: errorCode, message: errorDescription ?? "", underlying: self)
        case .validationError:
            return STError(domain: .validation, code: errorCode, message: errorDescription ?? "", underlying: self)
        case .businessError(let code, _):
            return STError(domain: .business, code: code, message: errorDescription ?? "", underlying: self)
        case .origin(let error):
            return error.stError
        case .originErrorDescription:
            return STError(domain: .unknown, code: errorCode, message: errorDescription ?? "", underlying: self)
        case .unknown:
            return STError(domain: .unknown, code: errorCode, message: errorDescription ?? "", underlying: self)
        }
    }
}
