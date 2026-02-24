---
name: Security Patterns
description: This skill activates when discussing vulnerability types, OWASP Top 10 categories, scanner coverage, or false positive patterns. Use when user mentions "vulnerability", "OWASP", "security issue", "CVE", "CWE", or needs help understanding what a security scanner found.
version: 1.0.0
---

# Security Vulnerability Patterns

Reference knowledge about common vulnerability types, what each scanner catches, and known false positive patterns.

## OWASP Top 10 Coverage

How the three scanners map to OWASP Top 10 (2021):

| OWASP Category | Semgrep | Gitleaks | Sonatype |
|---------------|---------|----------|----------|
| A01 — Broken Access Control | Partial | — | — |
| A02 — Cryptographic Failures | Yes | Yes (keys) | Yes (weak crypto deps) |
| A03 — Injection (SQLi, XSS, etc.) | Yes | — | — |
| A04 — Insecure Design | — | — | — |
| A05 — Security Misconfiguration | Yes | — | — |
| A06 — Vulnerable Components | — | — | Yes |
| A07 — Auth Failures | Partial | Yes (creds) | — |
| A08 — Data Integrity Failures | — | — | Yes (supply chain) |
| A09 — Logging Failures | Partial | — | — |
| A10 — SSRF | Yes | — | — |

**Coverage gaps:** A04 (Insecure Design) requires manual review — no scanner can detect design-level flaws.

## Scanner-Specific Patterns

### Semgrep — What It Catches

**Strengths:**
- SQL injection, NoSQL injection, command injection
- XSS (reflected, stored, DOM-based)
- Path traversal and file inclusion
- SSRF and open redirects
- Hardcoded credentials (overlaps with gitleaks)
- Insecure cryptography usage
- Framework-specific issues (React, Express, Hono, etc.)

**Limitations:**
- No runtime analysis — cannot detect logic flaws
- May miss complex data flow through multiple files
- Custom rules needed for proprietary frameworks

**Common false positives:**
- Test files with intentional "vulnerable" code
- Comments mentioning vulnerability patterns
- Sanitized input being flagged before sanitization is traced

### Gitleaks — What It Catches

**Strengths:**
- API keys (AWS, GCP, Azure, Stripe, SendGrid, etc.)
- Database connection strings with passwords
- Private keys (RSA, SSH, PGP)
- OAuth tokens and JWT secrets
- Generic high-entropy strings that look like secrets

**Limitations:**
- Cannot detect secrets in encrypted/encoded form
- Does not check if secrets are still valid/rotated
- No code flow analysis — flags presence, not usage

**Common false positives:**
- Example/placeholder values in documentation
- Test fixtures with fake credentials
- Hash values or UUIDs that match entropy patterns
- Base64-encoded non-secret data

### Sonatype — What It Catches

**Strengths:**
- Known CVEs in npm packages
- License compliance issues
- Package quality metrics
- Transitive dependency vulnerabilities

**Limitations:**
- Only checks known vulnerabilities (not zero-days)
- Cannot assess if vulnerable code path is actually used
- Version pinning in package.json may not reflect installed version

## Severity Classification

### Critical (Immediate action required)

- Leaked production secrets or API keys
- Remote code execution (RCE) vulnerabilities
- SQL injection in production endpoints
- Authentication bypass

### High (Fix before shipping)

- XSS in user-facing endpoints
- SSRF that can reach internal services
- Dependency with known exploit in the wild
- Insecure deserialization of user input

### Medium (Fix in current sprint)

- Missing input validation on non-critical endpoints
- Weak cryptographic algorithm usage
- Information disclosure (stack traces, version headers)
- Dependencies with theoretical (no known exploit) vulnerabilities

### Low (Track and address)

- Missing security headers
- Verbose error messages in non-production
- DevDependency vulnerabilities (not shipped to production)
- Informational findings about code quality

## Framework-Specific Patterns

### Hono / Cloudflare Workers

| Pattern | Risk | Fix |
|---------|------|-----|
| `c.req.query()` in SQL | Injection | Use D1 prepared statements |
| `c.html(userInput)` | XSS | Use template escaping |
| Missing CORS config | CSRF | Add `cors()` middleware |
| `env.SECRET` logged | Secret leak | Never log environment bindings |

### React / Next.js

| Pattern | Risk | Fix |
|---------|------|-----|
| Raw HTML rendering | XSS | Use framework JSX escaping |
| Exposed API keys in client bundle | Secret leak | Use server-side env vars |
| Missing CSP headers | XSS | Configure Content-Security-Policy |

### Express / Node.js

| Pattern | Risk | Fix |
|---------|------|-----|
| `req.body` in shell command | Command injection | Use execFile with argument arrays |
| `req.params` in file path | Path traversal | Validate and normalize paths |
| Missing rate limiting | DoS | Add express-rate-limit |
| Default error handler | Info disclosure | Custom error handler, hide stack |

## Triage Workflow

When reviewing scan results:

1. **Filter out false positives** — Check against patterns above
2. **Prioritize by exploitability** — Network-accessible > requires auth > internal only
3. **Group related findings** — Same root cause may produce multiple scanner hits
4. **Check test vs production** — Findings in test files are lower priority
5. **Verify dependency findings** — Check if the vulnerable code path is actually used
