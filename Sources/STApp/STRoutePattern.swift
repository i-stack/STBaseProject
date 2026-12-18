//
//  STRoutePattern.swift
//  STBaseProject
//

import Foundation

/// 路由模式匹配。
///
/// 支持三种段：
/// - 字面量：`/user/profile`
/// - 参数：`/user/:id`，匹配到的值写入参数 `id`
/// - 通配符：`/files/*`，匹配剩余全部路径，值写入参数 `*`，仅允许出现在末段
struct STRoutePattern {

    enum Segment: Equatable {
        case literal(String)
        case parameter(String)
        case wildcard
    }

    /// 规范化后的模式文本，如 `/user/:id`。
    let source: String

    let segments: [Segment]

    init?(_ raw: String) {
        guard let target = STRouteTarget(raw) else { return nil }
        self.source = target.path

        let components = STRouteTarget.components(ofPath: target.path)
        var segments: [Segment] = []
        for (index, component) in components.enumerated() {
            if component == "*" {
                // 通配符只支持末段，否则视为非法模式。
                guard index == components.count - 1 else { return nil }
                segments.append(.wildcard)
            } else if component.hasPrefix(":") {
                let name = String(component.dropFirst())
                guard !name.isEmpty else { return nil }
                segments.append(.parameter(name))
            } else {
                segments.append(.literal(component))
            }
        }
        self.segments = segments
    }

    /// 匹配路径；命中时返回路径参数，未命中返回 `nil`。
    func match(path: String) -> [String: String]? {
        let components = STRouteTarget.components(ofPath: path)
        var parameters: [String: String] = [:]

        for (position, segment) in segments.enumerated() {
            switch segment {
            case .literal(let value):
                guard position < components.count, components[position] == value else { return nil }
            case .parameter(let name):
                guard position < components.count else { return nil }
                parameters[name] = components[position]
            case .wildcard:
                let rest = position < components.count ? components.dropFirst(position) : []
                parameters["*"] = rest.joined(separator: "/")
                return parameters
            }
        }

        return components.count == segments.count ? parameters : nil
    }
}
