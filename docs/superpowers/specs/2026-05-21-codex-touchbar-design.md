# Codex Touch Bar 额度显示小工具设计文档

日期：2026-05-21

## 1. 目标

开发一个仅供个人使用的 macOS 常驻小工具，在使用 Codex Desktop 时，于 Touch Bar 中动态显示：

- `5H` 剩余额度进度条
- `Week` 剩余额度进度条
- 两个额度窗口对应的相对重置倒计时

该工具应满足以下约束：

- 无感运行，不弹出主窗口
- 不显示 Dock 图标
- 仅在 Codex 处于前台时显示 Touch Bar 内容
- 以 Codex 本地会话落盘数据为唯一数据源
- 优先保证轻量、稳定、低打扰，而非产品化通用性

## 2. 范围

### 2.1 本期包含

- 读取 Codex 本地 `rollout-*.jsonl` 会话文件
- 解析额度相关事件
- 在 Touch Bar 中渲染两条剩余额度进度条
- 显示 5 小时窗口和周窗口的相对重置倒计时
- 在 Codex 前台时显示，在切出 Codex 时隐藏
- 基础异常降级显示

### 2.2 本期不包含

- 面向他人的安装器或分发能力
- 通用设置面板
- 历史统计、趋势图、通知中心
- 多平台支持
- 对外 API
- 依赖云端或官方接口取数

## 3. 已确认的数据来源

工具将直接读取 Codex 本地会话文件中的额度快照事件。

已确认可从本地 `rollout-*.jsonl` 中获取以下字段：

- `rate_limits.primary.used_percent`
- `rate_limits.primary.window_minutes`
- `rate_limits.primary.resets_at`
- `rate_limits.secondary.used_percent`
- `rate_limits.secondary.window_minutes`
- `rate_limits.secondary.resets_at`

当前观察到的语义为：

- `primary.window_minutes = 300`，对应 5 小时额度窗口
- `secondary.window_minutes = 10080`，对应 7 天额度窗口

因此本工具不自行估算额度窗口，而是直接消费 Codex 已落盘的额度口径。

## 4. 核心交互与显示规则

### 4.1 Touch Bar 内容

Touch Bar 仅显示单行内容，包含三块：

1. `5H` 标签 + 10 格剩余额度条
2. `Week` 标签 + 10 格剩余额度条
3. 相对倒计时文本，例如 `2h 12m · 6d 7h`

### 4.2 进度条语义

- 进度条显示的是`剩余额度`
- 计算方式：`remainingPercent = 100 - usedPercent`
- 每条进度条按 10 格视觉切分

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

## 5.1 技术栈

采用：

- `Swift`
- `AppKit`
- `NSApplication`
- `NSCustomTouchBarItem`
- `DispatchSourceFileSystemObject` 或等效文件监听能力

不采用：

- `SwiftUI` 作为主 UI 层
- `Electron`
- 任何云端依赖

选择原因：

- 原生 Touch Bar 支持最直接
- 进程体积最小
- 后台常驻最轻
- 前台应用切换和 Touch Bar 生命周期控制最稳定

## 5.2 运行形态

工具以 macOS 后台 agent 形态运行：

- 无主窗口
- 无 Dock 图标
- 可在登录后自动启动
- 常驻后台，但仅在 Codex 为前台应用时展示 Touch Bar

## 6. 模块划分

建议拆分为以下 5 个模块。

### 6.1 `CodexAppMonitor`

职责：

- 监听前台应用切换
- 判断当前前台是否为 Codex Desktop
- 进入 Codex 前台时触发会话发现与 Touch Bar 挂载
- 离开 Codex 前台时隐藏 Touch Bar 内容

输出：

- `isCodexActive`

### 6.2 `CodexSessionLocator`

职责：

- 在 `~/.codex/state_5.sqlite` 与 `~/.codex/sessions/` 中定位当前活跃线程
- 找到活跃线程对应的 `rollout_path`
- 在线程切换时提供新的监听目标

建议策略：

- 优先根据 `state_5.sqlite` 中最近更新的线程定位当前活跃会话
- 再映射到对应 `rollout-*.jsonl`
- 若定位失败则返回空状态，不做侵入式提示

输出：

- `currentRolloutFilePath`
- `currentThreadId`

### 6.3 `QuotaStreamReader`

职责：

- 监听当前 `rollout-*.jsonl` 的追加写入
- 从新追加内容中提取最新的 `token_count` 事件
- 解析额度窗口信息并输出标准化数据

标准化输出建议：

```text
QuotaSnapshot
- primaryUsedPercent: Double
- primaryResetAt: Date
- secondaryUsedPercent: Double
- secondaryResetAt: Date
- capturedAt: Date
```

### 6.4 `QuotaViewModel`

职责：

- 将原始额度快照转换为展示数据
- 生成剩余百分比
- 生成颜色状态
- 生成 10 格连续覆盖比例
- 生成相对倒计时文本

建议输出结构：

```text
QuotaDisplayState
- primaryRemainingPercent: Double
- secondaryRemainingPercent: Double
- primaryColor: QuotaColor
- secondaryColor: QuotaColor
- primaryCountdownText: String
- secondaryCountdownText: String
- combinedCountdownText: String
- lastUpdatedAt: Date
- availability: available | unavailable | waiting
```

### 6.5 `TouchBarController`

职责：

- 构造并管理 Touch Bar 内容
- 渲染 `5H`、`Week`、倒计时三部分
- 响应展示状态更新
- 在 Codex 前台时显示，在非前台时隐藏

## 7. 数据流

完整数据流如下：

1. `CodexAppMonitor` 发现 Codex 进入前台
2. `CodexSessionLocator` 定位当前活跃会话及其 `rollout` 文件
3. `QuotaStreamReader` 开始监听该文件追加内容
4. 文件出现新的 `token_count` 事件
5. `QuotaStreamReader` 解析并生成 `QuotaSnapshot`
6. `QuotaViewModel` 将快照转为 `QuotaDisplayState`
7. `TouchBarController` 更新 Touch Bar 显示
8. 如果前台线程切换，则重新定位会话并重建监听
9. 如果 Codex 失去前台焦点，则隐藏 Touch Bar

## 8. 刷新机制

采用“事件驱动 + 低频心跳兜底”的刷新策略。

### 8.1 主刷新路径

- 监听 `rollout-*.jsonl` 文件追加
- 只要出现新的有效 `token_count` 事件，立即刷新进度条和倒计时基准数据

目标：

- 尽可能接近实时
- 避免高频全文件轮询

### 8.2 倒计时刷新

- 固定每 `30 秒` 刷新一次倒计时文本
- 仅重算文本，不重新解析整份文件

目标：

- 保持倒计时自然走动
- 控制 CPU 占用

### 8.3 兜底重读

- 若 Codex 仍在前台，且连续 `2 分钟` 未收到有效文件事件，则主动重读当前会话文件尾部

目标：

- 防止偶发漏监听
- 防止某些时刻存在落盘延迟

## 9. 异常与降级策略

### 9.1 找不到当前会话

处理：

- 隐藏 Touch Bar 内容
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
- 切换到新会话 `rollout` 文件
- 从文件尾部读取最近一条有效额度快照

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
- 顺序固定为：`5H`、`Week`、倒计时
- 文本尽量短，避免占满 Touch Bar

### 11.2 尺寸原则

- 进度条保持短小
- 每条 10 格
- 方块间距紧凑，但可辨识
- 圆角偏小，避免显得臃肿

### 11.3 文本原则

- `5H` 保持短标签
- `Week` 使用完整单词，不缩写为 `W`
- 倒计时使用紧凑格式，不加入冗余说明文字

## 12. 风险

### 12.1 最大风险

该方案依赖 Codex 本地内部落盘格式，而非公开稳定 API。

风险表现：

- 文件路径可能变化
- 事件结构可能变化
- 字段名可能变化
- 将来某版本可能不再落盘相同额度事件

### 12.2 风险结论

由于该工具仅供个人使用，且目标是快速获得轻量实用价值，因此该风险可以接受。

## 13. 开发建议

建议按以下顺序开发：

1. 先验证会话定位与额度事件解析
2. 再实现 `QuotaViewModel`
3. 然后完成自定义格子进度条渲染
4. 再接入 Touch Bar 控制器
5. 最后补前台切换、兜底刷新和降级逻辑

## 14. 验收标准

满足以下条件即视为设计目标达成：

- 在 Codex 前台时，Touch Bar 可显示 `5H`、`Week`、倒计时
- 进度条显示的是剩余额度而非已用额度
- 颜色规则按剩余额度正确切换
- `85%` 等非整格比例可平滑显示，不出现跳格
- 额度事件写入后，Touch Bar 能在短时间内同步更新
- 切出 Codex 后 Touch Bar 内容隐藏
- 找不到数据或字段异常时不会报错打扰用户

## 15. 结论

本方案采用 `Swift + AppKit` 开发独立常驻 agent，通过监听 Codex 本地会话文件中的额度事件，在 Touch Bar 上以 10 格连续覆盖的小圆角方块进度条显示 `5H` 与 `Week` 剩余额度，并以相对倒计时显示重置时间。

该方案不追求公共产品级稳定 API，而是以个人使用为前提，在当前环境下以最轻、最稳、最无感的方式交付目标能力。
