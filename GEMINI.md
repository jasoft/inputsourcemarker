# InputSourceMarker 开发记录

## 已知问题

### 1. 辅助功能授权重复弹窗
- **现象**: 每次启动应用都会弹出请求辅助功能（Accessibility）权限的窗口，即使之前已经授权过。
- **原因分析**: 
  - 应用在项目目录下的 `dist/` 文件夹中运行，且使用临时签名（Ad-hoc Signing）。
  - macOS 的 TCC (Transparency, Consent, and Control) 机制对非固定路径或签名不稳定的应用会重复验证权限。
- **解决方案**:
  - 将应用构建后移动到 `/Applications` 目录运行。
  - 确保应用具有稳定的 Bundle ID (`com.ursoftware.inputsourcemarker`)。
  - 每次构建后自动同步到 `/Applications/InputSourceMarker.app`。

## 构建流程优化
- 修改了 `script/build_and_run.sh`，在构建完成后自动将应用复制到 `/Applications` 目录。
- 运行命令改为从 `/Applications` 启动。

### 2. 打字时提示器重复显示
- **现象**: 在输入框内打字时，HUD 会随着光标移动频繁刷新，产生视觉干扰。
- **原因分析**: 
  - 应用监听了全局键盘事件（`key-down`），每次按键都会触发焦点检测。
  - `AccessibilityMonitor` 在检测到光标微调或收到按键触发时，会强制通知 `AppDelegate`。
  - `AppDelegate` 原本没有过滤同一 App 内的重复请求。
- **解决方案**:
  - 在 `AppDelegate` 中引入 `lastShownAppPID` 和 `lastShownInputSourceID`。
  - 只有在 **切换了 App** 或 **切换了输入法** 时，才在第一次获得焦点时显示一次 HUD。
  - 在同一个 App 内使用同一个输入法持续输入时，不再重复触发 HUD。
