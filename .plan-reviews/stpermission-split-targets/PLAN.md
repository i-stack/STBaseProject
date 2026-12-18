# Plan: 将 STPermission 拆分为按需引入的独立权限包

## Goal
把 `STBaseProject` 中集中封装的具体权限 wrapper 拆出，复用已有独立权限包并为剩余权限新建独立包，使宿主 App 只依赖实际需要的权限模块，不再因引入 umbrella 而被动带入全部权限 API。

## Constraints & assumptions
- 工作区根为 `/Users/song/Desktop/iOS/STBaseProject`；本轮 slug 为 `stpermission-split-targets`。
- Architecture analysis: `.plan-reviews/stpermission-split-targets/architecture-analysis.md`。
- 所有参与拆分的包统一以 iOS 16 为最低平台；`STContacts` / `STLocation` 从 iOS 13 升到 iOS 16，用户已确认接受该兼容性变化。
- `STCore` 保持 iOS 16 与现有实现不变，包括 `STBootstrap` 中的 `NSRecursiveLock.withLock`；不为此做 iOS 13 回退。
- 保留 `STCore` 的 `STPermission`、`STPermissionCenter`、`STPermissionKind`、`STPermissionStatus`、`STPermissionError`、`STPermissionInfoPlist` 公共契约不变。
- 所有新增/修改包遵循现有 `Package.swift` 风格：package 名 = product 名 = target 名；本地依赖路径 `../STBaseProject`；包含 `PrivacyInfo.xcprivacy` resource；Swift 5 语言模式。
- 不做旧 wrapper 的兼容别名；宿主需改为依赖具体权限包。

## Approach
1. 从 `STBaseProject` 删除 `Sources/STPermission` 整个目录，并删除 `Tests/STBaseProjectTests/STPermissionTests.swift`；`STBaseProject` umbrella 不再包含任何具体权限 wrapper，`Package.swift` 的 target 路径与 `exclude: ["STCore"]` 保持不变。
2. 修改现有独立包 `STContacts`、`STLocation`、`STMedia`：平台升到 iOS 16，依赖 `STBaseProject` 的 `STCore` product，并在各自包内新增遵循 `STPermission` 的薄适配器，复用现有服务/管理器实现，映射各自状态枚举到 `STPermissionStatus`，声明对应的 `requiredInfoPlistKeys`。
3. `STMedia` 只保留相册写入权限适配（`NSPhotoLibraryAddUsageDescription`），不扩展读取能力。
4. 在 `/Users/song/Desktop/iOS/` 下新建 5 个独立包，每包单 target、依赖 `STCore` 并提供 `STPermission` 适配器：`STCamera`（`NSCameraUsageDescription`）、`STMicrophone`（`NSMicrophoneUsageDescription`）、`STNotification`（无需 plist key）、`STTracking`（`NSUserTrackingUsageDescription`）、`STPhotoLibrary`（仅读取，`NSPhotoLibraryUsageDescription`）。
5. 把原先 umbrella 中的 wrapper 测试迁移/重写为各独立包内的测试；`Tests/STCoreTests/STPermissionTests.swift` 保持不动。

## Key decisions & tradeoffs
- 复用已有 `STContacts` / `STLocation` / `STMedia` 而非重新实现：复用现有业务逻辑，但需要在这些包内加 `STCore` 依赖与状态映射。
- 适配器放在各独立包内而非 umbrella：宿主只依赖需要的权限包即可通过 `STPermissionCenter` 注册；代价是修改三个现有包。
- 剩余权限建 5 个独立包而非合并或扩展 `STMedia`：与现有“包名=product=target”形态一致，依赖边界清晰；代价是包数量增加。
- 彻底删除 umbrella 中的旧 wrapper：避免兼容别名把全部权限包重新聚回 umbrella；代价是这是破坏性 API 变更，调用方需改 import。
- 旧包升到 iOS 16 而非降低 `STCore`：改动最小且不动 `STCore` 并发实现；代价是 `STContacts` / `STLocation` 放弃 iOS 13 支持。

## Validation plan
- 分别在 `STBaseProject`、`STContacts`、`STLocation`、`STMedia` 和 5 个新包目录执行 `swift build`，确认依赖图与平台声明无冲突。
- 执行 `swift test`：删除 wrapper 测试后的 `STBaseProject` 只需保证 `STCoreTests` 通过；每个新增/修改的独立包都要有适配器状态映射与 `requiredInfoPlistKeys` 测试并通过。
- 全 workspace 搜索旧 wrapper 类型名（`STCameraPermission`、`STMicrophonePermission`、`STContactsPermission`、`STLocationPermission`、`STNotificationPermission`、`STPhotoLibraryPermission`、`STTrackingPermission`），确认除新包内同名适配器外无残留引用。
- 用一个只依赖 `STCamera` 的示例构建产物，检查最终二进制不包含 `CNContactStore`、`CLLocationManager`、`ATTrackingManager`、`PHPhotoLibrary` 等未使用权限符号，验证按需引入目标达成。
- 核对每个适配器的 `requiredInfoPlistKeys` 与真实 API 调用一致，尤其通知权限必须返回空数组。

## Risks / non-blocking open questions
- `STContacts` / `STLocation` 升到 iOS 16 会影响其现有 iOS 13 消费者；用户已确认接受，实施前需再次提醒。
- 状态映射存在边界：`STContacts` 的 iOS 18 `limited`、`STLocation` 的 always 升级路径、通知的 `provisional` / `ephemeral`、ATT 的 `restricted`，都需要逐项测试。
- 独立包此前没有测试目录，新增测试与依赖会改变其仓库结构。
- 未执行历史召回（本机未注入 recall CLI 路径）；本计划仅基于当前代码核验，没有依赖历史线索。
- 示例二进制的符号检查依赖构建环境，若工具不可用则退化为依赖图检查并在交付说明中标注。

## Out of scope
- 不新建 `STPermissionCompat` 兼容包。
- 不扩展 `STMedia` 的相册读取能力。
- 不修改 `STPermissionCenter` 的 plist 预检逻辑，也不改 `STCore` 的并发实现。
- 不为 `bajoseekios` 等既有 App 做权限依赖迁移。
- 不代宿主 App 填写 `Info.plist` 用途文案或 App Store Connect 隐私问卷。
