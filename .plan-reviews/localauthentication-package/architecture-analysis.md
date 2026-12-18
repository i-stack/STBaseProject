# 架构分析 — localauthentication-package

## 涉及文件
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STSecurity/STKeychainHelper.swift` — 同时承载普通 Keychain 读写与 LocalAuthentication / 生物识别 Keychain 访问；`import LocalAuthentication`，定义 `STKeychainAccessControl` 的 biometric / devicePasscode 分支，提供 `st_loadData(authenticationContext:authenticationPrompt:)`、`st_isBiometricAvailable()`、`st_getBiometricType()`、`st_saveWithBiometric()`、`st_loadWithBiometric()`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STSecurity/STSecurityConfig.swift` — 内部使用 `STKeychainHelper.st_loadData` / `st_saveData` / `st_delete` 读写安全配置，均不传 `authenticationContext`。
- `/Users/song/Desktop/iOS/STBaseProject/Sources/STError/STErrorBridge.swift` — `extension STKeychainError: STErrorConvertible`，依赖 `STKeychainError` 类型。
- `/Users/song/Desktop/iOS/STBaseProject/Package.swift` — `STBaseProject` umbrella 以 `path: "Sources"` 编译 `Sources/STSecurity`，因此 `LocalAuthentication` 随 umbrella 进入宿主依赖图。
- `/Users/song/Desktop/iOS/STBaseProject/Tests/STBaseProjectTests/STErrorBridgeTests.swift` — 测试 `STKeychainError` 映射。

## 调用链
```
STSecurityConfig.load()
  → STKeychainHelper.st_loadData(key)  // 不传 authenticationContext，普通 Keychain 读取
      → SecItemCopyMatching(query)

宿主调用生物识别读取
  → STKeychainHelper.st_loadWithBiometric(key, reason)
      → STKeychainHelper.st_isBiometricAvailable()
          → LAContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics)
      → LAContext()
      → STKeychainHelper.st_loadData(..., authenticationContext: context, authenticationPrompt: reason)
          → context.localizedReason = reason
          → SecItemCopyMatching(query)  // accessControl 为 biometricCurrentSet 时触发系统生物识别验证
```

## 修改影响面
- 修改 `STKeychainHelper.swift` 移除 `import LocalAuthentication` 与 biometric access control 分支：会影响 `STSecurityConfig.swift` 的普通 Keychain 调用（需保持 `st_loadData` / `st_saveData` / `st_delete` 签名中非认证参数不变）、`STErrorBridge.swift` 的 `STKeychainError` 映射，以及 `STErrorBridgeTests.swift`。
- 新增独立包承载生物识别能力：新包需要自己的 Keychain 读取实现或依赖一个不含 LocalAuthentication 的 Keychain 模块；若依赖 `STBaseProject` umbrella 会把 LocalAuthentication 重新带回宿主依赖图。
- 若把整个 `STKeychainHelper.swift` 搬到新包：`STSecurityConfig.swift` 将需要依赖新包，形成骨架反向依赖设备能力包，与“宿主引入 STBaseProject 零权限配置”冲突。

## 潜在风险（若有）
- `STKeychainAccessControl` 中即使不显式使用 `LAContext`，biometric / devicePasscode 分支仍会让 Keychain 在系统层触发 Face ID / Touch ID / 密码验证；仅删除 `import LocalAuthentication` 和四个生物识别方法不足以达到零配置，需同时处理这些 access control 分支。
- `STKeychainError.biometricNotAvailable` 在移走生物识别方法后可能变成未使用 case，但保留不影响编译。
