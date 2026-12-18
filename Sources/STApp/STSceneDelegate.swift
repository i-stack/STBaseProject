//
//  STSceneDelegate.swift
//  STBaseProject
//

import UIKit

/// Scene 级生命周期基类（iOS 13+ 多场景入口）。
///
/// 负责：
/// 1. 创建主窗口与根控制器（`makeWindow` / `makeRootViewController` 可覆盖）；
/// 2. 把 Scene 回调与深链（URL / Universal Link）分发给 `observers`。
///
/// 子类按需覆盖，覆盖时须调用 `super`。
@MainActor
open class STSceneDelegate: UIResponder, UIWindowSceneDelegate {

    /// 生命周期观察者集合。
    public let observers = STLifecycleDispatcher<STSceneLifecycleObserver>()

    /// 主窗口。
    public var window: UIWindow?

    // MARK: - UIWindowSceneDelegate

    open func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = makeWindow(for: windowScene)
        window.rootViewController = makeRootViewController(for: window)
        self.window = window
        window.makeKeyAndVisible()

        observers.forEach { $0.scene(scene, willConnectTo: session, options: connectionOptions) }
        if !connectionOptions.urlContexts.isEmpty {
            observers.forEach { $0.scene(scene, openURLContexts: connectionOptions.urlContexts) }
        }
        if let activity = connectionOptions.userActivities.first {
            observers.forEach { $0.scene(scene, continue: activity) }
        }
    }

    open func sceneWillEnterForeground(_ scene: UIScene) {
        observers.forEach { $0.sceneWillEnterForeground(scene) }
    }

    open func sceneDidBecomeActive(_ scene: UIScene) {
        observers.forEach { $0.sceneDidBecomeActive(scene) }
    }

    open func sceneWillResignActive(_ scene: UIScene) {
        observers.forEach { $0.sceneWillResignActive(scene) }
    }

    open func sceneDidEnterBackground(_ scene: UIScene) {
        observers.forEach { $0.sceneDidEnterBackground(scene) }
    }

    open func sceneDidDisconnect(_ scene: UIScene) {
        observers.forEach { $0.sceneDidDisconnect(scene) }
    }

    open func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        observers.forEach { $0.scene(scene, openURLContexts: URLContexts) }
    }

    open func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        observers.forEach { $0.scene(scene, continue: userActivity) }
    }

    open func scene(
        _ scene: UIScene,
        didFailToContinueUserActivityWithType activityType: String,
        error: any Error
    ) {
        observers.forEach {
            $0.scene(scene, didFailToContinueUserActivityWithType: activityType, error: error)
        }
    }

    // MARK: - 创建

    /// 创建主窗口；默认使用 `windowScene` 初始化，子类可覆盖。
    open func makeWindow(for windowScene: UIWindowScene) -> UIWindow {
        UIWindow(windowScene: windowScene)
    }

    /// 创建根控制器；默认返回 nil，由子类或路由器提供。
    open func makeRootViewController(for window: UIWindow) -> UIViewController? {
        nil
    }
}
