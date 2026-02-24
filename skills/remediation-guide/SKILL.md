---
name: Remediation Guide
description: This skill activates when fixing security findings, updating vulnerable dependencies, rotating secrets, or applying security patches. Use when user mentions "fix vulnerability", "update dependency", "rotate secret", "remediate", "patch", or needs step-by-step guidance to resolve a security finding.
version: 1.0.0
---

# Security Remediation Guide

Fix templates and step-by-step instructions for common vulnerability types found by security scanners.

## Dependency Vulnerabilities

### Update a Vulnerable npm Package

```bash
# Check current version and what's available
npm ls <package-name>
npm view <package-name> versions --json | tail -5

# Update to latest safe version
npm install <package-name>@<safe-version>

# Verify the fix
npm audit --json | grep <package-name>
```

**If update has breaking changes:**
1. Check the package changelog for migration guide
2. Run tests after updating: `npm test`
3. If major version bump, search codebase for deprecated API usage

**For transitive dependencies:**
```bash
# Find which direct dependency pulls it in
npm ls <vulnerable-package>

# Override the transitive version (in package.json):
# "overrides": { "<vulnerable-package>": "<safe-version>" }
```

### Bulk Dependency Updates

```bash
# Audit all dependencies
npm audit

# Auto-fix what's safe
npm audit fix

# For breaking changes that need major bumps (review carefully after):
npm audit fix --force
```

## Secret Remediation

### Step 1: Immediate Response

**The leaked secret is compromised.** Assume it has been seen.

```bash
# Remove from staged files
git reset HEAD <file-with-secret>

# Check if it was already committed
git log --all --full-history -- <file-with-secret>
```

### Step 2: Rotate the Credential

| Secret Type | Where to Rotate |
|------------|----------------|
| AWS Access Key | AWS IAM Console > Security credentials > Create new key > Delete old |
| Cloudflare API Token | Cloudflare Dashboard > My Profile > API Tokens > Roll |
| Stripe API Key | Stripe Dashboard > Developers > API Keys > Roll key |
| GitHub Token | GitHub Settings > Developer settings > Personal access tokens > Regenerate |
| Database Password | Database admin console > Change password > Update connection strings |
| JWT Secret | Generate new random secret > Deploy > Old tokens will naturally expire |
| Generic API Key | Contact the service provider's dashboard to regenerate |

### Step 3: Move to Environment Variables

**Local development:**
```bash
# Create .env file (if not exists)
echo "API_KEY=new-rotated-value" >> .env

# Ensure .env is in .gitignore
echo ".env" >> .gitignore
```

**Cloudflare Workers:**
```bash
# Set as secret (encrypted at rest)
npx wrangler secret put API_KEY
```

**GitHub Actions:**
```bash
# Set as repository secret
gh secret set API_KEY
```

### Step 4: Scrub Git History

If the secret was committed (not just staged):

```bash
# Check if it's been pushed
git log --oneline origin/main..HEAD

# If NOT pushed — rewrite local history with interactive rebase
# Mark the commit as "edit", remove the secret, amend, continue

# If PUSHED — the secret is in remote history
# Rotation in Step 2 is the real fix
# Optional: use git-filter-repo to clean history (coordinate with team)
```

## Injection Fixes

### SQL Injection

**Problem:** User input concatenated directly into query strings.

**Solution (Cloudflare D1):** Use prepared statements with bind parameters:
```typescript
const result = await db.prepare('SELECT * FROM users WHERE id = ?').bind(userId).all();
```

**Solution (PostgreSQL with pg):** Use parameterized queries:
```typescript
const result = await pool.query('SELECT * FROM users WHERE id = $1', [userId]);
```

**Solution (Prisma):** Use ORM methods:
```typescript
const result = await prisma.user.findUnique({ where: { id: userId } });
```

### Command Injection

**Problem:** User input passed to shell execution functions.

**Solution:** Use `execFile` with argument arrays instead of string interpolation:
```typescript
import { execFile } from 'child_process';
execFile('git', ['log', `--author=${username}`]);
```

This prevents shell metacharacter injection because arguments are passed directly to the process, not through a shell.

### XSS (Cross-Site Scripting)

**Problem:** User input rendered as raw HTML without sanitization.

**Solution (React):** Use text content instead of raw HTML rendering. If HTML is required, sanitize with DOMPurify first.

**Solution (Hono):** Use the `html` tagged template from `hono/html` which auto-escapes interpolated values:
```typescript
import { html } from 'hono/html';
return c.html(html`<p>${userInput}</p>`);
```

### Path Traversal

**Problem:** User input used directly in file system paths without validation.

**Solution:** Resolve the path and verify it stays within the expected directory:
```typescript
import path from 'path';

const uploadsDir = path.resolve('./uploads');
const filePath = path.resolve(uploadsDir, req.params.filename);

if (!filePath.startsWith(uploadsDir)) {
  throw new Error('Invalid file path');
}
```

### SSRF (Server-Side Request Forgery)

**Problem:** User-provided URLs fetched by the server without validation.

**Solution:** Validate the URL against an allowlist and block internal addresses:
```typescript
const url = new URL(userProvidedUrl);
const blockedHosts = ['localhost', '127.0.0.1', '0.0.0.0', '169.254.169.254'];

if (blockedHosts.includes(url.hostname) || url.hostname.endsWith('.internal')) {
  throw new Error('URL not allowed');
}
if (url.protocol !== 'https:') {
  throw new Error('Only HTTPS URLs allowed');
}
```

## Cryptographic Fixes

### Weak Hashing

**Problem:** Using MD5 or SHA1 for password hashing.

**Solution:** Use Argon2 or bcrypt for password hashing:
```typescript
import { hash, verify } from '@node-rs/argon2';
const hashed = await hash(password);
```

### Insecure Randomness

**Problem:** Using `Math.random()` for security-sensitive tokens.

**Solution:** Use cryptographic randomness:
```typescript
import { randomBytes } from 'crypto';
const token = randomBytes(32).toString('hex');
```

## Verification After Fix

After applying any remediation:

1. **Re-run the scanner** that found the issue to confirm it's resolved
2. **Run tests** to ensure the fix doesn't break functionality
3. **Check for similar patterns** — the same mistake may exist elsewhere

```bash
# Re-scan after fix
/security-scan --path <affected-directory>
```
