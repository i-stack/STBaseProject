//
//  STEndpoint.swift
//  STBaseProject
//

import Foundation

/// 声明式接口描述。把 URL、方法、参数、 Headers、超时与所属服务收敛到一处，
/// 调用方只需实现本协议即可通过 `STHTTPSession.request(_ endpoint:)` 发起请求。
public protocol STEndpoint {

    associatedtype Response: Decodable

    /// 相对路径。拼接时首尾的 `/` 会被规范化。
    var path: String { get }
    var method: STHTTPMethod { get }
    var parameters: [String: Any]? { get }
    var parameterEncoding: STParameterEncoder.EncodingType { get }
    var headers: STRequestHeaders? { get }
    var timeoutInterval: TimeInterval? { get }
    /// 对应 `STAppConfiguration.endpoints` 中的命名端点。
    var serviceName: STEndpointKey { get }
    /// Mock 文件名（不含 .json）。命中本地 JSON 兜底时使用。
    var mockResourceName: String? { get }
}

public extension STEndpoint {

    var method: STHTTPMethod { .get }
    var parameters: [String: Any]? { nil }
    var parameterEncoding: STParameterEncoder.EncodingType { .json }
    var headers: STRequestHeaders? { nil }
    var timeoutInterval: TimeInterval? { nil }
    var serviceName: STEndpointKey { .main }
    var mockResourceName: String? { nil }

    /// 从宿主注入的配置快照解析 BaseURL 并拼接 path。
    /// path 中的 `?query` 会被显式拆分并合并到 URL 的 queryItems，避免 `?` 被编进路径。
    func makeURL(configuration: STAppConfiguration) throws -> URL {
        let base = try configuration.endpoint(self.serviceName)
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw STHTTPError.invalidURL
        }

        // 拆分 path 中可能携带的 query，单独合并，防止整段被当作路径转义。
        let parts = self.path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let rawPath = String(parts.first ?? Substring(self.path))
        let normalized = rawPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + [basePath, normalized].filter { !$0.isEmpty }.joined(separator: "/")

        if parts.count == 2, !parts[1].isEmpty {
            let extra = parts[1].split(separator: "&").compactMap { pair -> URLQueryItem? in
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard let name = kv.first.map(String.init), !name.isEmpty else { return nil }
                let value = kv.count == 2 ? String(kv[1]).removingPercentEncoding : nil
                return URLQueryItem(name: name.removingPercentEncoding ?? name, value: value)
            }
            var items = components.queryItems ?? []
            items.append(contentsOf: extra)
            components.queryItems = items
        }

        guard let url = components.url else { throw STHTTPError.invalidURL }
        return url
    }

    /// Mock 查找键：服务名 + 路径，避免不同服务下同名 path 互相串数据。
    var mockKey: String {
        "\(self.serviceName.rawValue)/\(self.path)"
    }
}
