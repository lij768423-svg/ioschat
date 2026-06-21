# Hermes iOS — HANDOFF

> 续作交接文档。**先读这份，再读计划文件。** 2026-06-21 起进入原生 UI 重设计阶段。

## 总览

把鸿蒙 ArkTS 应用移植到 iOS SwiftUI，做**完整 1:1 功能对齐 + bug 修复**。

- **源（鸿蒙）**：`/Users/lijunjie/DevEcoStudioProjects/MyApplication2/entry/src/main/ets/`（~12.3k 行）
- **目标（iOS）**：`/Users/lijunjie/ioschat/Hermes/`（Swift）
- **完整计划**：`/Users/lijunjie/.claude/plans/sparkling-marinating-scone.md`（10 个 Phase，0–9）
- 用户语言：**中文**。回复用中文。
- Markdown 内联解析的坑**已修**（见 memory `markdown-inline-parser-gotchas`），别重做。

## 当前最高优先级：iOS 27 UI 重设计（2026-06-21）

用户已从 3 个视觉方向中选择 **方案 3「Conversational Canvas」**。不要再回到旧版“整块顶栏 + 大灰消息卡 + 三个附件按钮”的布局。

- **视觉真值**：`/Users/lijunjie/ioschat/design-audit/references/03-conversational-canvas.png`
- **改前真机图**：`/Users/lijunjie/ioschat/design-audit/screenshots/03-chat-current-device.png`
- **首轮改后真机图**：`/Users/lijunjie/ioschat/design-audit/screenshots/04-chat-redesign-device.png`
- 设计原则：对话内容是主角；Liquid Glass 只用于导航按钮、输入框和浮层；助手正文直接落在页面上；用户消息用克制蓝；暖琥珀仅作 Hermes 标记/焦点色；不要渐变、霓虹或卡片套卡片。

### 已完成的首轮重写

- `ChatTopBar.swift`：移除整条玻璃胶囊，改成透明顶部区域 + 三个独立玻璃按钮。
- `MessageBubble.swift`：助手消息去掉大灰卡，改成正文式排版并增加小型 Hermes `sparkles` 标记；用户消息改为蓝色紧凑气泡。
- `InputBar.swift`：照片/相机/文件折叠进单一 `+` 菜单；输入框与发送按钮合为一个浮动玻璃胶囊。
- `MessageList.swift` / `EmptyState.swift`：调整对话节奏和空态层级。
- `SideDrawer.swift` / `ConversationListView.swift` / `ConversationRow.swift`：抽屉收窄为圆角材质浮层，降低遮罩、选中态和阴影的笨重感。
- `Theme.swift`：暖琥珀保留为品牌色，用户气泡独立使用深蓝。
- 已使用真机 `jiji的iPhone`（iPhone 17 Pro Max，iOS 27 beta）构建、安装和启动成功；不要占用 Claude 正在使用的模拟器。

### 2026-06-21 最新完成：输入法与公式渲染

- **中文输入法吞字已修复**：`InputBar.actionTapped()` 不再等待 SwiftUI `Binding` 提交 marked text；发送瞬间遍历当前窗口找到真实 UIKit first responder，通过 `UITextInput.text(in:)` 读取屏幕上肉眼可见的完整文本，再 `unmarkText()`、失焦并发送。已针对“你好小宝宝”末尾候选词被吞的问题修正。
- **Markdown LaTeX 已完成并在真机验收正常**：
  - `InlineSpan` 新增 `.math(String)`；`Block` 新增 `.mathBlock(String)`。
  - `MarkdownParser` 支持 `$...$`、`\\(...\\)`、`$$...$$`、`\\[...\\]`。
  - 对 `hermes-agent` 无视定界符的情况，增加高置信度裸公式行识别；只识别无 CJK 且数学信号足够强的独立行，避免把普通中文误判成公式。
  - `MarkdownView` 继续原生渲染标题、列表、代码等内容，只把公式段落交给透明 `WKWebView + MathJax` 排版。
  - `RequestBuilder` 在 Markdown/LaTeX 开启时提示模型使用标准 `$`/`$$` 定界符。
  - `MarkdownParserTests` 新增行内公式、块公式、裸公式与中文误判保护测试；已在真机定向测试通过。
- MathJax 当前从 `cdn.jsdelivr.net` 加载；用户已确认真机显示正常。若未来离线或网络环境出现空白公式，再把 MathJax JS 资源内置到 App，不要先推翻 AST 方案。

### 重设计下一步

1. **立即开始设置页重设计**：放弃放大的系统 `Form` 观感，改为紧凑分区、清晰字段层级和克制玻璃导航；保留所有配置能力与即时持久化。
2. 设置页优先顺序：API/模型与连接状态 → 回复模式 → 生成参数 → 对话显示/记忆 → 诊断/数据/关于。
3. 每轮都在 `jiji的iPhone` 真机构建安装并截图；不要占用 Claude 的模拟器。
4. 设置页完成后补齐聊天页、抽屉、附件菜单、图片预览、模型选择的 `design-qa.md`；修完 P0/P1/P2 后 `final result` 才能写 `passed`。

## 工具链 & 验证

```bash
cd /Users/lijunjie/ioschat/Hermes
xcodebuild -quiet -project Hermes.xcodeproj -scheme Hermes \
  -configuration Debug \
  -destination 'id=00008150-00185D1A0190C01C' \
  -derivedDataPath build/DerivedData build

xcrun devicectl device install app \
  --device A658A894-C052-50A5-8728-D6B54DC1FE49 \
  build/DerivedData/Build/Products/Debug-iphoneos/Hermes.app

xcrun devicectl device process launch \
  --device A658A894-C052-50A5-8728-D6B54DC1FE49 \
  app.lijunjie.hermes
```
真机 UDID：`00008150-00185D1A0190C01C`；CoreDevice ID：`A658A894-C052-50A5-8728-D6B54DC1FE49`。

真机跑测试时 test target 的旧 Team ID 会报签名错误，命令额外加：

```bash
DEVELOPMENT_TEAM=SFVXY3CM63 -allowProvisioningUpdates
```

真机截图：Xcode 按 `Shift + Command + 2` → Devices → `jiji的iPhone` → **Take Screenshot**，文件自动保存到桌面。不要使用 `idevicescreenshot`（iOS 27 已不提供旧 screenshotr service）。

## ⚠️ 关键：新增文件必须手动登记进 pbxproj

`Hermes.xcodeproj/project.pbxproj` **不是** file-system-synchronized（objectVersion 77 经典格式）。
新建任何 `.swift` 后，必须往 pbxproj 注入 4 处：PBXBuildFile、PBXFileReference、所属 PBXGroup children、对应 target 的 Sources build phase。

用过的注入脚本模式（ID 约定：`AA01DA7E00010000000000XX`，**app target 下一个可用序号是 44，test target 下一个是 14**）：

```python
# 见历史：在 "/* Begin PBXBuildFile section */\n" 和 "/* Begin PBXFileReference section */\n" 后插入；
# 在目标 PBXGroup 的某个已知 child 行后插入 fileref；
# 在 Sources phase 锚点 "C9A18769...MessageList.swift in Sources */," 后插入 buildfile（app target）
# 或 "49FE1795...ChatServiceTests.swift in Sources */," 后插入（test target）。
```
已登记的 group：`Sources/Views/Drawer`（新建，id `AA01DA7E0001000000000009`）。

## 已完成（已构建 + 测试通过）

### Phase 0 — Bug 修复 + 接通未用部分 ✅
- `App/HermesApp.swift`：加 `@Environment(\.scenePhase)`，`.background/.inactive` 时 `await ChatService.shared.flushNow()`（防丢数据）。
- `ChatService.swift`：新增 `flushNow()`；`ConversationPersisting` 协议加 `saveConversationsNow`（默认回退到防抖写）。
- `PersistenceStore.swift`：新增 `saveConfigNow` / `saveConversationsNow`（立即原子写，绕过防抖）。
- `MessageList.swift`：用 `.onScrollGeometryChange` 检测是否贴底（80pt 阈值），修自动滚动 bug（原 `stickToBottom` 恒 true）。
- `ChatService.handle()`：SSE `.phase` 事件 → 写入 `Message.phase` 并 emit（不再丢弃）；`.image` 留待 Phase 4。
- `MarkdownParser.swift`：删除死代码 `append_placeholder_skip()`（调用处 + extension 定义）。
- 测试：`ChatServiceTests` 加 `test_phaseEvent_setsMessagePhase` / `test_flushNow_writesImmediately`。

### Phase 1 — 会话抽屉 / 多会话管理 ✅
- 新建 `Sources/Util/DateGroup.swift`：`DateGroup` 枚举 + `ConversationGrouping.group/buildGroups`（置顶桶优先，日期分组，桶内 updatedAt 倒序）。
- 新建 `Sources/Views/Drawer/`：`ConversationRow.swift`（状态色点+标题+snippet+选中高亮）、`ConversationListView.swift`（分组 List + swipeActions 重命名/置顶/删除 + contextMenu + 重命名 alert + 删除确认 + 新建 + 设置入口 + 空态）、`SideDrawer.swift`（左侧抽屉 overlay + 拖拽关闭）。
- `ChatService.swift`：新增 `renameConversation` / `togglePin` / `deleteConversation`（`setCurrent` 已有）。
- `ChatScreen.swift`：用 `SideDrawer` 包裹；`ChatTopBar.swift` 汉堡图标改成 `onMenu` 打开抽屉。
- 测试：新建 `HermesTests/DateGroupTests.swift`（5 个，已登记进 test target）。

### Phase 2 — 单条消息操作栏 ✅
- `Message.swift`：加 `isResumable`（stopped/failed 且有内容）。
- `ChatService.swift`：新增 `editAndResend` / `continueGenerate` / `retryLast` / `deleteMessage`；`startStream` 加 `explicitHistory:` 参数（continueGenerate 用合成"请从上一段结尾继续"指令，不持久化）。
- 新建 `Sources/Views/Chat/MessageActionsBar.swift`（复制/重生/继续/编辑/删除，按角色分支）。
- `MessageBubble.swift`：点击气泡 toggle 操作栏；复制走 `UIPasteboard`；内含 `EditMessageSheet`（编辑重发）。回调经 `MessageList` → `ChatScreen` → ChatService。
- 测试：`ChatServiceTests` 加 editAndResend/deleteMessage/continueGenerate 3 个。

### Phase 3 — 设置完善 ✅

- 配置 schema 升至 v2，加入生成参数、显示/联网开关、工具轮次、记忆字段、三级超时和字号；自定义解码兼容 v1 JSON。
- 请求体接入 `temperature` / `top_p` / 可选 `max_tokens`；完整移植系统提示词拼装。
- 新建 `ModelSelectorSheet.swift`，设置页与引导页均可从 `/models` 拉取、搜索并选择模型；设置页支持连接测速。
- 设置页补齐回复模式、生成参数、对话显示、记忆知识、诊断超时、主题字号、数据和关于分组；关闭时立即落盘，空 API Key 会从 Keychain 删除。
- 全局字号接入 Dynamic Type；`renderMarkdown` 已实际控制助手消息渲染。
- 新建 `ConfigAndRequestTests.swift`（4 个）；2026-06-20 `build test` **62 个测试全绿**。

## 后续阶段状态

按计划文件执行：
- **P4 图片与视觉 ✅**：`Attachment`、消息图片/附件持久化、多模态 data URL、相册选图（最多4张/8MB）、相机拍照、UTF-8 文本文件（1MB）、SSE 图片、Markdown 图片、全屏预览和相册保存已完成。
- **P5 引用渲染 ✅**：结构化 citation 已从 SSE 写入消息并由可折叠 `CitationsBlockView` 展示和打开链接。
- **P6 非流式 ✅**：`config.enableStream=false` 时走一次性 `/chat/completions` 并统一转成 chunk/done 事件。
- **P7 通知+后台 ✅**：流式期间 `beginBackgroundTask`，结束/失败/取消释放；后台完成或失败时发本地通知。
- **P8 草稿 ✅**：`DraftStore.swift` 按会话保存文本和附件，500ms 防抖、切换恢复、发送清除、后台立即落盘。
- **P9 视觉打磨 ✅（核心）**：阶段状态条、暖琥珀 tint、代码块复制按钮已完成。

## 鸿蒙→iOS API 映射（速查）
preferences→PersistenceStore+Keychain（已）/ SSE→URLSession.bytes（已）/ HDS 抽屉→自定义 SideDrawer（已）/ photoAccessHelper·cameraPicker→PHPicker·UIImagePickerController / notificationManager→UNUserNotificationCenter / backgroundTaskManager→beginBackgroundTask / 剪贴板→UIPasteboard（已用）/ openLink→UIApplication.open / 存相册→PHPhotoLibrary。

## 续作第一步
1. 先阅读“当前最高优先级”和“输入法与公式渲染”两节，不要重写已经验收的公式 AST。
2. 下一步直接重做 `SettingsView.swift`，但不得删除任何现有设置项、Keychain 行为或即时保存逻辑。
3. 新增 Swift 文件必须手动登记 `pbxproj`；优先在现有设置组件内重构，减少工程文件风险。
4. 每次交付前真机构建、覆盖安装、打开目标页面截图；公式与中文输入发送是回归必测项。
