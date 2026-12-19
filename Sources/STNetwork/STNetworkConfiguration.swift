//
//  STNetworkConfiguration.swift
//  STBaseProject
//

import Foundation

/// 后端业务信封的可配置描述。骨架不预设任何字段名或码值——全部由宿主注入。
///
/// 只有显式安装配置才启用信封解析；未安装时响应按裸数据处理，与既有行为一致。
public struct STResponseEnvelopeConfig: Sendable {

    public let codeKey: String
    public let messageKey: String
    public let dataKey: String
    public let successCodes: Set<Int>
    public let authExpiredCodes: Set<Int>

    public init(
        codeKey: String,
        messageKey: String,
        dataKey: String,
        successCodes: Set<Int>,
        authExpiredCodes: Set<Int>
    ) {
        self.codeKey = codeKey
        self.messageKey = messageKey
        self.dataKey = dataKey
        self.successCodes = successCodes
        self.authExpiredCodes = authExpiredCodes
    }
}

/// 公共参数的注入来源。宿主决定参数名与取值，骨架不持有 token/版本/设备的字面 key。
public struct STCommonParameters: Sendable {

    public typealias ValuesProvider = @Sendable () -> [String: String]

    /// 注入到请求头，例如 `["Authorization": "Bearer ...", "X-App-Version": "1.2.3"]`。
    public let headers: ValuesProvider?
    /// 注入到 query，已存在的同名 key 不被覆盖。
    public let query: ValuesProvider?

    public init(headers: ValuesProvider? = nil, query: ValuesProvider? = nil) {
        self.headers = headers
        self.query = query
    }
}

/// 业务错误触达 UI 的扩展点。骨架不依赖 STHUD / STRouter，由宿主实现具体交互。
public protocol STNetworkErrorHandler: AnyObject {

    /// 普通业务失败（code 不在成功集合也不在登录过期集合）。
    func handleBusinessError(_ error: STHTTPError, request: STRequest, response: HTTPURLResponse?)
    /// 登录过期。宿主自行决定清会话、跳登录页。
    func handleAuthExpired(_ error: STHTTPError, request: STRequest, response: HTTPURLResponse?)
}

public extension STNetworkErrorHandler {
    func handleBusinessError(_ error: STHTTPError, request: STRequest, response: HTTPURLResponse?) {}
    func handleAuthExpired(_ error: STHTTPError, request: STRequest, response: HTTPURLResponse?) {}
}
