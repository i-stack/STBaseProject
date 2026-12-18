//
//  STSwiftUIHost.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import SwiftUI
import UIKit

/// SwiftUI 与 UIKit 的接入点。
///
/// 路由注册 `register(_:content:)` 已自动包装；此类型用于把 SwiftUI 视图
/// 设为窗口根控制器等需要手动创建 `UIHostingController` 的场景。
///
/// ```swift
/// override func makeRootViewController(for window: UIWindow) -> UIViewController? {
///     STSwiftUIHost.make(RootView())
/// }
/// ```
public enum STSwiftUIHost {

    /// 把 SwiftUI 视图包装为 `UIHostingController`。
    @MainActor
    public static func make<Content: View>(_ content: Content) -> UIHostingController<Content> {
        UIHostingController(rootView: content)
    }
}
