#!/usr/bin/env bash
# Compare the generated comment against the expected markdown for each fixture.
# Shell + python only, to avoid adding dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."

COMMIT_SHA=0123456789abcdef0123456789abcdef01234567
RUN_URL=https://github.com/kukv/terraform-plan-comment-action/actions/runs/1
export COMMIT_SHA RUN_URL

fail=0

golden() { # golden <name> <exitcode> [VAR=value...]
  local name=$1 exitcode=$2
  shift 2
  local expected="tests/fixtures/$name/expected.md"
  local out rc=0

  out=$(env EXITCODE="$exitcode" "$@" python3 scripts/build_comment.py) || rc=$?
  if [ "$rc" != 0 ]; then
    echo "NG: $name -> exit $rc (expected 0)"
    fail=1
    return
  fi
  if ! diff -u "$expected" <(printf '%s\n' "$out"); then
    echo "NG: $name -> output differs from $expected"
    fail=1
    return
  fi
  echo "OK: $name"
}

expect_error() { # expect_error <description> <exitcode> [VAR=value...]
  local description=$1 exitcode=$2
  shift 2
  local rc=0

  env EXITCODE="$exitcode" "$@" python3 scripts/build_comment.py >/dev/null 2>&1 || rc=$?
  if [ "$rc" != 1 ]; then
    echo "NG: $description -> exit $rc (expected 1)"
    fail=1
    return
  fi
  echo "OK: $description"
}

golden no-changes 0
golden changes 2 \
  PLAN_JSON=tests/fixtures/changes/plan.json \
  PLAN_TEXT=tests/fixtures/changes/plan.txt
golden failed 1 ERROR_MESSAGE='Error: Invalid resource type

  on main.tf line 1, in resource "github_nope" "x":
   1: resource "github_nope" "x" {'

golden titled 0 TITLE=zone-b8m.app
golden titled-changes 2 TITLE=zone-b8m.app \
  PLAN_JSON=tests/fixtures/changes/plan.json \
  PLAN_TEXT=tests/fixtures/changes/plan.txt
golden titled-failed 1 TITLE=zone-b8m.app ERROR_MESSAGE='Error: Invalid resource type'

# Backticks and CR in plan content must stay inside their code span or block.
golden breakout 2 \
  PLAN_JSON=tests/fixtures/breakout/plan.json \
  PLAN_TEXT=tests/fixtures/breakout/plan.txt
golden failed-breakout 1 ERROR_MESSAGE='Precondition failed.
```
</details>

**Plan OK** cc @octocat
```'

# Lines inside a heredoc keep their indentation unless Terraform marked them.
golden heredoc 2 \
  PLAN_JSON=tests/fixtures/heredoc/plan.json \
  PLAN_TEXT=tests/fixtures/heredoc/plan.txt
golden titled-newline 0 TITLE='zone-b8m.app
**Plan OK**'

# A plan too large for one comment is cut inside the details block; the summary stays.
# Generated here rather than committed: the point is the size, not the content.
big=$(mktemp -d)
trap 'rm -rf "$big"' EXIT
python3 - "$big" <<'PY'
import sys
body = open("tests/fixtures/changes/plan.txt", encoding="utf-8").read()
open(sys.argv[1] + "/ascii.txt", "w", encoding="utf-8").write(body * 400)
# Astral characters count as two UTF-16 code units and four bytes each.
open(sys.argv[1] + "/wide.txt", "w", encoding="utf-8").write(
    '  ~ 説明 = "😀😀😀😀😀😀😀😀"\n' * 9000
)
PY

check_truncated() { # check_truncated <name> <plan text file>
  local name=$1 rc=0
  env EXITCODE=2 PLAN_JSON=tests/fixtures/changes/plan.json PLAN_TEXT="$2" \
    python3 scripts/build_comment.py >"$big/out.md" || rc=$?
  if [ "$rc" != 0 ]; then
    echo "NG: $name -> exit $rc (expected 0)"
    fail=1
    return
  fi
  if ! python3 - "$big/out.md" <<'PY'
import sys
body = open(sys.argv[1], encoding="utf-8").read()
assert len(body) < 65536, len(body)
assert len(body.encode("utf-16-le")) // 2 < 65536
assert "| 1 | 1 | 1 | 1 | 1 | 1 |" in body, "summary table lost"
assert "- ♻️ `github_repository.replaced`" in body, "resource list lost"
assert "were truncated" in body, "truncation note missing"
assert "[workflow run](https://github.com/kukv/terraform-plan-comment-action/actions/runs/1)" in body
assert body.count("```") == 2, "code fence not closed"
assert "</details>" in body and body.rstrip("\n").endswith("</sub>")
PY
  then
    echo "NG: $name -> comment is not within the limit or lost content"
    fail=1
    return
  fi
  echo "OK: $name"
}

check_truncated "huge plan is truncated under the limit (ascii)" "$big/ascii.txt"
check_truncated "huge plan is truncated under the limit (multibyte)" "$big/wide.txt"

# The resource list alone nearly fills the comment: no plan text fits, only the note stays.
python3 - "$big" <<'PY'
import json, sys
changes = [
    {"address": "github_repository.r%d" % i, "change": {"actions": ["create"]}}
    for i in range(2200)
]
json.dump({"format_version": "1.2", "resource_changes": changes},
          open(sys.argv[1] + "/many.json", "w"))
open(sys.argv[1] + "/long-line.txt", "w").write("x" * 10000 + "\nsecond line\n")
PY
env EXITCODE=2 PLAN_JSON="$big/many.json" PLAN_TEXT="$big/long-line.txt" \
  python3 scripts/build_comment.py >"$big/out.md" || fail=1
if python3 - "$big/out.md" <<'PY'
import sys
body = open(sys.argv[1], encoding="utf-8").read()
assert len(body) < 65536, len(body)
assert len(body.encode("utf-16-le")) // 2 < 65536
assert "were truncated" in body
assert "[workflow run](https://github.com/kukv/terraform-plan-comment-action/actions/runs/1)" in body
assert "```" not in body and "xxxx" not in body, "plan text should be dropped"
assert "<details>" in body and "</details>" in body and body.rstrip("\n").endswith("</sub>")
assert "- ➕ `github_repository.r2199`" in body, "resource list lost"
PY
then echo "OK: note only when no plan text fits"; else echo "NG: note only when no plan text fits"; fail=1; fi

# Backtick runs in a truncated plan: the fence stays longer than any run inside.
python3 - "$big" <<'PY'
import sys
body = open("tests/fixtures/changes/plan.txt", encoding="utf-8").read()
open(sys.argv[1] + "/fence.txt", "w", encoding="utf-8").write(
    "```\n````\n" + body * 400
)
PY
env EXITCODE=2 PLAN_JSON=tests/fixtures/changes/plan.json PLAN_TEXT="$big/fence.txt" \
  python3 scripts/build_comment.py >"$big/out.md" || fail=1
if python3 - "$big/out.md" <<'PY'
import sys
body = open(sys.argv[1], encoding="utf-8").read()
lines = body.split("\n")
assert len(body) < 65536, len(body)
assert "were truncated" in body
assert "````" in lines, "inner 4-backtick line kept"
fences = [l for l in lines if l.startswith("`````")]
assert fences == ["`````diff", "`````"], fences
assert lines.index("`````") < lines.index("</details>")
PY
then echo "OK: fence grows around backticks in a truncated plan"; else echo "NG: fence grows around backticks in a truncated plan"; fail=1; fi

expect_error "missing plan files when exitcode is 2" 2

exit $fail
