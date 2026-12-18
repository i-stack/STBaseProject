# 架构分析 — stpermission-split-targets

## 涉及文件
- `/Users/song/Desktop/iOS/STBaseProject/Package.swift` — 定义 `STCore` 与 umbrella `STBaseProject`；`STBaseProject` 用 `path: "Sources"` 且仅 `exclude: ["STCore"]`，因此 `STPermission` 全目录被编进 umbrella。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STExports.swift` — `@_exported import STCore`，宿主 `import STBaseProject` 会隐式看到 STCore 的权限协议与类型。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STCore/STPermission.swift` — 定义 `STPermissionKind`、`STPermissionStatus`、`STPermission` 协议与 `STPermissionInfoPlist`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STCore/STPermissionCenter.swift` — 权限注册中心；`request` 前调用 `STPermissionInfoPlist.isDeclared` 校验用途描述。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STCore/STPermissionError.swift` — 权限错误模型。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STAVCapturePermission.swift` — 相机/麦克风 wrapper；一个文件承载两个权限类型，底层调用 `AVCaptureDevice`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STContactsPermission.swift` — 通讯录 wrapper，底层调用 `CNContactStore`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STLocationPermission.swift` — 定位 wrapper，底层调用 `CLLocationManager`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STNotificationPermission.swift` — 通知 wrapper，底层调用 `UNUserNotificationCenter`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STPhotoLibraryPermission.swift` — 相册读写 wrapper，底层调用 `PHPhotoLibrary`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STPermission/STTrackingPermission.swift` — ATT wrapper，底层调用 `ATTrackingManager`。
- `/Users/song/Desktop/iOS/STBaseProject/Tests/STBaseProjectTests/STPermissionTests.swift` — 具体 wrapper 的 kind / 状态映射测试，依赖 umbrella。
- `/Users/song/Desktop/iOS/STBaseProject/Tests/STCoreTests/STPermissionTests.swift` — Core 协议、错误与 Center 测试，依赖 `STCore`。
- `/Users/song/Desktop/iOS/STContacts/Package.swift`、`/Users/song/Desktop/iOS/STLocation/Package.swift`、`/Users/song/Desktop/iOS/STMedia/Package.swift` — 现有独立权限包形态：package/product/target 同名；`STContacts`/`STLocation` 零依赖，`STMedia` 依赖 `STBaseProject`。

## 调用链
```
调用方 import STBaseProject
  → STPermissionCenter.shared.register(STCameraPermission())  // 具体 wrapper 当前来自 umbrella
  → STPermissionCenter.request(.camera)
      → STPermissionInfoPlist.isDeclared("NSCameraUsageDescription")  // 缺失则抛 STPermissionError.missingUsageDescription
      → STCameraPermission.request()
          → STAVCapture.request(for: .video)
              → AVCaptureDevice.requestAccess(for: .video)
```

```
调用方 import STBaseProject
  → STPhotoLibraryPermission(accessLevel: .addOnly).request()  // 绕过 Center 时不走 plist 预检
      → PHPhotoLibrary.requestAuthorization(for: .addOnly)
```

## 修改影响面
- 修改 `Package.swift` 中 `STBaseProject` target 的 `path` / `exclude` 或将 `STPermission` 源码移出 `Sources`：umbrella 不再编译具体 wrapper；`Tests/STBaseProjectTests/STPermissionTests.swift` 中所有 `@testable import STBaseProject` 的具体类型测试必须改 import 或迁移到新 target。
- 新增依赖 `STCore` 的细粒度 target：需把 6 个 wrapper 文件按权限类型分配；`STAVCapturePermission.swift` 同时定义 `STCameraPermission` 与 `STMicrophonePermission`，若摄像头/麦克风拆成不同 target，必须拆文件。
- 修改 `Sources/STCore/STPermission.swift` 的 `STPermissionKind`：`STPermissionCenter` 的注册键、`Tests/STCoreTests/STPermissionTests.swift` 的断言都会受影响。
- 若选择复用现有独立包 `STContacts` / `STLocation` / `STMedia`：`STContactPermissionStatus`、`STLocationError` 等状态模型与 `STPermissionStatus` / `STPermissionError` 不一致，`STPermissionCenter` 的协议契约需要适配层或重新定义，影响面从“拆包”扩大到“统一权限状态模型”。
- `STMedia` 包依赖 `STBaseProject` 但不直接引用 `STPermission` wrapper；umbrella 移除 wrapper 后需重新编译验证其可见符号未受影响。

## 潜在风险（若有）
- 新 target 若命名为 `STContacts` / `STLocation` / `STMedia`，会与现有三个独立 package 的 product 同名，SwiftPM 依赖图中易混淆（代码证据：三个 sibling `Package.swift`）。
- `Sources/STExports.swift` 的 `@_exported import STCore` 会让 umbrella 继续暴露 STCore 权限协议；若目标是“宿主完全不感知权限 API”，是否保留该 re-export 需要单独决定（待确认）。
- `STAVCapturePermission.swift` 单文件包含两个权限类型，拆分粒度会影响文件组织与测试归属。
