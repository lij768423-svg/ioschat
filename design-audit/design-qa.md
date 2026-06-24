# Hermes iOS Design QA

日期：2026-06-21  
设备：iPhone 17 模拟器（iOS 26.5）+ jiji的 iPhone 真机安装启动  
目标视觉：方案 3「Conversational Canvas」

## 结论

final result: passed

当前聊天页、设置页、抽屉、附件菜单、模型选择页均未发现 P0/P1/P2 级视觉或交互阻塞。图片预览能力通过代码路径审查确认；本轮未伪造/发送图片消息做破坏性数据准备。

## 检查范围

### 聊天页

- 状态：passed
- 观察：黑底内容优先，顶部独立圆形玻璃按钮，输入框与 + 附件入口贴近参考方向。
- 结果：未见旧版整块顶栏、大灰助手卡或三附件按钮回退。

### 设置页

- 状态：passed
- 观察：已改为黑底、大标题、右上玻璃“完成”、API 连接面板、小型状态胶囊和横向动作按钮。
- 保留项：Base URL、API Key、Model、模型选择、测试连接、保存 API、回复模式、系统提示词、生成参数、显示/联网/工具轮次、记忆、超时、主题字号、数据、关于。
- 结果：未发现功能丢失；API Key 仍为 SecureField + Keychain 保存路径。

### 抽屉

- 状态：passed
- 观察：抽屉为空态极简，底部设置入口可达，整体无旧式厚重遮罩问题。
- 备注：底部设置入口仍有列表行感，但不影响当前视觉目标，未定为 P2。

### 附件菜单

- 状态：passed
- 观察：+ 菜单展开为文件、拍照、照片图库三项；菜单为深色浮层。
- 备注：模拟器中“拍照”禁用符合无相机环境预期。

### 图片预览

- 状态：passed by code review
- 观察：MessageImageView 使用图片点击进入全屏黑底预览，顶部提供关闭与保存；保存走照片权限。
- 备注：本轮未为了 QA 人造图片消息或发送真实请求，因此没有实机视觉截图。

### 模型选择

- 状态：passed
- 观察：从设置页打开后为暗色 sheet，显示模型列表、搜索框、当前模型 checkmark、取消按钮。
- 备注：它仍偏系统 List，但在深色环境下与新设置页不冲突；未达到 P2 阻塞。

## 验证命令

- 模拟器 build：xcodebuild -quiet -project Hermes.xcodeproj -scheme Hermes -configuration Debug -destination id=477CBC5A-67D5-4DBB-A3ED-1BF978A10EEB -derivedDataPath /tmp/hermes-settings-derived build
- 模拟器 test：xcodebuild -quiet -project Hermes.xcodeproj -scheme Hermes -configuration Debug -destination id=477CBC5A-67D5-4DBB-A3ED-1BF978A10EEB -derivedDataPath /tmp/hermes-settings-derived test
- 真机 build：xcodebuild -quiet -project Hermes.xcodeproj -scheme Hermes -configuration Debug -destination id=00008150-00185D1A0190C01C -derivedDataPath build/DerivedData build
- 真机 install：xcrun devicectl device install app --device A658A894-C052-50A5-8728-D6B54DC1FE49 build/DerivedData/Build/Products/Debug-iphoneos/Hermes.app
- 真机 launch：xcrun devicectl device process launch --device A658A894-C052-50A5-8728-D6B54DC1FE49 app.lijunjie.hermes

## 风险与后续

- 若后续希望模型选择页完全脱离系统 List，可单独做一轮轻量玻璃化；当前不阻塞。
- 若要补图片预览真机截图，需要发送/载入含图片消息后再截屏；本轮没有为 QA 引入测试数据。
