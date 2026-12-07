#!/usr/bin/env bash
# Offline test of the vft-kit micro-patch on the pinned claude-model-router-hook source:
# patch applies cleanly; upstream's own suites (tests/test-hook.sh, unittest) still pass;
# Chinese mechanical work routes to haiku, reasoning stays opus; named agents with a pinned
# model are left alone, other named agents are only ever downgraded to haiku; the
# prompt-blocking UserPromptSubmit hook is gone; SessionStart injects nothing when
# healthy (rules live in global CLAUDE.md) and only reports missing router variants.
# Needs the source cache from install-model-router.sh; prints SKIP when it is missing.
set -euo pipefail
# Isolation: host model env vars (e.g. ANTHROPIC_MODEL when running inside a cc instance)
# override the fixture HOME's settings.json inside the router's current_model_effort(),
# so every routing assertion fails for the wrong reason. Keep the test hermetic.
unset ANTHROPIC_MODEL ANTHROPIC_SMALL_FAST_MODEL CLAUDE_MODEL_ROUTER_CHILD
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${MODEL_ROUTER_DIR:-$HOME/.cache/vft-kit/claude-model-router-hook}"
REV="$(sed -n 's/^REV="\(.*\)"$/\1/p' "$DIR/install-model-router.sh")"
[ -d "$SRC/.git" ] || { echo 'SKIP: router source not cached (run install-model-router.sh)'; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
git -C "$SRC" archive "$REV" | tar -x -C "$tmp"
git -C "$tmp" init -q && git -C "$tmp" apply "$DIR/../patches/claude-model-router-hook.patch"
H="$tmp/plugins/claude-model-router-hook/hooks"
! grep -q UserPromptSubmit "$H/hooks.json"
grep -q 'hooks/session_brief.py' "$H/hooks.json" && ! grep -q 'hooks/session_init.py' "$H/hooks.json"
# variant agents (router:haiku ...) show up in every session's agent list: one short line each, still generated.
[ "$(grep -h '^description:' "$tmp"/plugins/claude-model-router-hook/agents/*.md | sort -u)" = 'description: Router-internal; do not use.' ]
( cd "$tmp" && python3 scripts/generate_variants.py --check >/dev/null )
mkdir -p "$tmp/home/.claude"; cp "$DIR/../config/model-router.json" "$tmp/home/.claude/model-router.json"
# healthy config: SessionStart injects nothing (rules live in global CLAUDE.md);
# a broken config still reports the missing routed variants in one short line.
out="$(echo '{"cwd":"/x"}' | HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" python3 "$H/session_brief.py")"
[ -z "$out" ]
rm -f "$tmp/plugins/claude-model-router-hook/agents/haiku.md"
out="$(echo '{"cwd":"/x"}' | HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" python3 "$H/session_brief.py" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])')"
[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && [ "${#out}" -lt 200 ]
printf '%s' "$out" | grep -q '缺少路由变体' && ! printf '%s' "$out" | grep -Eq 'Model Tier|MANDATORY'
( cd "$tmp" && python3 scripts/generate_variants.py >/dev/null )   # restore haiku.md for the upstream suites
python3 - "$H" "$DIR/../config/model-router.json" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from router import taxonomy, config, policy
cfg = config.load_config(global_path=sys.argv[2])
def route(t):
    k, _ = taxonomy.classify_heuristic(t, cfg)
    return k and policy.apply_gates(t, policy.target_for_class(k, cfg), cfg).model
cases = {
    "下载 3 个 LoRA 到 Kaggle 并校验 sha256，列出大小": "haiku",
    "清理 other/temp 下的旧截图": "haiku",
    "评审执行者报告并写结论": "opus",
    "排查 kernel 报错根因": "opus",
    "实现 VideoTaskService 的重试逻辑": "opus",
}
bad = {t: (route(t), want) for t, want in cases.items() if route(t) != want}
assert not bad, bad
assert all(v["target"]["model"] in ("haiku", "opus") for v in cfg["classes"].values()), "only haiku/opus targets"
assert cfg["classifier"]["cli_fallback"] is False
PY
bash "$tmp/tests/test-hook.sh" >/dev/null
( cd "$tmp" && python3 -m unittest discover -s tests -q )
pre(){ printf '%s' "{\"tool_input\":{\"subagent_type\":\"$1\",\"prompt\":\"$2\"},\"cwd\":\"/x\"}" | HOME="$tmp/home" python3 "$H/pre_tool_use.py"; }
mkdir -p "$tmp/home/.claude/agents"
sed -i.bak 's/"advisory"/"on"/' "$tmp/home/.claude/model-router.json"
printf -- '---\nname: carrier\nmodel: haiku\n---\n' > "$tmp/home/.claude/agents/carrier.md"
[ -z "$(pre carrier '下载 LoRA 并校验 sha256')" ]          # pinned model: untouched
[ -z "$(pre fork '下载 LoRA 并校验 sha256')" ]             # fork: untouched
[ -z "$(pre custom '评审执行者报告并写结论')" ]            # named + reasoning: never upgraded
pre custom '下载 LoRA 并校验 sha256，列出大小' | grep -q '"model": "haiku"'   # named + mechanical: downgraded
pre general-purpose '清理 other/temp 下的旧截图' | grep -q '"model": "haiku"'
CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" pre general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "router:haiku"'
# backend tag: the subagent model env picks the tagged variant, so the panel shows the backend that really runs it.
[ -z "$(find "$tmp/plugins/claude-model-router-hook/agents" -name 'xf*.md' -print)" ]
for alias in xf router:xf router:xf-haiku ccmax:xf; do
  pre "$alias" '清理 other/temp 下的旧截图' | grep -q '"permissionDecision": "deny"'
done
CLAUDE_CODE_SUBAGENT_MODEL='xf-spark-x2.6[1m]' pre general-purpose '清理 other/temp 下的旧截图' | grep -q '"permissionDecision": "deny"'
printf '%s\n' '{"tool_input":{"model":"ccmax:xf","prompt":"清理旧截图"}}' | HOME="$tmp/home" python3 "$H/pre_tool_use.py" | grep -q '"permissionDecision": "deny"'
mkdir -p "$tmp/home/.claude-other" "$tmp/home/project"
printf '%s\n' '{"version":2,"subagent_enforcement":"off"}' > "$tmp/home/.claude-other/model-router.json"
[ -z "$(jq -nc --arg cwd "$tmp/home/project" '{cwd:$cwd,tool_input:{prompt:"清理 other/temp 下的旧截图",subagent_type:"general-purpose"}}' | HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/home/.claude-other" python3 "$H/pre_tool_use.py")" ]
rm -f "$tmp/home/.claude-other/model-router.json"
CLAUDE_CODE_SUBAGENT_MODEL='codex[1m]' CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" pre general-purpose '实现 VideoTaskService 的重试逻辑' | grep -q '"subagent_type": "router:codex-opus-'
CLAUDE_CODE_SUBAGENT_MODEL='claude-opus-5-5[1m]' CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" pre general-purpose '实现 VideoTaskService 的重试逻辑' | grep -q '"subagent_type": "router:opus-'
# offload: marker on -> mechanical generic spawns go to the named offload agent; off, other classes, or an instance
# whose own config dir lacks the marker -> normal routing.
printf -- '---\nname: cheap\nmodel: haiku\n---\n' > "$tmp/home/.claude/agents/cheap.md"
python3 - "$tmp/home/.claude/model-router.json" <<'PY2'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["offload"] = {"subagent_type": "cheap", "classes": ["mechanical"], "marker": "{config_dir}/router-offload.ON"}
json.dump(d, open(p, "w"))
PY2
pp(){ CLAUDE_PLUGIN_ROOT="$tmp/plugins/claude-model-router-hook" pre "$@"; }
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "router:haiku"'   # marker absent
touch "$tmp/home/.claude/router-offload.ON"
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "cheap"'
pp general-purpose '设计多租户计费服务的架构，比较事件溯源和 CRUD 的取舍' | grep -q '"subagent_type": "router:opus'
CLAUDE_CONFIG_DIR="$tmp/home/.claude-other" pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "router:haiku"'
[ -z "$(pp carrier '清理 other/temp 下的旧截图')" ]           # named agent with a pinned model: untouched
# start_command: the hook starts the backend with the prompt on stdin and hands the agent only the template
python3 - "$tmp/home/.claude/model-router.json" "$tmp" <<'PY2'
import json, sys
p, t = sys.argv[1], sys.argv[2]; d = json.load(open(p))
d["offload"].update(start_command=f"cat > {t}/got.txt; echo job-42", prompt_template="wait {handle}")
json.dump(d, open(p, "w"))
PY2
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"prompt": "wait job-42"'
grep -q '清理 other/temp' "$tmp/got.txt"
python3 - "$tmp/home/.claude/model-router.json" "$tmp" <<'PY2'
import json, sys
p, t = sys.argv[1], sys.argv[2]; d = json.load(open(p))
d["offload"]["start_command"] = "cat >/dev/null; echo job-7 cheap-b"; json.dump(d, open(p, "w"))
PY2
printf -- '---\nname: cheap-b\nmodel: haiku\n---\n' > "$tmp/home/.claude/agents/cheap-b.md"
out="$(pp general-purpose '清理 other/temp 下的旧截图')"
echo "$out" | grep -q '"subagent_type": "cheap-b"' && echo "$out" | grep -q '"prompt": "wait job-7"'   # backend named the carrier
rm "$tmp/home/.claude/agents/cheap-b.md"
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "cheap"'   # unknown name: default carrier
printf -- '---\nname: cheap-b\nmodel: haiku\nrouter-generated: true\n---\n' > "$tmp/plugins/claude-model-router-hook/agents/cheap-b.md"
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "router:cheap-b"'   # in the plugin's agents dir: router: prefix
python3 - "$tmp/home/.claude/model-router.json" <<'PY2'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["offload"]["start_command"] = "exit 1"; json.dump(d, open(p, "w"))
PY2
pp general-purpose '清理 other/temp 下的旧截图' | grep -q '"subagent_type": "router:haiku"'   # start failed: normal routing
# sample: listed classes offload on a random share with their own start_command; ratio 0 never, ratio 1 always
python3 - "$tmp/home/.claude/model-router.json" <<'PY2'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["offload"]["sample"] = {"classes": ["implementation"], "ratio": 1, "start_command": "cat >/dev/null; echo job-9"}
json.dump(d, open(p, "w"))
PY2
out="$(pp general-purpose '实现 VideoTaskService 的重试逻辑')"
echo "$out" | grep -q '"subagent_type": "cheap"' && echo "$out" | grep -q '"prompt": "wait job-9"'
pp general-purpose '评审执行者报告并写结论' | grep -q '"subagent_type": "router:opus'   # class not sampled
sed -i.bak 's/"ratio": 1/"ratio": 0/' "$tmp/home/.claude/model-router.json"
pp general-purpose '实现 VideoTaskService 的重试逻辑' | grep -q '"subagent_type": "router:opus'
echo 'PASS: model router patch'
