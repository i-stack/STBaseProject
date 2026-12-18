//
//  STRouter.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import SwiftUI
import UIKit

public enum STRouterError: Error, LocalizedError {

    /// 模式非法（如通配符不在末段、参数名为空）。
    case invalidPattern(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPattern(let pattern):
            return "路由模式无效：\(pattern)"
        }
    }
}

extension STRouterError: STErrorConvertible {

    public var stError: STError {
        let code: Int
        switch self {
        case .invalidPattern:
            code = 0
        }
        return STError(domain: .router, code: code, message: errorDescription ?? "", underlying: self)
    }
}

/// 路由表与导航入口（UIKit 优先）。
///
/// 职责：
/// - 注册「模式 → 视图控制器工厂」，模式支持字面量、`:` 参数与末段 `*` 通配符；
/// - 以路径或 URL 打开路由，按注册顺序取第一个匹配项；
/// - 提供 push / present / pop / 替换根控制器等常用导航能力。
///
/// 所有方法必须在主线程调用。
///
/// ```swift
/// let router = STRouter.shared
/// try router.register("/user/:id") { context in
///     UserViewController(userID: context["id"] ?? "")
/// }
/// router.open("/user/42")
/// router.open(URL(string: "myapp://user/42?tab=profile")!)
/// ```
@MainActor
public final class STRouter {

    public enum Transition {

        /// 压入当前导航栈。
        case push

        /// 模态展示。
        case present

        /// 替换窗口根控制器。
        case root
    }

    private struct Registration {
        let pattern: STRoutePattern
        let transition: Transition
        let factory: @MainActor (STRouteContext) -> UIViewController
    }

    public static let shared = STRouter()

    private var registrations: [Registration] = []

    /// 顶层视图控制器来源；默认为前台场景 key window 的根控制器。
    public var rootViewControllerProvider: () -> UIViewController?

    /// 未匹配到路由时的回调。
    public var unhandledHandler: ((STRouteContext) -> Void)?

    public init() {
        self.rootViewControllerProvider = { STRouter.currentRootViewController() }
    }

    // MARK: - 注册

    /// 注册路由；同一模式重复注册会覆盖之前的工厂。
    ///
    /// - Parameters:
    ///   - pattern: 路由模式，如 `/user/:id`；前导斜杠可省略。
    ///   - transition: 命中后的跳转方式，默认压栈。
    ///   - factory: 根据上下文创建目标控制器。
    public func register(
        _ pattern: String,
        transition: Transition = .push,
        factory: @escaping @MainActor (STRouteContext) -> UIViewController
    ) throws {
        guard let routePattern = STRoutePattern(pattern) else {
            throw STRouterError.invalidPattern(pattern)
        }
        let registration = Registration(pattern: routePattern, transition: transition, factory: factory)
        if let index = registrations.firstIndex(where: { $0.pattern.source == routePattern.source }) {
            registrations[index] = registration
        } else {
            registrations.append(registration)
        }
    }

    /// 以 SwiftUI 视图注册路由，内部包装为 `UIHostingController`。
    public func register<Content: View>(
        _ pattern: String,
        transition: Transition = .push,
        @ViewBuilder content: @escaping (STRouteContext) -> Content
    ) throws {
        try register(pattern, transition: transition, factory: { context in
            UIHostingController(rootView: content(context))
        })
    }

    /// 移除指定模式的路由。
    public func unregister(_ pattern: String) {
        guard let routePattern = STRoutePattern(pattern) else { return }
        registrations.removeAll { $0.pattern.source == routePattern.source }
    }

    /// 清空路由表。
    public func removeAllRoutes() {
        registrations.removeAll()
    }

    /// 是否存在可匹配的路由。
    public func canOpen(_ target: String) -> Bool {
        guard let parsed = STRouteTarget(target) else { return false }
        return registrations.contains { $0.pattern.match(path: parsed.path) != nil }
    }

    /// 解析目标的上下文（不跳转）。
    public func context(for target: String) -> STRouteContext? {
        guard let parsed = STRouteTarget(target) else { return nil }
        for registration in registrations {
            if let parameters = registration.pattern.match(path: parsed.path) {
                return STRouteContext(target: parsed, pathParameters: parameters)
            }
        }
        return nil
    }

    // MARK: - 打开

    /// 以路径或 URL 打开路由。
    ///
    /// - Returns: 是否命中并发起了导航。
    @discardableResult
    public func open(_ target: String, from source: UIViewController? = nil, animated: Bool = true) -> Bool {
        guard let parsed = STRouteTarget(target) else { return false }

        for registration in registrations {
            guard let parameters = registration.pattern.match(path: parsed.path) else { continue }
            let context = STRouteContext(target: parsed, pathParameters: parameters)
            switch registration.transition {
            case .push:
                guard let navigationController = navigationController(from: source) else { return false }
                navigationController.pushViewController(registration.factory(context), animated: animated)
            case .present:
                guard let presenter = resolveSource(source),
                      presenter.viewIfLoaded?.window != nil,
                      presenter.presentedViewController == nil,
                      !presenter.isBeingDismissed else { return false }
                present(registration.factory(context), from: presenter, animated: animated)
            case .root:
                guard let window = routingWindow(from: source) else { return false }
                window.rootViewController = registration.factory(context)
            }
            return true
        }

        unhandledHandler?(STRouteContext(target: parsed, pathParameters: [:]))
        return false
    }

    /// URL 形式的打开入口。
    @discardableResult
    public func open(_ url: URL, from source: UIViewController? = nil, animated: Bool = true) -> Bool {
        open(url.absoluteString, from: source, animated: animated)
    }

    // MARK: - 导航

    /// 压入导航栈；未找到导航控制器时忽略。
    public func push(_ viewController: UIViewController, from source: UIViewController? = nil, animated: Bool = true) {
        guard let navigationController = navigationController(from: source) else { return }
        navigationController.pushViewController(viewController, animated: animated)
    }

    /// 模态展示。
    public func present(
        _ viewController: UIViewController,
        style: UIModalPresentationStyle = .automatic,
        from source: UIViewController? = nil,
        animated: Bool = true
    ) {
        guard let presenter = resolveSource(source) else { return }
        viewController.modalPresentationStyle = style
        presenter.present(viewController, animated: animated)
    }

    /// 关闭当前模态。
    public func dismiss(from source: UIViewController? = nil, animated: Bool = true) {
        resolveSource(source)?.dismiss(animated: animated)
    }

    /// 返回上一页。
    public func pop(from source: UIViewController? = nil, animated: Bool = true) {
        navigationController(from: source)?.popViewController(animated: animated)
    }

    /// 返回导航栈根页。
    public func popToRoot(from source: UIViewController? = nil, animated: Bool = true) {
        navigationController(from: source)?.popToRootViewController(animated: animated)
    }

    // MARK: - 私有

    private func routingWindow(from source: UIViewController?) -> UIWindow? {
        if let source {
            return source.viewIfLoaded?.window
        }
        return resolveSource(nil)?.viewIfLoaded?.window ?? STRouter.keyWindow()
    }

    /// 未指定来源时，从顶层视图控制器开始。
    private func resolveSource(_ source: UIViewController?) -> UIViewController? {
        source ?? topViewController(from: rootViewControllerProvider())
    }

    /// 找到 `source` 所在的导航控制器。
    private func navigationController(from source: UIViewController?) -> UINavigationController? {
        guard let base = resolveSource(source) else { return nil }
        if let navigationController = base as? UINavigationController {
            return navigationController
        }
        if let navigationController = base.navigationController {
            return navigationController
        }
        // 顶层可能落在模态栈里：沿 presenting 链继续向上找。
        var presenter = base.presentingViewController
        while let current = presenter {
            if let navigationController = current.navigationController {
                return navigationController
            }
            presenter = current.presentingViewController
        }
        return nil
    }

    /// 沿导航栈 / Tab / 模态链找到最上层控制器。
    private func topViewController(from root: UIViewController?) -> UIViewController? {
        var current = root
        while let viewController = current {
            let next: UIViewController?
            if let presented = viewController.presentedViewController, !presented.isBeingDismissed {
                next = presented
            } else if let navigationController = viewController as? UINavigationController {
                next = navigationController.visibleViewController ?? navigationController.topViewController
            } else if let tabBarController = viewController as? UITabBarController {
                next = tabBarController.selectedViewController
            } else {
                next = nil
            }
            guard let next, next !== viewController else { break }
            current = next
        }
        return current
    }

    private static func currentRootViewController() -> UIViewController? {
        keyWindow()?.rootViewController
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
    }
}
