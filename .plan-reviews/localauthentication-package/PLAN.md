# Plan: 将 LocalAuthentication / 生物识别拆为独立 STBiometric 包

## Goal
把 `LocalAuthentication` 和生物识别 Keychain 访问从 `STBaseProject/Sources` 移出到独立 `STBiometric` 包，使宿主 App 引入 `STBaseProject` 不再需要配置 `NSFaceIDUsageDescription`。

## Constraints & assumptions
- Architecture analysis: `.plan-reviews/localauthentication-package/architecture-analysis.md`。
- 新包命名为 `STBiometric`，遵循 package 名 = product 名 = target 名；平台 iOS 16；依赖 `STCore`，不依赖 `STBaseProject` umbrella。
- `STBaseProject/Sources/STSecurity/STKeychainHelper.swift` 继续保留普通 Keychain 能力，`STSecurityConfig.swift` 的现有读写行为不变。
- 骨架内不再出现 `import LocalAuthentication`、`LAContext`，也不保留 biometric / devicePasscode 等会触发系统身份验证弹窗的 Keychain access control 分支。
- 这是破坏性 API 变更：旧的 `STKeychainHelper` 生物识别方法与认证上下文参数不再从 `STBaseProject` 暴露。
- `STKeychainError` 的 biometric 相关 case 可保留在骨架内以兼容现有错误桥接测试，但不再由骨架内代码抛出。

## Approach
1. 修改 `STKeychainHelper.swift`：删除 `import LocalAuthentication`；从 `STKeychainAccessControl` 删除 `.biometricAny`、`.biometricCurrentSet`、`.devicePasscode`、`.biometricAnyOrDevicePasscode`、`.biometricCurrentSetOrDevicePasscode` 等分支；删除 `st_loadData(authenticationContext:authenticationPrompt:)` 的两个认证参数；删除 `st_isBiometricAvailable()`、`st_getBiometricType()`、`st_saveWithBiometric()`、`st_loadWithBiometric()`。
2. 新建 `/Users/song/Desktop/iOS/STBiometric/`：包含 `Package.swift`、`Sources/STBiometric/STBiometricHelper.swift`、`Sources/STBiometric/PrivacyInfo.xcprivacy`、`Tests/STBiometricTests/`。
3. `STBiometricHelper` 自行使用 `LAContext` 与 Keychain 实现可用性查询、生物识别类型查询、带 `biometryCurrentSet` access control 的保存与读取；错误信息使用新包自己的 `STBiometricError`（可遵循 `STErrorConvertible`）。
4. 为新包添加测试，覆盖错误描述与 `LABiometryType` / 授权状态码映射等可离线验证部分；`STBaseProject` 侧仅保证普通 Keychain 与错误桥接测试仍编译通过。
5. 验证 `STBaseProject/Sources` 中不再出现 `LocalAuthentication`、`LAContext`、biometric access control 相关标识。

## Key decisions & tradeoffs
- 只拆生物识别而非整个 Keychain：避免 `STSecurityConfig` 反向依赖设备能力包，也避免把 LocalAuthentication 重新带回 umbrella。
- 新包依赖 `STCore` 而非 `STBaseProject`：与已拆出的权限包保持一致，同时避免把骨架重新拖入宿主依赖图。
- 新包自建 Keychain 读写实现而非复用 `STKeychainHelper`：避免依赖 umbrella；代价是与骨架中的普通 Keychain 有少量实现重复。
- 保留 `STKeychainError` 的 biometric case：减少错误桥接与现有测试的改动；代价是少量未使用 case。

## Validation plan
- 在 iOS 模拟器目标下执行 `xcrun swift build --build-tests` 验证 `STBaseProject` 与 `STBiometric` 均编译通过。
- 全量搜索 `STBaseProject/Sources`：`LocalAuthentication`、`LAContext`、`biometryAny`、`biometryCurrentSet`、`devicePasscode` 应为 0 命中。
- 执行 `STBaseProjectTests` 中错误桥接相关测试的编译验证；若 host 环境无法运行 iOS 测试，明确记录为未运行。
- 检查新包 `PrivacyInfo.xcprivacy` 随 target 声明为 resource，并说明宿主使用 `STBiometric` 时需自行配置 `NSFaceIDUsageDescription`。

## Risks / non-blocking open questions
- `STKeychainError.biometricNotAvailable` 等 case 在骨架中残留但不再抛出。
- 新包复制了少量 Keychain 查询代码，后续普通 Keychain 行为变更时需要同步确认。
- 未做真实设备 Face ID / Touch ID 运行验证；`NSFaceIDUsageDescription` 的实际系统弹窗行为需宿主集成后验证。
- 沿用当前验证限制：SwiftPM 无法在 macOS host 上运行 iOS test bundle，因此只能编译测试代码，不能执行测试。

## Out of scope
- 不迁移 UserDefaults / 文件时间戳 / 磁盘空间等 Required Reason API；它们继续由 `STBaseProject/Sources/PrivacyInfo.xcprivacy` 覆盖。
- 不重构 `STKeychainHelper` 的普通 Keychain API 命名。
- 不修改 `STSecurityConfig` 的安全配置存储语义。
- 不为已有宿主代码提供 `STKeychainHelper` 生物识别 API 的兼容别名。
