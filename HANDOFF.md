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

### 重设计下一步

1. 在真机抽屉里选回有图片的“你好”会话，重新截图，与视觉真值做同状态 Design QA。
2. 修完 QA 中的 P0/P1/P2，再写项目根目录 `design-qa.md`，`final result` 必须为 `passed`。
3. 第二轮处理设置页：放弃放大的系统 `Form` 观感，改为紧凑分区、清晰字段层级和克制玻璃导航；不得在聊天页 QA 前抢跑。
4. 后续覆盖抽屉、附件菜单、图片预览、模型选择与设置页关键状态。

## 工具链 & 验证

```bash
cd /Users/lijunjie/ioschat/Hermes
xcodebuild -scheme Hermes -project Hermes.xcodeproj \
  -destination 'platform=iOS Simulator,name=iPhone 17' build test
```
Xcode 26.5；scheme `Hermes`；iPhone 17 模拟器（已启动）。当前 **58 个测试全绿**。

## ⚠️ 关键：新增文件必须手动登记进 pbxproj

`Hermes.xcodeproj/project.pbxproj` **不是** file-system-synchronized（objectVersion 77 经典格式）。
新建任何 `.swift` 后，必须往 pbxproj 注入 4 处：PBXBuildFile、PBXFileReference、所属 PBXGroup children、对应 target 的 Sources build phase。

用过的注入脚本模式（ID 约定：`AA01DA7E00010000000000XX`，**下一个可用序号是 22**，测试 target 用过到 11）：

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
1. 核心 Phase 0–9 已完成；下一步是更细的真机交互验收和发布前收尾。
2. 新增 Swift 文件继续手动登记 `pbxproj`；app target 已用至 39，test target 已用至 13。
3. 当前模拟器基线：`build test` 68 绿；相机版暂未覆盖真机安装。
