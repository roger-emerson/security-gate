# security-gate

Unified security scanning for Claude Code — SAST, secret detection, and dependency vulnerability checks in a single command.

## What It Does

Replaces the need to invoke multiple security tools separately. One command runs all three scanners and produces a unified severity report.

| Scanner | What It Checks | Tool |
|---------|---------------|------|
| SAST | Code vulnerabilities (injection, XSS, SSRF, etc.) | Semgrep |
| Secrets | Leaked credentials, API keys, private keys | Gitleaks |
| Dependencies | Known CVEs in npm packages | Sonatype MCP |

## Installation

```bash
# Install scanner dependencies
brew install semgrep gitleaks

# Install the plugin
claude plugins add roger-emerson/security-gate
```

## Commands

### `/security-scan [--fix] [--path <dir>]`

Run all security scanners and produce a unified report.

- `--fix` — Auto-remediate where possible (update deps, unstage secrets)
- `--path <dir>` — Scan a specific directory instead of project root

**Example output:**

```
## Security Scan Results

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 3     |
| Low      | 2     |

[H-1] Vulnerable Dependency — lodash@4.17.20
Scanner: sonatype | CVE: CVE-2021-23337
Remediation: Update to lodash@4.17.21+
```

## Hooks

### Pre-Push Security Check

Automatically scans committed changes when `git push` is detected:

- **Critical findings** (leaked secrets) → blocks the push
- **High findings** (SAST errors) → warns but allows push
- **Medium/Low** → silent pass

The hook only scans changed files, not the full repo, keeping it fast.

## Components

| Component | Purpose |
|-----------|---------|
| `commands/security-scan.md` | `/security-scan` slash command |
| `agents/scan-orchestrator.md` | Runs scanners and normalizes output |
| `agents/finding-analyzer.md` | Triages findings with remediation guidance |
| `skills/security-patterns/` | OWASP vulnerability reference |
| `skills/remediation-guide/` | Fix templates per finding type |
| `hooks/pre-push-security.sh` | Pre-push security gate |

## Integration

Works alongside other plugins in the shift-left pipeline:

```
/branch feature/xyz        (branch-pilot)
  → develop code
/gate                      (quality-gate)
/security-scan             (security-gate) ← this plugin
/ship                      (branch-pilot)
  → deploy-watch monitors
```

## Requirements

- **Semgrep** — `brew install semgrep` (SAST scanning)
- **Gitleaks** — `brew install gitleaks` (secret detection)
- **Sonatype MCP** — configured as MCP server (dependency analysis)

Partial scans work if only some tools are installed.

## License

MIT
