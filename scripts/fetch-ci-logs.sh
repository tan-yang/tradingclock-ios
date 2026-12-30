#!/usr/bin/env bash
# 下载最近一次（或指定）GitHub Actions 运行的失败日志和构建日志 artifact，并提取编译错误。
#
# 用法:
#   scripts/fetch-ci-logs.sh              # 当前分支最近一次运行
#   scripts/fetch-ci-logs.sh 1234567890   # 指定 run id
#
# 依赖: git、gh（已 gh auth login）、unzip/awk/grep（macOS 与 Linux 自带）。
set -euo pipefail

WORKFLOW="${WORKFLOW:-ios.yml}"
OUT_ROOT="${OUT_DIR:-ci-logs}"

fail() {
  echo "error: $*" >&2
  exit 1
}

command -v gh >/dev/null 2>&1 || fail "GitHub CLI (gh) is required"
gh auth status >/dev/null 2>&1 || fail "gh is not logged in; run: gh auth login"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "run this script inside the git repository"

RUN_ID="${1:-}"
if [[ -z "$RUN_ID" ]]; then
  BRANCH="$(git rev-parse --abbrev-ref HEAD)"
  [[ "$BRANCH" != "HEAD" ]] || fail "detached HEAD; pass a run id explicitly"
  RUN_ID="$(gh run list --workflow "$WORKFLOW" --branch "$BRANCH" --limit 1 --json databaseId --jq '.[0].databaseId // empty')"
  [[ -n "$RUN_ID" ]] || fail "no GitHub Actions run found for workflow '$WORKFLOW' on branch '$BRANCH'"
fi

OUT_DIR="$OUT_ROOT/$RUN_ID"
mkdir -p "$OUT_DIR"

echo "==> Run: https://github.com/$(gh repo view --json nameWithOwner --jq .nameWithOwner)/actions/runs/$RUN_ID"
gh run view "$RUN_ID" --json status,conclusion,headBranch,headSha,displayTitle,url \
  --jq '"status=\(.status) conclusion=\(if .conclusion == "" or .conclusion == null then "pending" else .conclusion end) branch=\(.headBranch) commit=\(.headSha[0:7]) title=\(.displayTitle)\nurl=\(.url)"' \
  | tee "$OUT_DIR/summary.txt"

STATUS="$(gh run view "$RUN_ID" --json status --jq .status)"
if [[ "$STATUS" != "completed" ]]; then
  echo "Run is still $STATUS. Wait for it first: gh run watch $RUN_ID --exit-status" >&2
fi

echo "==> Failed step logs (if any)"
if gh run view "$RUN_ID" --log-failed > "$OUT_DIR/failed.log" 2> "$OUT_DIR/failed.stderr"; then
  if [[ -s "$OUT_DIR/failed.log" ]]; then
    echo "Saved: $OUT_DIR/failed.log"
  else
    echo "No failed-step logs (run succeeded, or was cancelled before any step started)."
    rm -f "$OUT_DIR/failed.log"
  fi
else
  cat "$OUT_DIR/failed.stderr" >&2 || true
  rm -f "$OUT_DIR/failed.log"
fi

echo "==> Build log artifacts"
rm -rf "$OUT_DIR/artifacts"
if gh run download "$RUN_ID" --pattern 'build-logs' --dir "$OUT_DIR/artifacts" 2> "$OUT_DIR/download.stderr"; then
  find "$OUT_DIR/artifacts" -type f -name '*.log' -print
else
  echo "No 'build-logs' artifact available for this run." >&2
  rm -f "$OUT_DIR/download.stderr"
fi

echo "==> Compiler / test errors"
LOG_LIST="$OUT_DIR/log-files.txt"
: > "$LOG_LIST"
if [[ -f "$OUT_DIR/failed.log" ]]; then
  echo "$OUT_DIR/failed.log" >> "$LOG_LIST"
fi
if [[ -d "$OUT_DIR/artifacts" ]]; then
  find "$OUT_DIR/artifacts" -type f -name '*.log' | sort >> "$LOG_LIST"
fi

if [[ -s "$LOG_LIST" ]]; then
  # 同时匹配 clang/swift 错误、xcodebuild 总结和 SwiftPM 测试失败。
  grep -nHE '(: error:|^error:|fatal error:|\*\* BUILD FAILED \*\*|Testing failed|xcodegen: error)' \
    $(cat "$LOG_LIST") | awk 'NR <= 60' || echo "No common error pattern found; inspect the logs manually."
  echo
  echo "Raw logs:"
  sed 's/^/  - /' "$LOG_LIST"
else
  echo "No logs downloaded; open the run URL above and inspect the failed step."
fi
