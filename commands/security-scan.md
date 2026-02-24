---
name: security-scan
description: Run unified security scanning — SAST, secret detection, and dependency vulnerability checks
argument-hint: "[--fix] [--path <dir>]"
allowed-tools:
  - Bash
  - Read
  - Grep
  - Glob
  - Task
  - WebSearch
  - mcp__plugin_sonatype-guide_sonatype-guide__getComponentVersion
  - mcp__plugin_sonatype-guide_sonatype-guide__getLatestComponentVersion
  - mcp__plugin_sonatype-guide_sonatype-guide__getRecommendedComponentVersions
---

# Security Scan

Run SAST, secret detection, and dependency vulnerability checks against the codebase. Produces a unified severity report and optionally auto-remediates findings.

## Arguments

- `--fix` — Auto-remediate what's possible (update vulnerable deps, remove secrets from staged files)
- `--path <dir>` — Scan a specific directory instead of the project root

## Prerequisites

- **Semgrep** — `semgrep` CLI must be installed (`brew install semgrep` or `pip install semgrep`)
- **Gitleaks** — `gitleaks` CLI must be installed (`brew install gitleaks`)
- **Sonatype MCP** — Available as a configured MCP server for dependency analysis
- Must be inside a project directory with source code

## Implementation Steps

### Step 1: Verify Tools

Check that required scanners are available:

```bash
# Check semgrep
semgrep --version 2>/dev/null

# Check gitleaks
gitleaks version 2>/dev/null
```

If a tool is missing, report which tool is missing and how to install it. Continue with available tools — partial scans are still valuable.

### Step 2: Determine Scan Target

- If `--path <dir>` is provided, use that directory
- Otherwise, use the current project root (find it via `git rev-parse --show-toplevel` or fall back to cwd)

### Step 3: Dispatch Scan Orchestrator

Use the scan-orchestrator agent to run all three scanners:

```
Task with subagent_type="security-gate:scan-orchestrator"
Description: "Run security scanners"
Prompt: Include the target path and which tools are available
```

The orchestrator returns a unified findings object with all results normalized.

### Step 4: Display Results

Present the unified report grouped by severity:

```markdown
## Security Scan Results

**Target:** /path/to/project
**Scanners:** semgrep, gitleaks, sonatype

### Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 2     |
| Medium   | 5     |
| Low      | 3     |

### Critical Findings
(none)

### High Findings

**[H-1] SQL Injection — src/api/users.ts:42**
Scanner: semgrep | Rule: javascript.express.security.audit.xss.mustache-escape
Description: User input concatenated into SQL query without parameterization
Remediation: Use parameterized queries or an ORM

**[H-2] Vulnerable Dependency — lodash@4.17.20**
Scanner: sonatype | CVE: CVE-2021-23337
Description: Prototype pollution vulnerability
Remediation: Update to lodash@4.17.21+

### Medium Findings
...

### Low Findings
...
```

### Step 5: Handle --fix Flag

If `--fix` was specified:

1. **Vulnerable dependencies** — Run `npm update <package>` or suggest the safe version from Sonatype
2. **Secrets in staged files** — Unstage files containing secrets (`git reset HEAD <file>`), warn the user
3. **SAST findings** — These usually require manual code changes. For each, dispatch the finding-analyzer agent for remediation guidance:

```
Task with subagent_type="security-gate:finding-analyzer"
Description: "Analyze finding and suggest fix"
Prompt: Include the finding details and file content
```

4. Report what was auto-fixed and what requires manual attention

### Step 6: Exit Summary

```markdown
## Scan Complete

- **Critical:** 0 (gate: PASS)
- **High:** 2 (gate: WARN)
- **Medium:** 5
- **Low:** 3
- **Auto-fixed:** 1 dependency updated
- **Manual required:** 2 findings need code changes

Run `/security-scan --fix` to auto-remediate where possible.
```

## Gate Logic

- **Critical findings** → Gate FAILS. Code should not be pushed.
- **High findings** → Gate WARNS. Push is allowed but flagged.
- **Medium/Low** → Informational. No gate impact.

## Error Handling

**Semgrep not installed:**
> Semgrep is not installed. Install with: `brew install semgrep` or `pip install semgrep`
> Continuing with available scanners...

**Gitleaks not installed:**
> Gitleaks is not installed. Install with: `brew install gitleaks`
> Continuing with available scanners...

**No package.json found (for dependency scan):**
> No package.json found — skipping dependency vulnerability check.

**All scanners missing:**
> No security scanners are available. Install at least one:
> - `brew install semgrep` (SAST)
> - `brew install gitleaks` (secret detection)

## See Also

- `security-patterns` skill — OWASP vulnerability reference
- `remediation-guide` skill — Fix templates per finding type
- `finding-analyzer` agent — Deep analysis of individual findings
- `/gate` command (quality-gate plugin) — Pre-merge quality pipeline
