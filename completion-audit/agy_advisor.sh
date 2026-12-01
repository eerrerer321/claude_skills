#!/usr/bin/env bash
# agy_advisor.sh — invoke Antigravity CLI (Gemini, headless) as a READ-ONLY audit advisor and
# print ONLY the model's final text answer to stdout.
#
# Verified on Antigravity CLI 1.5.21 (2026-12-01):
#   * `agy -p ... --output-format json </dev/null` prints one JSON object
#     ({"status","response","denied_actions","usage",...}) and exits on its own.
#   * READ-ONLY via a deny rule passed with --settings (session-only, never saved):
#       {"permissions":{"deny":["write_file(*)","edit_file(*)",...]}}
#     Tested: search / read files still work; creating a file and overwriting an existing file
#     are both blocked ("write_file permission denied"); a shell write (`echo hi > f`) failed with
#     access denied inside the terminal sandbox.
#   * Do NOT use `--mode plan` (it also denies commands -> agy cannot search, empty response) and do
#     NOT deny `command(*)` (agy searches through run_command -> it finds nothing).
#   * The shell-write block comes from the terminal sandbox, observed but not an official guarantee,
#     so still point agy at a DISPOSABLE COPY for exploratory scans; tool-free per-fix prompts are fine.
#   * Paid plan: several -p calls in parallel completed normally (no account-level starvation seen).
#   * MSYS_NO_PATHCONV=1 (set ONLY on the agy call) stops Git Bash rewriting a leading "/" in the prompt
#     into a Windows path. Do not export it script-wide: the /tmp path handed to Windows python must convert.
#
# Usage:  agy_advisor.sh <repo-abs-path> <prompt-file> [wait-seconds]
#   env AGY_MODEL   model id (default gemini-4-neon-high; list with `agy models`)
#   env AGY_BIN_DIR dir containing agy.exe (default ~/AppData/Local/agy/bin)
#   prints the model answer to stdout; diagnostics (incl. denied actions) to stderr; nonzero on failure.

set -u
AGY_BIN="${AGY_BIN_DIR:-$HOME/AppData/Local/agy/bin}"
export PATH="$PATH:$AGY_BIN"
MODEL="${AGY_MODEL:-gemini-4-neon-high}"
READONLY_SETTINGS='{"permissions":{"deny":["write_file(*)","edit_file(*)","write(*)","edit(*)"]}}'

REPO="${1:?usage: agy_advisor.sh <repo-abs-path> <prompt-file> [wait-seconds]}"
PROMPT_FILE="${2:?need a prompt file}"
WAIT="${3:-60}"

[ -x "$AGY_BIN/agy.exe" ] || { echo "agy.exe not found at $AGY_BIN" >&2; exit 3; }
[ -f "$PROMPT_FILE" ]     || { echo "prompt file not found: $PROMPT_FILE" >&2; exit 3; }

PROMPT="$(cat "$PROMPT_FILE")"
echo "[agy_advisor] model=$MODEL cwd=$REPO wait=${WAIT}s prompt=${#PROMPT} chars (read-only deny rules on)" >&2

# prompt passed via env to avoid quoting/escaping issues with code excerpts
export AGY_PROMPT="$PROMPT"
RAW="$(cd "$REPO" && MSYS_NO_PATHCONV=1 timeout $((WAIT+30)) agy -p "$AGY_PROMPT" --model "$MODEL" \
    --settings "$READONLY_SETTINGS" --output-format json --print-timeout "${WAIT}s" </dev/null)"
RC=$?

if [ $RC -ne 0 ] || [ -z "$RAW" ]; then
    echo "[agy_advisor] agy exited rc=$RC with no output (bad model id, crash, or timed out — check \`agy models\`, then retry once with a larger wait-seconds)" >&2
    exit 4
fi

# extract the "response" field (via temp file: `python -` already uses stdin for the script)
RAW_FILE="$(mktemp)"
printf '%s' "$RAW" > "$RAW_FILE"

PYTHONIOENCODING=utf-8 python - "$RAW_FILE" <<'PY'
import json, sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
    raw = f.read()
try:
    o = json.loads(raw)
except Exception as e:
    sys.stderr.write(f"[agy_advisor] could not parse agy output as JSON: {e}\n")
    sys.exit(5)
if o.get("denied_actions"):
    sys.stderr.write(f"[agy_advisor] denied actions: {o['denied_actions']}\n")
if o.get("status") != "SUCCESS":
    sys.stderr.write(f"[agy_advisor] agy status={o.get('status')!r} (not SUCCESS)\n")
    sys.exit(6)
resp = o.get("response", "")
if not resp.strip():
    sys.stderr.write("[agy_advisor] empty response field\n")
    sys.exit(5)
print(resp)
PY
PY_RC=$?
rm -f "$RAW_FILE"
exit $PY_RC
