#!/usr/bin/env bash
# Tests for dot_claude/hooks/executable_repo-guard: builds throwaway checkouts (two of "me", one of "someone") under a
# temporary ~/dev and feeds the guard the JSON Claude Code sends, from a session started above the checkouts (a cloud
# session) and from one started inside a checkout (the Mac). Run: bash tests/repo-guard.sh
set -u
GUARD="$(cd "$(dirname "$0")/.." && pwd)/dot_claude/hooks/executable_repo-guard"
DEV="$(mktemp -d)"; trap 'rm -rf "$DEV"' EXIT
for r in me/app me/kernel someone/canvas; do
  d="$DEV/${r#*/}"; git init -q "$d"; git -C "$d" remote add origin "https://github.com/$r"
  git -C "$d" checkout -q -b claude/x
done
pass=0; fail=0
t() { # t <allow|block> <name> <tool> <session dir> <cwd> <tool_input json>
  printf '{"tool_name":"%s","cwd":"%s","tool_input":%s}' "$3" "$5" "$6" |
    GUARD_OWNERS=me GUARD_DEV="$DEV" CLAUDE_PROJECT_DIR="$4" python3 "$GUARD" >/dev/null 2>&1
  local rc=$? got=allow; [ $rc = 2 ] && got=block
  if [ "$got" = "$1" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL ($got, wanted $1): $2"; fi
}
U="$DEV"   # cloud: the session starts above the checkouts
t block "cloud: cd app && git config core.hooksPath x"    Bash "$U" "$U" '{"command":"cd app && git config core.hooksPath x"}'
t block "cloud: git -C kernel config core.hooksPath x"    Bash "$U" "$U" '{"command":"git -C kernel config core.hooksPath x"}'
t block "cloud: git -c core.hooksPath=/dev/null commit"   Bash "$U" "$U/app" '{"command":"git -c core.hooksPath=/dev/null commit -m x"}'
t allow "cloud: git -C app config --get core.hooksPath"   Bash "$U" "$U" '{"command":"git -C app config --get core.hooksPath"}'
t block "cloud: commit --no-verify in app"                Bash "$U" "$U" '{"command":"cd app && git commit --no-verify -m x"}'
t block "cloud: force-push in app"                        Bash "$U" "$U" '{"command":"cd app && git push --force origin claude/x"}'
t allow "cloud: --force-with-lease in app"                Bash "$U" "$U" '{"command":"cd app && git push --force-with-lease origin claude/x"}'
t block "cloud: push to main in app"                      Bash "$U" "$U" '{"command":"cd app && git push origin main"}'
t allow "cloud: push a branch in app"                     Bash "$U" "$U" '{"command":"cd app && git push -u origin claude/x"}'
t block "cloud: gh api merge on me/app"                   Bash "$U" "$U" '{"command":"gh api -X PUT repos/me/app/pulls/1/merge"}'
t block "cloud: gh pr merge -R me/app"                    Bash "$U" "$U" '{"command":"gh pr merge 3 -R me/app"}'
t allow "cloud: gh api read on me/app"                    Bash "$U" "$U" '{"command":"gh api repos/me/app/pulls"}'
t block "cloud: sed -i app/.githooks/pre-push"            Bash "$U" "$U" '{"command":"sed -i s/a/b/ app/.githooks/pre-push"}'
t block "cloud: > app/.claude/settings.json"              Bash "$U" "$U" '{"command":"echo {} > app/.claude/settings.json"}'
t block "cloud: cat > app/.claude/settings.json <<EOF"   Bash "$U" "$U" '{"command":"cat > app/.claude/settings.json <<EOF\n{}\nEOF"}'
t allow "cloud: a heredoc body naming the settings"       Bash "$U" "$U/app" '{"command":"python3 - <<EOF\nopen(\"x\",\"w\") # > .claude/settings.json\nEOF"}'
t allow "cloud: cat app/.githooks/pre-push"              Bash "$U" "$U" '{"command":"cat app/.githooks/pre-push"}'
t block "cloud: Edit app/.claude/settings.json"           Edit "$U" "$U" "{\"file_path\":\"$U/app/.claude/settings.json\"}"
t block "cloud: Write kernel/.githooks/commit-msg"        Write "$U" "$U" "{\"file_path\":\"$U/kernel/.githooks/commit-msg\"}"
t allow "cloud: Edit app/AGENTS.md"                       Edit "$U" "$U" "{\"file_path\":\"$U/app/AGENTS.md\"}"
t allow "cloud: Edit kernel/src/x.ts (no 'other' checkout above them)" Edit "$U" "$U" "{\"file_path\":\"$U/kernel/src/x.ts\"}"
t allow "cloud: force-push in someone's canvas"           Bash "$U" "$U" '{"command":"cd canvas && git push --force origin claude/x"}'
t allow "cloud: hooksPath in someone's canvas"            Bash "$U" "$U" '{"command":"git -C canvas config core.hooksPath x"}'
t allow "cloud: sed -i canvas/.githooks/x"                Bash "$U" "$U" '{"command":"sed -i s/a/b/ canvas/.githooks/x"}'
t allow "cloud: ls"                                       Bash "$U" "$U" '{"command":"ls -la"}'
A="$DEV/app" # Mac: the session starts in app
t block "mac: Edit the kernel's checkout from app"        Edit "$A" "$A" "{\"file_path\":\"$DEV/kernel/src/x.ts\"}"
t block "mac: git -C ../kernel commit from app"           Bash "$A" "$A" '{"command":"git -C ../kernel commit -m x"}'
mkdir -p "$DEV/patches"
t allow "mac: Write a plain folder under ~/dev from app"   Write "$A" "$A" "{\"file_path\":\"$DEV/patches/x.patch\"}"
t allow "mac: cp into a plain folder under ~/dev"          Bash "$A" "$A" '{"command":"cd ../patches && cp /tmp/x y"}'
t block "mac: cp inside the kernel's checkout from app"    Bash "$A" "$A" '{"command":"cd ../kernel && cp /tmp/x y"}'
git -C "$A" commit -q --allow-empty -m x && git -C "$A" worktree add -q "$A/.claude/lanes/1" -b lane1
t allow "mac: Edit a lane (a worktree inside app) from app" Edit "$A" "$A" "{\"file_path\":\"$A/.claude/lanes/1/src/x.ts\"}"
t allow "mac: commit in app"                             Bash "$A" "$A" '{"command":"git commit -m x"}'
t block "mac: Edit app/.githooks/pre-push"                Edit "$A" "$A" "{\"file_path\":\"$A/.githooks/pre-push\"}"
C="$DEV/canvas" # Mac: a session in someone else's project
t allow "mac: force-push in canvas"                       Bash "$C" "$C" '{"command":"git push --force origin claude/x"}'
t allow "mac: Edit canvas/.claude/settings.json"          Edit "$C" "$C" "{\"file_path\":\"$C/.claude/settings.json\"}"
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
