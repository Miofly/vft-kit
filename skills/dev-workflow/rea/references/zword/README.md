# Zword：原生反编译引擎（独立工具链）

把 [sai2fast/zword](https://github.com/sai2fast/zword) 作为**第三条独立工具链**接入 `rea` 入口，与 REA、Craft Anything 并列。不替换两者，不另注册 skill，不自动安装二进制或注册 MCP。

## 来源与收录范围

- 固定提交：`a83dfd13db6481f69c0da2ee870b9228f9350122`（main，2026-12-09），收录日期 2026-12-10。
- `upstream/` 只收录原样 README（15,288 字节），SHA-256 见 `SHA256SUMS`。这是参考快照，不是可执行引擎；README 内未收录的相对链接回固定提交的上游查看。
- 上游声明 Apache-2.0，1.7k stars，仅 6 commits，2026 年项目；性能数字、格式覆盖与"已独立复现"等均为**上游自述**，本机未复现，不写成实测。
- 本机状态（2026-12-10）：已从源码编译安装 `zword` / `zword-mcp` v0.2.0（commit `a83dfd13`）到 `~/.cargo/bin`，`zword --version` 与对 thin arm64 Mach-O 的 `find-function` / `decompile --text` 均已实测通过。预编译包路线未走通：GitHub release 资产 CDN（`release-assets.githubusercontent.com`）经代理与直连都握手超时，改走源码。

## 何时用 Zword

| 问题 | 路线 |
| --- | --- |
| 原生 ELF / PE / Mach-O 要**整包快速反编译成 C 伪代码**，追调用者、字符串引用、二进制 diff | 进 Zword；有 MCP 就用 `zword-mcp`，否则 CLI |
| Apple IPSW / kernelcache / dyld shared cache、ObjC/Swift 元数据、C++ vtable、Go runtime 表 | 进 Zword；其上游对该覆盖有专门声明 |
| 固件 / 主机二进制 / 恶意样本初筛，需要秒级全函数扫描和分页回答 | 进 Zword |
| 已发布 JS / Electron / asar、APK 类方法、HAR/SAZ、网页行为 | 用 REA / Craft 原路由，不换 Zword |
| 仅问 Go/Rust 嵌入构建元数据、SQLite、core dump、离线 PE 资源 | 用 REA 专用工具，不用 Zword 重做 |

## 独立性与对账

Zword 的 store、分析缓存、工具名和证据与 REA / Craft **不通用**。报告用 `Zword:<地址/函数>` 标注来源，附目标 SHA-256、架构、版本和函数地址。三工具共用反编译器时注明依赖，不算独立裁决。

1. **固定同一输入**：记录 SHA-256、架构、版本、授权范围；多组件先核对入口与后台组件。
2. **独立取证**：Zword 给伪代码、调用者、字符串引用、diff；REA/Craft 按各自分支取证。格式识别不算行为结论。同一函数地址/符号落点一致才进入下一步，否则先对齐映射。
3. **按结论对账**：`结论 | SHA-256/地址 | Zword | REA | Craft | 一致/冲突/未知`。冲突同 [双工具交叉核验](../craft-anything/README.md#双工具交叉核验) 的裁决顺序；缺引擎不绕过权限，不宣称完成。
4. **区分交付物**：原始源码、恢复的伪代码、重建代码分别标注；伪代码注明丢失符号/类型和推断。

## 接入与命令

加载本 skill 不注册 MCP、不装引擎。先核实本机实际入口，不要把 README 命令当已就绪：

```bash
command -v zword || echo 'no zword'
command -v zword-mcp || echo 'no zword-mcp'

# 有二进制后；setup 会改 MCP 客户端配置，先 --print 预览
zword-mcp --help
zword-mcp setup --print

# 手动注册（路径由调用者给绝对路径）
# claude mcp add zword -- /abs/path/zword-mcp --store /abs/path/zword-store --import-root /abs/path/samples

# CLI 常用；分析缓存放 ./ .zword 或 --store，落在任务临时目录
zword find-function ./app parse_header
zword callers ./app parse_header
zword decompile ./app parse_header --text
zword find-string ./app 'usage:'
zword sweep-export ./app --output app.tsv
```

MCP 工具示例（完整表以实时 schema 为准）：`find_function` / `function_at` / `decompile` / `callers` / `caller_args` / `find_string` / `metadata` / `list_classes` / `read_class` / `diff_binaries` / `search_bytes` / `search_instructions` / `search_constants` / `emulate_function` / `load_debug_info` / `define_types` / `apply_type` / `apply_signatures` / `annotate` / `debug_open` / `debug_breakpoint` / `debug_run`。答案默认带 `status`、`inferred` 和 `next_call` 分页；`detail:"full"` 取完整 provenance。

不自动执行 `zword-mcp setup`、不自动下载预编译包、不把二进制或 store 写进 skill 目录。证据和导出放任务临时目录；目标执行、调试器断点、网络访问按宿主授权边界另行确认。

### 本机安装记录（2026-12-10）

上游要求 Rust 1.98+，本机原为 1.97.1。官方源 `static.rust-lang.org` 与 crates.io 经代理/直连均握手失败或 30 秒零字节，改用国内镜像，全程不动全局配置：

```bash
export RUSTUP_DIST_SERVER=https://rsproxy.cn RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup
unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
rustup toolchain install 1.98.0 --profile minimal
rustup component add rust-std --toolchain 1.98.0   # 装完 rustc 仍缺 std，链接会找不到 libstd-*.rlib
export ZWORD_WORK=/Users/wfly/Documents/code/wfly/bolierplate/other/temp/tools
mkdir -p "$ZWORD_WORK/cargo-home"
cat > "$ZWORD_WORK/cargo-home/config.toml" <<'EOF'
[source.crates-io]
replace-with = 'rsproxy-sparse'
[source.rsproxy-sparse]
registry = 'sparse+https://rsproxy.cn/index/'
EOF
export CARGO_HOME="$ZWORD_WORK/cargo-home"
git clone --depth 1 https://github.com/sai2fast/zword.git "$ZWORD_WORK/zword-src"  # git 走 HTTPS_PROXY=http://127.0.0.1:7890
cd "$ZWORD_WORK/zword-src" && cargo +1.98.0 install --locked --path . --bin zword --bin zword-mcp
# 两个二进制在 $CARGO_HOME 对应的 bin（--root 可指定），拷到 ~/.cargo/bin 即可
```

版本核对：`zword --version` 应含 `commit a83dfd13`。

### 实测坑

1. **store 目录必须私有（0700）**：否则报 `store root is not private to this user`；先 `mkdir -p <store> && chmod 700 <store>`。
2. **universal Mach-O 不能直接分析**：`find-function` 报 `A universal Mach-O has no single image to analyze`。CLI 无 import 命令，先在 MCP 里 `import_artifact` 拿 binary_id（= 文件 SHA-256），再 `zword macho-slice-select <binary_id> <index>`；macOS 系统二进制（如 `/bin/ls`）都是 universal。thin Mach-O / ELF / PE 可直接传路径。
3. **MCP 未注册**：`zword-mcp setup` 会改客户端配置，若要注册先 `--print` 预览；当前只装了二进制，未注册 MCP。

## 已核实与未核实

- 2026-12-10：上游 README 原样快照、固定提交和 SHA-256 已核对。本机从源码编译安装 v0.2.0（`a83dfd13`），`zword --version`、`zword-mcp --version`、`inspect /bin/ls`、对 thin arm64 Mach-O（`tests/fixtures/macho_catch/lld-arm64-catch`）的 `find-function _main` 与 `decompile _main --text`（产出 C 伪代码）均实测通过。
- README 的速度、正确率、全部格式覆盖是上游声明，未做本机验收；本机只验证了一个 thin arm64 Mach-O 的端到端反编译，不代表所有格式可用。
- 更新时重新固定提交，保持 `upstream/README.md` 原样，同步 `SHA256SUMS`、本索引和主 skill 路由；运行 `scripts/verify-reference-snapshots.py --skill-dir "$REA_SKILL_DIR"` 与 skill-creator 的 `quick_validate.py`。
