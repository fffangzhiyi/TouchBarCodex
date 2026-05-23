# Codex Touch Bar 额度显示小工具设计文档

日期：2026-05-21（更新于 2026-05-23）

## 1. 目标

开发一个仅供个人使用的 macOS 常驻小工具，在使用 Codex Desktop 时，于 Touch Bar 中动态显示：

- `5H` 剩余额度进度条
- `Week` 剩余额度进度条
- 两个额度窗口对应的相对重置倒计时
- 当前会话的 `Ctx` 上下文剩余额度进度条

该工具应满足以下约束：

- 无感运行，不弹出主窗口
- 不显示 Dock 图标
- 仅在 Codex 处于前台时显示 Touch Bar 内容
- 以 Codex 本地会话落盘数据为唯一数据源
- 优先保证轻量、稳定、低打扰，而非产品化通用性

## 2. 范围

### 2.1 本期包含

- 读取 Codex 本地 `rollout-*.jsonl` 会话文件
- 读取 `~/.codex/auth.json` 并通过 OAuth API 获取实时 token 额度
- 通过 `logs_2.sqlite` 中的 `thread/resume` 事件实时检测会话 tab 切换
- 解析额度相关事件
- 在 Touch Bar 中渲染 token 额度与上下文额度进度条
- Token 额度以 OAuth API 为准，上下文额度以本地 `token_count` 事件为准
- 显示 5 小时窗口和周窗口的相对重置倒计时（含重置检测和下一窗口计算）
- 在切换对话 tab 时即时同步上下文额度（无需发送消息）
- 在重启后能从历史 rollout 中恢复最近一次有效额度快照
- 在 Codex 前台时显示，在切出 Codex 时隐藏（保留已加载数据）
- 基础异常降级显示

### 2.2 本期不包含

- 面向他人的安装器或分发能力
- 通用设置面板
- 历史统计、趋势图、通知中心
- 多平台支持
- 对外 API
- 依赖云端或官方接口取数

## 3. 已确认的数据来源

工具采用**双数据源**方案：OAuth API 为主（实时额度），本地文件为辅（上下文 + 降级）。

### 3.1 OAuth API（token 额度主数据源）

通过读取 `~/.codex/auth.json` 中的 OAuth `access_token`，调用：

- `GET https://chatgpt.com/backend-api/wham/usage`

返回实时 token 额度数据，响应格式为：

- `rate_limit.primary_window.used_percent`
- `rate_limit.primary_window.limit_window_seconds`（转为 `window_minutes`）
- `rate_limit.primary_window.reset_at`
- `rate_limit.secondary_window`（同上结构）

API 数据与 Codex 应用内显示完全一致。每 30 秒轮询一次，启动时立即获取。

### 3.2 本地会话文件（上下文 + 降级）

从本地 `rollout-*.jsonl` 中获取以下字段：

- `rate_limits.primary.used_percent`
- `rate_limits.primary.window_minutes`
- `rate_limits.primary.resets_at`
- `rate_limits.secondary.used_percent`
- `rate_limits.secondary.window_minutes`
- `rate_limits.secondary.resets_at`
- `info.last_token_usage.input_tokens`（当前上下文窗口实际使用量）
- `info.model_context_window`

从 `logs_2.sqlite` 中获取 `codex.rate_limits` websocket 事件作为降级数据源（token 额度，无上下文）。

当前观察到的语义为：

- `primary.window_minutes` 对应 5 小时额度窗口
- `secondary.window_minutes` 对应 7 天额度窗口
- `last_token_usage.input_tokens` 对应最近一次请求送入模型的 input token 数，反映当前上下文窗口实际填充量（非累计值）
- `total_token_usage.total_tokens` 为对话累计值，不用于上下文计算（累计值永远超过窗口大小）
- `info.model_context_window` 对应当前模型上下文窗口大小

### 3.3 会话切换检测

通过监听 `logs_2.sqlite` 中的 `thread/resume` RPC 事件实时感知用户切换对话 tab：

- Codex Desktop 每次切换对话时发送 `thread/resume` JSON-RPC 请求
- 日志写入 `logs_2.sqlite`，包含被切换到的 `thread_id`
- 轮询间隔 1 秒，提取 `thread_id` 后通过 `state_5.sqlite` 查找对应 `rollout_path`
- 检测到切换后立即扫描新会话的 rollout 文件获取上下文额度

该信号独立于消息活动——仅切换 tab 即可触发，无需发送消息。

## 4. 核心交互与显示规则

### 4.1 Touch Bar 内容

Touch Bar 仅显示单行内容，包含四块：

1. `5H` 标签 + 10 格剩余额度条
2. `Week` 标签 + 10 格剩余额度条
3. 相对倒计时文本，例如 `2h 12m · 6d 7h`
4. 白色竖线分隔符 + `Ctx` 标签 + 10 格上下文剩余额度条

布局顺序固定为：

```text
5H [bar] [85%]  Week [bar] [55%]  2h 12m · 6d 7h  |  Ctx [bar] [75%]
```

### 4.2 进度条语义

- 进度条显示的是`剩余额度`
- token 额度计算方式：`remainingPercent = 100 - usedPercent`
- 上下文额度计算方式：`remainingPercent = 100 - last_input_tokens / model_context_window * 100`
  - 使用 `last_token_usage.input_tokens`（每次请求实际使用的 input token 数），而非累计 `total_token_usage.total_tokens`
  - 累计值在长对话中始终远超窗口大小，会导致剩余恒为 0%
  - `input_tokens` 随对话动态变化，反映当前上下文窗口的真实填充水平
- 每条进度条按 10 格视觉切分
- `Ctx` 与 `5H`、`Week` 使用相同进度条组件、颜色规则和百分比文本格式

### 4.3 连续进度表现

进度条必须是“看起来像格子，但实际可连续覆盖”的形式，不采用纯离散格开关。

视觉规则：

- 底层始终渲染 10 个浅灰色小圆角方块
- 上层按真实剩余比例做彩色覆盖
- 例如 `85%` 应显示为 `8 个整格 + 1 个半格`
- 从 `100%` 到 `90%` 的变化必须平滑过渡，不允许直接丢失一整格

### 4.4 颜色规则

颜色按`剩余额度百分比`判断：

- `> 60%`：绿色
- `20% - 60%`：黄色
- `< 20%`：红色

同一条进度条在同一时刻仅使用一种语义色，不做渐变分段。

### 4.5 倒计时规则

右侧文本显示相对重置时间，不显示绝对时间。

建议格式：

- 5 小时窗口：`2h 12m`
- 周窗口：`6d 7h`
- 合并展示：`2h 12m · 6d 7h`

当某一窗口数据缺失时，对应位置显示 `--`。

## 5. 技术方案

### 5.1 技术栈

采用：

- `Swift`
- `AppKit`
- `NSApplication`
- `NSCustomTouchBarItem`
- `DispatchSourceFileSystemObject` 或等效文件监听能力

不采用：

- `SwiftUI` 作为主 UI 层
- `Electron`
- 任何非 Codex 官方的第三方云服务

选择原因：

- 原生 Touch Bar 支持最直接
- 进程体积最小
- 后台常驻最轻
- 前台应用切换和 Touch Bar 生命周期控制最稳定

### 5.2 运行形态

工具以 macOS 后台 agent 形态运行：

- 无主窗口
- 无 Dock 图标
- 可在登录后自动启动
- 常驻后台，但仅在 Codex 为前台应用时展示 Touch Bar

## 6. 模块划分

建议拆分为以下 9 个模块。

### 6.1 `CodexAppMonitor`

职责：

- 监听前台应用切换
- 判断当前前台是否为 Codex Desktop
- 进入 Codex 前台时触发会话发现与 Touch Bar 挂载
- 离开 Codex 前台时隐藏 Touch Bar 内容（保留已加载数据，不清除上下文）

输出：

- `isCodexActive`

### 6.2 `CodexSessionLocator`

职责：

- 在 `~/.codex/state_5.sqlite` 与 `~/.codex/sessions/` 中定位当前活跃线程
- 找到活跃线程对应的 `rollout_path`
- 在线程切换时提供新的监听目标
- 支持通过 `thread_id` 直接查找会话（`locate(byThreadId:)`）

建议策略：

- 优先根据 `state_5.sqlite` 中最近更新的线程定位当前活跃会话
- 再映射到对应 `rollout-*.jsonl`
- 若定位失败则返回空状态，不做侵入式提示
- 按 `thread_id` 查找时直接查询 `threads` 表

### 6.3 `CodexSessionMonitor`

职责：

- 轮询 `logs_2.sqlite` 中最近的 `thread/resume` RPC 事件
- 提取 `thread_id`，检测用户是否切换了对话 tab
- 独立于消息活动：仅切换 tab 即可触发，无需发送消息

输出：

- `onThreadChanged` 回调，携带切换到的 `thread_id`

### 6.4 `CodexOAuthQuotaReader`

职责：

- 读取 `~/.codex/auth.json` 获取 OAuth `access_token`
- 调用 `GET https://chatgpt.com/backend-api/wham/usage` 获取实时 token 额度
- 解析 API 响应（`rate_limit.primary_window/secondary_window` 格式）并转为标准 `QuotaSnapshot`

输出：

- `fetchSnapshot() async -> QuotaSnapshot?`

### 6.5 `QuotaStreamReader`

职责：

- 监听当前 `rollout-*.jsonl` 的追加写入
- 从新追加内容中提取最新的 `token_count` 事件
- 解析额度窗口信息与上下文信息并输出标准化数据
- 启动或定期重读时委托 `QuotaFileSnapshotReader` 查找最近有效快照

### 6.6 `QuotaFileSnapshotReader`

职责：

- 从 `rollout-*.jsonl` 末尾向前分块扫描
- 提供两种扫描模式：
  - `latestSnapshot()`：完整扫描，要求 `rate_limits` 有效
  - `latestContextSnapshot()`：仅扫描上下文数据，不依赖 `rate_limits`
- 避免固定尾部窗口被大块工具输出、日志或长消息挤出有效额度事件
- 控制最大扫描字节数（32 MB），避免对极大历史文件做无界全量读取

标准化输出建议：

```text
QuotaSnapshot
- primaryUsedPercent: Double
- primaryResetAt: Date
- primaryWindowMinutes: Int
- secondaryUsedPercent: Double
- secondaryResetAt: Date
- secondaryWindowMinutes: Int
- contextUsedTokens: Double?
- contextWindowTokens: Double?
- capturedAt: Date
- isContextOnly: Bool
```

### 6.7 `QuotaViewModel`

职责：

- 将原始额度快照转换为展示数据
- 生成剩余百分比
- **检测重置**：当 `now >= resetAt` 时自动将 `usedPercent` 视为 0（100% 剩余）
- **计算下一个重置时间**：当前窗口已过期时，根据 `windowMinutes` 推算下次重置
- 生成颜色状态
- 生成 10 格连续覆盖比例
- 生成相对倒计时文本
- 在上下文数据缺失时输出灰色 `Ctx [--]`

建议输出结构：

```text
QuotaDisplayState
- primaryRemainingPercent: Double
- secondaryRemainingPercent: Double
- contextRemainingPercent: Double
- primaryColor: QuotaColor
- secondaryColor: QuotaColor
- contextColor: QuotaColor
- primaryCountdownText: String
- secondaryCountdownText: String
- combinedCountdownText: String
- lastUpdatedAt: Date
- availability: available | unavailable | waiting
```

### 6.8 `TouchBarController`

职责：

- 构造并管理 Touch Bar 内容
- 渲染 `5H`、`Week`、倒计时、白色竖线、`Ctx` 五部分
- 响应展示状态更新
- 在 Codex 前台时显示，在非前台时隐藏

### 6.9 `QuotaParser`

职责：

- 从 `token_count` 事件行中解析完整额度快照
- 从 `token_count` 事件行中独立提取上下文信息（`contextSnapshot(fromLine:)`），不依赖 `rate_limits`
- 从 OAuth API 响应中解析额度快照（`snapshot(fromOAuthResponse:)`），处理 `primary_window/secondary_window` 格式
- 不强制验证 `window_minutes` 具体值，保证前向兼容

## 7. 数据流

完整数据流如下：

1. `CodexAppMonitor` 发现 Codex 进入前台
2. `CodexSessionLocator` 定位当前活跃会话及其 `rollout` 文件
3. `CodexSessionMonitor` 启动，监听 `logs_2.sqlite` 中的 `thread/resume` 事件
4. `CodexOAuthQuotaReader` 异步获取实时 token 额度（启动时 + 每 30 秒）
5. `QuotaStreamReader` 启动监听，并通过 `QuotaFileSnapshotReader` 从历史内容恢复最近一次有效快照（包括完整快照和仅上下文快照）
6. 文件出现新的 `token_count` 事件
7. `QuotaStreamReader` 解析增量内容并生成新的 `QuotaSnapshot`
8. `QuotaViewModel` 将快照转为 `QuotaDisplayState`（含重置检测和下一个窗口计算）
9. `TouchBarController` 更新 Touch Bar 显示
10. 如果 `CodexSessionMonitor` 检测到用户切换对话 tab：
    - 通过 `thread_id` 查找新会话
    - 清空旧上下文、切换到新会话 rollout 文件
    - 立即扫描获取新会话的上下文额度
11. 如果 `pollRefresh` 定时器检测到 `state_5.sqlite` 中的会话变化：
    - 仅在 session monitor 未检测到不同会话时执行切换
    - 避免 monitor 和 poll 互相冲突
12. 如果 Codex 失去前台焦点：
    - 隐藏 Touch Bar
    - 保留所有已加载数据（不清除上下文），切回时直接恢复显示

## 8. 刷新机制

采用”OAuth 实时 + 事件驱动 + 低频心跳兜底”的刷新策略。

### 8.1 OAuth 实时刷新

- 启动时立即通过 `CodexOAuthQuotaReader` 获取实时 token 额度
- 固定每 `30 秒` 轮询一次 OAuth API
- OAuth 数据与本地数据进行合并：token 额度以 API 为准，上下文以本地文件为准

### 8.2 文件事件驱动

- 监听 `rollout-*.jsonl` 文件追加
- 只要出现新的有效 `token_count` 事件，立即刷新 `5H`、`Week`、`Ctx` 进度条和倒计时基准数据

目标：

- 对话进行中尽可能接近实时
- 避免高频全文件轮询

### 8.3 会话切换检测

- `CodexSessionMonitor` 每 `1 秒` 轮询 `logs_2.sqlite` 中的 `thread/resume` 事件
- 检测到用户切换对话 tab 后立即定位新会话、加载上下文
- 无需等待消息活动即可感知切换

### 8.4 倒计时刷新

- 固定每 `15 秒` 刷新一次倒计时文本
- 仅重算文本，不重新解析整份文件

目标：

- 保持倒计时自然走动
- 控制 CPU 占用

### 8.5 兜底重读

- 若 Codex 仍在前台，每 `3 秒` 重新定位当前会话并重读最近有效快照
- 重读不是固定尾部 `N KB`，而是从文件末尾向前分块扫描（32 MB 上限），直到找到最近一条 `token_count` 或达到扫描上限
- 该路径同时用于应用启动、会话切换和文件监听漏事件后的恢复
- 如果完整快照扫描成功但缺少上下文数据，自动尝试仅上下文扫描作为补充

目标：

- 防止偶发漏监听
- 防止某些时刻存在落盘延迟
- 防止大块工具输出把最近额度事件挤出固定尾部读取窗口
- 防止完整快照有 token 额度但缺少上下文时丢失上下文

### 8.6 重置检测

- 每次生成展示状态时检查 `resets_at` 是否已过
- 若已过，将 `used_percent` 视为 0（100% 剩余）
- 使用 `window_minutes` 计算下一个重置窗口时间，而非显示 “0m”
- 该机制作为 OAuth 不可用时的降级保护

### 8.7 上下文额度更新

- `Ctx` 数据来源于当前会话 `token_count.info.last_token_usage.input_tokens`
- 对话进行中，新的 `token_count` 追加后立即更新
- 用户切换对话 tab 时，`CodexSessionMonitor` 检测到后立即扫描新会话的上下文快照
- 切换会话时先清空旧上下文，避免显示上一段对话的 `Ctx` 额度
- 焦点切换（Codex 失去/获得前台）不清除上下文，保留已加载数据

## 9. 异常与降级策略

### 9.1 找不到当前会话

处理：

- Touch Bar 进入 `waiting` 状态
- 进度条显示浅灰底条，文本显示 `--`
- 不弹窗，不提示，不打断使用

### 9.2 尚未出现额度事件

处理：

- 进度条显示浅灰底条
- 倒计时显示 `--`

状态定义：

- `waiting`

### 9.3 读到半行 JSON 或无效行

处理：

- 跳过本次无效行
- 等待后续完整追加
- 不清空已显示的上一次有效状态

### 9.4 Codex 切换会话

处理：

- 解除旧文件监听
- 清空旧会话上下文额度
- 切换到新会话 `rollout` 文件
- 分块回扫读取最近一条有效额度快照
- 若新会话暂时没有上下文数据，则 `Ctx` 显示灰色 `[--]`，但全局 token 额度可继续保留或由日志快照补齐

### 9.5 Codex 不在前台

处理：

- 隐藏 Touch Bar 内容
- 保留轻量状态缓存
- 暂停高频刷新，仅保留必要低成本状态管理

### 9.6 Codex 升级导致字段变化

处理：

- 进入 `unavailable` 状态
- 进度条全灰
- 文本显示 `Unavailable`
- 不显示错误弹窗

## 10. 性能目标

该工具为个人无感辅助工具，性能目标如下：

- 常驻空闲状态下 CPU 占用接近 0
- 文件变更时仅做增量解析，不做全量扫描
- 非 Codex 前台时不进行高频渲染
- Touch Bar 更新应避免闪烁和布局抖动

## 11. UI 规格

### 11.1 布局

- 单行横向布局
- 顺序固定为：`5H`、`Week`、倒计时、白色竖线、`Ctx`
- 文本尽量短，避免占满 Touch Bar
- 白色竖线用于把全局 token 额度与当前会话上下文额度明确分隔

### 11.2 尺寸原则

- 进度条保持短小
- 每条 10 格
- 方块间距紧凑，但可辨识
- 圆角偏小，避免显得臃肿
- `Ctx` 使用与 token 额度完全一致的进度条尺寸和样式

### 11.3 文本原则

- `5H` 保持短标签
- `Week` 使用完整单词，不缩写为 `W`
- `Ctx` 使用短标签，避免挤占 Touch Bar 宽度
- 倒计时使用紧凑格式，不加入冗余说明文字

## 12. 风险

### 12.1 内部格式风险

该方案依赖 Codex 本地内部落盘格式，而非公开稳定 API。

风险表现：

- 文件路径可能变化
- 事件结构可能变化
- 字段名可能变化
- 将来某版本可能不再落盘相同额度事件

### 12.2 OAuth API 风险

- `/wham/usage` 端点为非公开 API，可能在未通知的情况下变更
- OAuth token 可能过期需要刷新
- API 不可用时降级为本地文件 + 重置检测

### 12.3 CSV/日志解析风险

- `thread/resume` 事件格式依赖日志结构化字段，格式可能随 Codex 版本变化
- 正则提取 `thread_id` 依赖固定模式

### 12.4 风险结论

由于该工具仅供个人使用，且目标是快速获得轻量实用价值，因此上述风险可以接受。

## 13. 开发建议

建议按以下顺序开发：

1. 先验证会话定位与额度事件解析
2. 实现 `QuotaFileSnapshotReader`，保证启动和轮询可恢复最近快照
3. 实现 `QuotaViewModel`，统一 token 额度与上下文额度的展示状态
4. 完成自定义格子进度条渲染，并复用于 `5H`、`Week`、`Ctx`
5. 接入 Touch Bar 控制器，完成白色竖线分隔布局
6. 最后补前台切换、会话切换、兜底刷新和降级逻辑

## 14. 验收标准

满足以下条件即视为设计目标达成：

- 在 Codex 前台时，Touch Bar 可显示 `5H`、`Week`、倒计时
- Touch Bar 右侧可显示当前会话 `Ctx` 上下文剩余额度
- `5H/Week` 与 `Ctx` 之间有白色竖线分隔
- 进度条显示的是剩余额度而非已用额度
- 颜色规则按剩余额度正确切换
- `85%` 等非整格比例可平滑显示，不出现跳格
- 额度事件写入后，Touch Bar 能在短时间内同步更新
- 应用重启后，即使最近 `token_count` 不在固定尾部窗口内，也能恢复最近有效快照
- 切换不同对话时，`Ctx` 上下文额度随当前对话切换，不沿用旧会话上下文
- 切出 Codex 后 Touch Bar 内容隐藏
- 找不到数据或字段异常时不会报错打扰用户

## 15. 结论

本方案采用 `Swift + AppKit` 开发独立常驻 agent，通过监听 Codex 本地会话文件中的额度事件，在 Touch Bar 上以 10 格连续覆盖的小圆角方块进度条显示 `5H`、`Week` 与当前会话 `Ctx` 剩余额度，并以相对倒计时显示 token 额度重置时间。

该方案不追求公共产品级稳定 API，而是以个人使用为前提，在当前环境下以最轻、最稳、最无感的方式交付目标能力。启动恢复和低频重读必须使用分块回扫读取，避免大块日志内容导致 Touch Bar 在重启后长时间停留在全灰等待状态。
