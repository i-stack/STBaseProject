//
//  STRouteContext.swift
//  STBaseProject
//

import Foundation

/// 一次路由跳转的上下文。
///
/// `parameters` 合并了路径参数（`/user/:id` 中的 `id`）与查询参数，
/// 两处同名时以查询参数为准。
public struct STRouteContext {

    /// 目标原始文本，如 `myapp://user/42?tab=profile`。
    public let raw: String

    /// 规范化后的路径，如 `/user/42`。
    public let path: String

    /// 路径参数与查询参数。
    public let parameters: [String: String]

    /// 原始 URL；纯路径形式（如 `/user/42`）可能为 `nil`。
    public let url: URL?

    /// 以路径 + 参数手动构造上下文（用于代码内跳转）。
    public init(path: String, parameters: [String: String] = [:], url: URL? = nil) {
        self.raw = path
        self.path = STRouteTarget.normalizePath(path)
        self.parameters = parameters
        self.url = url
    }

    init(target: STRouteTarget, pathParameters: [String: String]) {
        self.raw = target.raw
        self.path = target.path
        self.url = target.url
        self.parameters = pathParameters.merging(target.query) { _, query in query }
    }

    public subscript(_ key: String) -> String? {
        parameters[key]
    }
}

// MARK: - 目标解析

/// 路由目标的解析结果：统一处理纯路径与 URL 两种形式。
struct STRouteTarget {

    let raw: String
    let path: String
    let query: [String: String]
    let url: URL?

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        self.raw = trimmed

        if trimmed.contains("://"), let url = URL(string: trimmed) {
            var path = url.path
            // 深链把首段放在 host 上（myapp://user/42），并入路径。
            if let host = url.host, !host.isEmpty {
                path = "/" + host + path
            }
            self.url = url
            self.path = Self.normalizePath(path)
            self.query = Self.queryItems(from: url)
        } else {
            let parts = trimmed.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            let rawPath = String(parts[0])
            self.url = URL(string: trimmed)
            self.path = Self.normalizePath(rawPath.removingPercentEncoding ?? rawPath)
            if parts.count > 1,
               let components = URLComponents(string: "st://route?" + String(parts[1])) {
                self.query = Self.queryItems(from: components)
            } else {
                self.query = [:]
            }
        }
    }

    // MARK: - 工具

    /// 规范化路径：补前导斜杠、折叠重复斜杠、去掉末尾斜杠。
    static func normalizePath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "/" }
        let components = trimmed.split(separator: "/", omittingEmptySubsequences: true)
        return components.isEmpty ? "/" : "/" + components.joined(separator: "/")
    }

    /// 按 `/` 拆分路径，忽略空段。
    static func components(ofPath path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    private static func queryItems(from url: URL) -> [String: String] {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
        return queryItems(from: components)
    }

    private static func queryItems(from components: URLComponents) -> [String: String] {
        var result: [String: String] = [:]
        for item in components.queryItems ?? [] where !item.name.isEmpty {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}
