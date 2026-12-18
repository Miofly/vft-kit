---
name: freefall
description: "Freefall（开源 OpenAI Skydive 替代）命令行集成：freefall serve 本地 brain + freefall-client 无头客户端，用 Background 模式通过 Accessibility 操作目标 app（不移动指针、只截目标 app）；含安装、配置、四模式、安全确认与排障。用户提到 Freefall、freefall-bg、freefall-client、Background 模式桌面代理，或要安装、配置、排查、运行这个屏幕代理时使用。"
---

# Freefall CLI（屏幕 + 文字任务的桌面 agent）

让模型看屏幕、生成 `click / type / press / drag / scroll / open` 等命令，本地客户端执行。语音是可选的；命令行走文字任务。价值在编排：连续截屏 + 逐行执行 + 安全门 + 多 provider + MCP 入口；模型自己挑（当前 `~/.config/freefall/config.toml`）。

## 架构

- **brain**：`freefall serve`，WebSocket `ws://127.0.0.1:8765/v1/session`，持有 planner、decider、安全门、任务列表；provider key 从环境变量读。
- **client**：Swift 菜单栏 app 或无头二进制 `freefall-client`。负责截屏、读 Accessibility 元素表、注入输入。Background 模式必须有 client 连接并绑定 `--target-app`。
- **MCP**：`freefall mcp`（stdio）或 `freefall mcp --http 127.0.0.1:8766` + `FREEFALL_MCP_TOKEN`；它经 brain 控制 socket 工作。没有 client 连接时只自己截屏干跑（dry-run）。

## 安装（macOS 14+，Apple silicon）

```sh
export FREEFALL_ROOT="$HOME/tools/freefall"
git clone https://github.com/walidboulanouar/freefall "$FREEFALL_ROOT"
sh "$FREEFALL_ROOT/scripts/install.sh" --brain     # .venv（Python 3.11+，优先 3.12/3.13）
swift build --package-path "$FREEFALL_ROOT/app" -c release --product freefall-client
mkdir -p "$FREEFALL_ROOT/app/build"
cp "$(swift build --package-path "$FREEFALL_ROOT/app" -c release --show-bin-path)/freefall-client" "$FREEFALL_ROOT/app/build/"
```

权限归运行 client 的进程（通常是启动它的终端 app）：Screen Recording、Accessibility、Input Monitoring；语音才需要 Microphone。`freefall-client doctor` 逐项打印 `ok` / `MISS`；授权后重启终端。

## 配置与 key

`~/.config/freefall/config.toml`：

```toml
provider = "gemini:gemini-3.1-flash-lite"
decider = "structured:gemini:gemini-3.1-flash-lite"
```

- `provider` 必须能看图（帧）。spec 形式：`openai:`、`anthropic:`、`gemini:`、`openrouter:`、`deepseek:`、`ollama:`、`lmstudio:`、`vllm:`、`openai-compatible:`、`chatgpt:`。
- `decider`：`structured:<provider spec>`（可同模型或更便宜模型）或 `local`（离线启发式）。
- key 只从环境变量读：`GEMINI_API_KEY`、`OPENAI_API_KEY`、`ANTHROPIC_API_KEY`、`OPENROUTER_API_KEY`、`DEEPSEEK_API_KEY` 等；不要写进 `config.toml`。`freefall doctor` 只打印 key 变量名是否找到，不打印值。
- `freefall doctor` 能检查权限、key、provider ping（`--ping`，会产生少量费用）；`freefall run --dry-run --text "..."` 可先看规划。

## 命令

```sh
freefall serve                      # brain：ws://127.0.0.1:8765
freefall run --dry-run --text "..." # 终端内干跑
freefall run --live --text "..."    # 终端内真注入（Quartz 真键鼠，等同 Drive）
freefall mcp                        # stdio MCP
freefall-client connect --brain ws://127.0.0.1:8765 --mode background \
  --target-app Safari --capture app --fps 2 --text "打开第一个结果" --once 60
freefall-client doctor              # 权限与显示器
freefall-client ax --app Safari --depth 4
freefall-client elements --app Safari
freefall-client read --app Safari --id IDENT
```

## Background 模式一键跑：`scripts/freefall-bg`

```sh
sh "$VFT_PLUGIN_ROOT/skills/web-automation/freefall/scripts/freefall-bg" [-y|--confirm] <target-app> "<task>" [timeout-seconds]
```

- 自动检查端口；brain 未运行则 `nohup <cli> serve --port <port>` 后台起，日志 `~/Library/Logs/Freefall/serve.log`。
- client 以 `--mode background --target-app <app> --capture app --fps 2` 连接，等任务 `done` / `stopped` 或超时，打印日志；任务 `done` 退出 0。
- 环境变量：`FREEFALL_CLI`（默认 `freefall`）、`FREEFALL_CLIENT`（默认 `freefall-client`）、`FREEFALL_PORT`（默认 `8765`）、`FREEFALL_BRAIN_LOG`。
- `-y` / `--confirm` = 给 client 传 `--confirm yes`，本会话自动批准全部确认请求。默认不带，确认会被拒。

## 四模式

| 模式 | 行为 | 指针 | 用户动鼠标/键盘 |
|---|---|---|---|
| `dry-run` | 只规划、显示目标，不注入 | 不动 | 打断当前命令 |
| `background` | Accessibility 按压/聚焦/插入文本；AX 不可用时只向目标 app 定向发事件 | 不动 | 不打断（可继续操作别的 app）；Esc×2 全停 |
| `drive` | 真实鼠标键盘（Quartz CGEvent） | 移动 | 接管并打断 |
| `guide` | 只画圈/箭头/标签讲解，绝不点击 | 不动 | 不打断 |

CLI `freefall run --live` 是终端内真键鼠注入，不是 Background；要 Background 必须 brain + client（或 MCP 驱动已连接的 client）。

**Background 不保证目标 app 永不到前台**（2026-12-17 微信实测）：日志 `via=ax-focus` 是 AX 给目标元素设焦点，窗口变 key 后系统会激活该 app；`via=pid-events`（`--no-ax` 点击）实测 `frontmost` 与指针都不变，才是真后台。`--capture app` 还要求目标窗口在屏，最小化/换 Space 后 `capture_start: Show the shared app's window`，此时别用 `open -a`（或 `NSRunningApplication.activate`）去「解决」——那本身就是抢前台。

## 安全门与确认授权

- 每个命令过安全门：`allow` / `confirm` / `deny`。发送消息、删除、付款、填凭据、带换行输入、关窗关 app 快捷键会触发确认；硬 `deny` 规则（如 `sudo`）任何情况下都拦。
- **无界面 client 的确认策略**（`ClientSession.swift` `confirm()`）：没有 overlay 时 `autoConfirm ?? false`。
  - 不传 `--confirm`：确认全部**拒绝**（日志 `confirmation denied by --confirm policy`）。
  - `--confirm yes`：确认全部**批准**（日志 `approved by --confirm policy`），整会话生效，含删除/付款/凭据/关窗快捷键，不只发送。
  - `--confirm no`：显式拒绝。没有「只放开发送」的细粒度开关。
- `--confirmations off` 不能关掉 brain 的确认：brain 只允许自己启动的 owner app 关闭，非 owner client 只能要求更严格。
- 是否触发确认由规则/风险模型决定，不是所有发送都必然询问；确认机制不能替代任务级授权——把 `--confirm yes` 当作「用户已明确授权该次外部副作用」时才传。

## 隐私与范围

- 有 `--target-app` 时 `--capture` 默认 `app`（Private 模式）：只采集该 app 窗口帧、元素表和前台信息，其他窗口涂黑；`--capture screen` 才发整屏。
- 帧、任务文本、AX 文本发给 `provider`；密码框值永不读取；无 telemetry。
- 目标 app 的窗口需在当前桌面/空间可见；app 名用系统显示名（本地化名字可用 `freefall-client ax --app NAME` 先确认）。

## 排障

- `MISS` 权限：去 系统设置 → 隐私与安全性 给终端 app 授权后重启终端；TCC 归属运行终端的进程，不是二进制本身。
- `capture unavailable` / 无帧：目标窗口被最小化或不在当前桌面；换 `--capture screen` 验证是否 app 绑定问题；检查显示器与缩放。
- `brain did not start`：看 `~/Library/Logs/Freefall/serve.log`（key 未设、端口占用、provider 配置错误）。
- `confirmation denied by --confirm policy`：需要 `--confirm yes`（先确认已获授权）。
- 任务失败/超时：看 client 日志的 `task ... stopped` 与 `error`/`safety` 行；brain 侧确认 `freefall serve --port` 与 client `--brain` 端口一致。
- 构建：`swift build` 不在 app 目录时加 `--package-path <root>/app`；需要 Swift 6 / Command Line Tools。
- 目标 app 被拉到前台：先看 client 日志每步 `via=`。`ax-focus`/`ax-press` 来自 AX 聚焦，改 `--no-ax` 走 pid-events；`open -a`、`open -g -a`、`NSRunningApplication.activate` 是调用方自己拉的，别当前置；窗口必须可见时用 `--capture screen` 或让它常驻一个 Space。
- 验收要用可观察结果回读（`freefall-client read`、`ax` 或页面状态），不能只看 `cmd ... ok`。
