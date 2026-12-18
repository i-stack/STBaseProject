//
//  STSceneLifecycleObserver.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import UIKit

/// Scene 级生命周期回调（多窗口 / iPadOS 场景）。
///
/// 所有方法均有默认空实现，按需实现即可；回调始终在主线程触发。
@MainActor
public protocol STSceneLifecycleObserver: AnyObject {

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions)
    func sceneWillEnterForeground(_ scene: UIScene)
    func sceneDidBecomeActive(_ scene: UIScene)
    func sceneWillResignActive(_ scene: UIScene)
    func sceneDidEnterBackground(_ scene: UIScene)
    func sceneDidDisconnect(_ scene: UIScene)
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>)
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity)
    func scene(_ scene: UIScene, didFailToContinueUserActivityWithType activityType: String, error: any Error)
}

public extension STSceneLifecycleObserver {

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {}

    func sceneWillEnterForeground(_ scene: UIScene) {}

    func sceneDidBecomeActive(_ scene: UIScene) {}

    func sceneWillResignActive(_ scene: UIScene) {}

    func sceneDidEnterBackground(_ scene: UIScene) {}

    func sceneDidDisconnect(_ scene: UIScene) {}

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {}

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {}

    func scene(_ scene: UIScene, didFailToContinueUserActivityWithType activityType: String, error: any Error) {}
}
