//
//  STEnvelopeParser.swift
//  STBaseProject
//

import Foundation

/// 信封解析结果。`data` 为替换后的内层数据；无配置或无 code 字段时原样透传。
public struct STEnvelopeParseResult: Sendable {
    public let data: Data?
    public let error: STHTTPError?
    public let isAuthExpired: Bool
    public let code: Int?
    public let message: String?

    public init(data: Data?, error: STHTTPError?, isAuthExpired: Bool, code: Int?, message: String?) {
        self.data = data
        self.error = error
        self.isAuthExpired = isAuthExpired
        self.code = code
        self.message = message
    }
}

/// 运行时按配置 key 动态解析信封（编译期 CodingKeys 无法覆盖可配置字段名）。
public enum STEnvelopeParser {

    /// - httpResponse: 非 2xx 时跳过信封解析，让 HTTP 状态码错误优先（与真实路径分类一致）。
    public static func parse(
        data: Data?,
        config: STResponseEnvelopeConfig?,
        httpResponse: HTTPURLResponse? = nil
    ) -> STEnvelopeParseResult {
        if let httpResponse = httpResponse, !(200..<300).contains(httpResponse.statusCode) {
            return STEnvelopeParseResult(data: data, error: nil, isAuthExpired: false, code: nil, message: nil)
        }
        guard let config = config, let data = data, !data.isEmpty else {
            return STEnvelopeParseResult(data: data, error: nil, isAuthExpired: false, code: nil, message: nil)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // 非 JSON 对象（裸字符串、数组、二进制）保持原样。
            return STEnvelopeParseResult(data: data, error: nil, isAuthExpired: false, code: nil, message: nil)
        }
        guard let code = Self.intValue(object[config.codeKey]) else {
            // 缺少约定的 code 字段：视为裸响应，避免误伤非信封接口。
            return STEnvelopeParseResult(data: data, error: nil, isAuthExpired: false, code: nil, message: nil)
        }
        let message = object[config.messageKey] as? String
        if config.authExpiredCodes.contains(code) {
            return STEnvelopeParseResult(
                data: nil,
                error: .business(code: code, message: message ?? ""),
                isAuthExpired: true,
                code: code,
                message: message
            )
        }
        if config.successCodes.contains(code) {
            // 业务成功但 data 缺失/null：统一为空对象 `{}`，使可选/空模型可解码，
            // 也避免下游 dataPublisher 抛 .noData。若需要区分「无数据」，请用业务码表达。
            let payload = Self.serialize(object[config.dataKey]) ?? Data("{}".utf8)
            return STEnvelopeParseResult(
                data: payload,
                error: nil,
                isAuthExpired: false,
                code: code,
                message: message
            )
        }
        return STEnvelopeParseResult(
            data: nil,
            error: .business(code: code, message: message ?? ""),
            isAuthExpired: false,
            code: code,
            message: message
        )
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) }
        return nil
    }

    private static func serialize(_ value: Any?) -> Data? {
        guard let value = value else { return nil }
        if let data = value as? Data { return data }
        if JSONSerialization.isValidJSONObject(value) {
            return try? JSONSerialization.data(withJSONObject: value)
        }
        // data 为字符串/数字等标量时用 fragmentsAllowed 编码，保证下游 Decodable 可解。
        return try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
    }
}
