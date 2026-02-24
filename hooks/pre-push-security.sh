#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# security-gate — Pre-Push Security Hook
# Detects git push commands and runs a quick scan of committed changes.
# Blocks push if any Critical findings are detected.
# Warns on High findings but allows push.
#
# Exit codes:
#   0 = allow (no critical findings, or not a push command)
#   2 = block (critical findings detected)
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# Read tool input from stdin
INPUT=$(cat)

# Extract the command being run
COMMAND=$(echo "$INPUT" | grep -o '"command":"[^"]*"' | head -1 | sed 's/"command":"//;s/"$//' 2>/dev/null || true)

# Only act on git push commands
if ! echo "$COMMAND" | grep -qE 'git\s+push' 2>/dev/null; then
  exit 0
fi

# We're in a git push — run quick security checks on changed files
BRANCH=$(git branch --show-current 2>/dev/null || echo "unknown")
DEFAULT_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@' || echo "main")

# Get list of changed files compared to default branch
CHANGED_FILES=$(git diff --name-only "origin/${DEFAULT_BRANCH}...HEAD" 2>/dev/null || git diff --name-only HEAD~5..HEAD 2>/dev/null || true)

if [ -z "$CHANGED_FILES" ]; then
  exit 0
fi

CRITICAL_COUNT=0
HIGH_COUNT=0
FINDINGS=""

# ─── Quick Secret Scan (gitleaks) ───────────────────────────────────────────
if command -v gitleaks &>/dev/null; then
  # Scan only committed changes, not the full repo
  GITLEAKS_OUTPUT=$(gitleaks detect --source . --log-opts "origin/${DEFAULT_BRANCH}...HEAD" --report-format json --report-path /dev/stdout --no-banner 2>/dev/null || true)

  if [ -n "$GITLEAKS_OUTPUT" ] && echo "$GITLEAKS_OUTPUT" | grep -q '"RuleID"'; then
    SECRET_COUNT=$(echo "$GITLEAKS_OUTPUT" | grep -c '"RuleID"' 2>/dev/null || echo "0")
    if [ "$SECRET_COUNT" -gt 0 ]; then
      CRITICAL_COUNT=$((CRITICAL_COUNT + SECRET_COUNT))
      FINDINGS="${FINDINGS}\n  - ${SECRET_COUNT} secret(s) detected in committed changes (CRITICAL)"
    fi
  fi
fi

# ─── Quick SAST Scan (semgrep on changed files only) ───────────────────────
if command -v semgrep &>/dev/null; then
  # Create a temp file list of changed source files
  SOURCE_FILES=$(echo "$CHANGED_FILES" | grep -E '\.(ts|tsx|js|jsx|py|go|rb|java)$' || true)

  if [ -n "$SOURCE_FILES" ]; then
    SEMGREP_OUTPUT=$(echo "$SOURCE_FILES" | tr '\n' ' ' | xargs semgrep scan --config auto --json --quiet 2>/dev/null || true)

    if [ -n "$SEMGREP_OUTPUT" ]; then
      SEMGREP_ERRORS=$(echo "$SEMGREP_OUTPUT" | grep -o '"severity":"ERROR"' 2>/dev/null | wc -l | tr -d ' ' || echo "0")
      SEMGREP_WARNINGS=$(echo "$SEMGREP_OUTPUT" | grep -o '"severity":"WARNING"' 2>/dev/null | wc -l | tr -d ' ' || echo "0")

      if [ "$SEMGREP_ERRORS" -gt 0 ]; then
        HIGH_COUNT=$((HIGH_COUNT + SEMGREP_ERRORS))
        FINDINGS="${FINDINGS}\n  - ${SEMGREP_ERRORS} high-severity SAST finding(s) in changed files"
      fi
      if [ "$SEMGREP_WARNINGS" -gt 0 ]; then
        FINDINGS="${FINDINGS}\n  - ${SEMGREP_WARNINGS} medium-severity SAST finding(s) in changed files"
      fi
    fi
  fi
fi

# ─── Report Results ─────────────────────────────────────────────────────────

if [ "$CRITICAL_COUNT" -gt 0 ]; then
  # Block the push
  cat <<EOF
{
  "decision": "block",
  "reason": "security-gate: ${CRITICAL_COUNT} CRITICAL finding(s) detected. Secrets found in committed changes must be removed and rotated before pushing.\n\nFindings:${FINDINGS}\n\nRun /security-scan for full details and remediation guidance."
}
EOF
  exit 2
fi

if [ "$HIGH_COUNT" -gt 0 ]; then
  # Warn but allow
  cat <<EOF
{
  "additionalContext": "security-gate: ${HIGH_COUNT} HIGH finding(s) detected in changes on branch '${BRANCH}'.\n\nFindings:${FINDINGS}\n\nConsider running /security-scan --fix before pushing. Proceeding with push."
}
EOF
  exit 0
fi

# No findings — silent pass
exit 0
