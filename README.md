# TouchBarCodex

个人用 macOS 常驻小工具：在 Codex Desktop 处于前台时，把 Codex 本地额度快照显示到 Touch Bar。

## 运行

从任何目录运行：

```sh
/Users/Boen/TouchBarCodex/bin/touchbarcodex
```

这个命令会先构建 SwiftPM 目标，然后把 App 进程放到后台运行，终端会返回提示符。

停止后台进程：

```sh
/Users/Boen/TouchBarCodex/bin/touchbarcodex-stop
```

或者直接用 SwiftPM 的 `--package-path`：

```sh
CLANG_MODULE_CACHE_PATH=/Users/Boen/TouchBarCodex/.build/clang-module-cache swift run --package-path /Users/Boen/TouchBarCodex --disable-sandbox TouchBarCodex
```

注意：直接使用 `swift run` 会让 App 在当前终端前台常驻，终端不会返回提示符。日常使用请优先运行 `bin/touchbarcodex`。

## 测试

```sh
swift test --disable-sandbox
```

如果 SwiftPM 在受限环境里无法写入默认缓存目录，可以额外指定模块缓存目录：

```sh
CLANG_MODULE_CACHE_PATH=.build/clang-module-cache swift test --disable-sandbox
```

## 行为

- 读取 `~/.codex/state_5.sqlite` 定位最近活跃会话。
- 监听该会话对应的 `rollout-*.jsonl`。
- 解析 `token_count` 事件中的 `rate_limits.primary` 和 `rate_limits.secondary`。
- 将 `used_percent` 转为剩余额度百分比。
- 使用 `5H` 和 `Week` 两条 10 格连续覆盖进度条显示剩余额度。
- 每 30 秒刷新倒计时，每 2 分钟做一次兜底重读。
