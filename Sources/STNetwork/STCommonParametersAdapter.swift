//
//  STCommonParametersAdapter.swift
//  STBaseProject
//

import Foundation

/// 把宿主提供的公共参数注入请求头与 query，并入既有 `adapt` 链。
///
/// 覆盖优先级（明确约定）：
/// - header：公共参数 **覆盖** endpoint 已设置的同名头（如统一 Token/版本号）。
/// - query：公共参数 **仅补缺**，不覆盖 endpoint 已设置的同名 query。
public final class STCommonParametersAdapter: STRequestAdapter {

    private let parameters: STCommonParameters

    public init(parameters: STCommonParameters) {
        self.parameters = parameters
    }

    public func adapt(_ urlRequest: URLRequest, for session: STHTTPSession) async throws -> URLRequest {
        var request = urlRequest

        if let headers = self.parameters.headers?() {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        if let query = self.parameters.query?(), !query.isEmpty,
           let url = request.url,
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            var items = components.queryItems ?? []
            let existing = Set(items.map { $0.name })
            for (key, value) in query where !existing.contains(key) {
                items.append(URLQueryItem(name: key, value: value))
            }
            components.queryItems = items
            request.url = components.url
        }

        return request
    }
}
