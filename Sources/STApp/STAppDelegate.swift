//
//  STAppDelegate.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import UIKit

/// App 级生命周期基类。
///
/// 负责两件事：
/// 1. 把 `UIApplicationDelegate` 回调分发给 `observers`；
/// 2. 在启动完成后异步执行 `bootstrap`，模块通过 `bootstrap.register(_:)` 注册。
///
/// 子类按需覆盖生命周期方法，覆盖时须调用 `super`。
///
/// ```swift
/// final class AppDelegate: STAppDelegate {
///     private let analyticsObserver = AnalyticsObserver()
///
///     override init() {
///         super.init()
///         try? bootstrap.register(NetworkModule())
///         observers.add(analyticsObserver)
///     }
///
///     override func application(_ application: UIApplication,
///                               didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
///         let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)
///         window?.makeKeyAndVisible()
///         return result
///     }
/// }
/// ```
@MainActor
open class STAppDelegate: UIResponder, UIApplicationDelegate {

    /// 生命周期观察者集合。
    public let observers = STLifecycleDispatcher<STAppLifecycleObserver>()

    /// 启动编排器；在 `init` 中注册模块，启动后模块按优先级执行。
    public var bootstrap: STBootstrap = STBootstrap()

    /// 启动上下文；宿主可在 `init` 中注入配置快照、启动参数等。
    /// 未设置时使用默认上下文（配置为空 fallback）。
    public var bootstrapContext: STBootstrapContext?

    /// 启动失败回调；未设置时错误只保存在 `bootstrapError`。
    public var bootstrapErrorHandler: ((any Error) -> Void)?

    /// 最近一次启动失败的错误。
    public private(set) var bootstrapError: (any Error)?

    /// 窗口（不使用 Scene 生命周期时的兼容入口）。
    public var window: UIWindow?

    // MARK: - UIApplicationDelegate

    open func application(
        _ application: UIApplication,
        willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        observers.forEach { $0.applicationWillFinishLaunching(application, launchOptions: launchOptions) }
        return true
    }

    open func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        observers.forEach { $0.applicationDidFinishLaunching(application, launchOptions: launchOptions) }
        startBootstrap()
        return true
    }

    open func applicationWillResignActive(_ application: UIApplication) {
        observers.forEach { $0.applicationWillResignActive(application) }
    }

    open func applicationDidEnterBackground(_ application: UIApplication) {
        observers.forEach { $0.applicationDidEnterBackground(application) }
    }

    open func applicationWillEnterForeground(_ application: UIApplication) {
        observers.forEach { $0.applicationWillEnterForeground(application) }
    }

    open func applicationDidBecomeActive(_ application: UIApplication) {
        observers.forEach { $0.applicationDidBecomeActive(application) }
    }

    open func applicationWillTerminate(_ application: UIApplication) {
        observers.forEach { $0.applicationWillTerminate(application) }
    }

    open func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        observers.forEach { $0.applicationDidReceiveMemoryWarning(application) }
    }

    open func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        observers.forEach { $0.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken) }
    }

    open func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: any Error
    ) {
        observers.forEach { $0.application(application, didFailToRegisterForRemoteNotificationsWithError: error) }
    }

    private func startBootstrap() {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await bootstrap.start(context: bootstrapContext)
            } catch {
                bootstrapError = error
                bootstrapErrorHandler?(error)
            }
        }
    }
}
