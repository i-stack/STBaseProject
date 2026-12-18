//
//  STErrorDomain.swift
//  STCore
//

import Foundation

/// 错误域标识。
///
/// 用结构体而非枚举，便于业务方与按需模块自行扩展（如 `STErrorDomain(rawValue: "location")`），
/// 无需改动内核即可新增域。
public struct STErrorDomain: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }
}

public extension STErrorDomain {

    /// 未分类错误。
    static let unknown: STErrorDomain = "unknown"

    // MARK: - 网络

    /// 网络层通用错误（不含具体子系统）。
    static let network: STErrorDomain = "network"
    /// HTTP 请求。
    static let networkHTTP: STErrorDomain = "network.http"
    /// SSL Pinning 配置。
    static let networkSSL: STErrorDomain = "network.sslPinning"
    /// WebSocket。
    static let networkWebSocket: STErrorDomain = "network.websocket"

    // MARK: - 安全

    /// 安全模块通用错误。
    static let security: STErrorDomain = "security"
    /// 加解密。
    static let securityCrypto: STErrorDomain = "security.crypto"
    /// Keychain。
    static let securityKeychain: STErrorDomain = "security.keychain"

    // MARK: - 媒体

    /// 媒体模块通用错误。
    static let media: STErrorDomain = "media"
    /// 图片处理。
    static let mediaImage: STErrorDomain = "media.image"

    // MARK: - 其它子系统

    /// JSON 编解码。
    static let json: STErrorDomain = "json"
    /// 定时器。
    static let timer: STErrorDomain = "timer"
    /// 配置模块通用错误。
    static let config: STErrorDomain = "config"
    /// 屏幕方向。
    static let configOrientation: STErrorDomain = "config.orientation"
    /// 依赖注入容器。
    static let container: STErrorDomain = "container"
    /// 模块启动编排。
    static let module: STErrorDomain = "module"
    /// 路由。
    static let router: STErrorDomain = "router"
    /// 系统权限。
    static let permission: STErrorDomain = "permission"

    // MARK: - 业务语义

    /// 服务端业务错误。
    static let business: STErrorDomain = "business"
    /// 数据校验。
    static let validation: STErrorDomain = "validation"
    /// 数据层。
    static let data: STErrorDomain = "data"
}
