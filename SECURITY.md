# SECURITY.md — Security Policy

> **FILE STATUS & PRIORITY:**
> This file is **read-only to the AI agent** (maintainer-maintained only) and sits at **Rule Priority #1**. If a task conflicts with this policy, security rules take precedence.

## 1. Security Scope & Contacts (User-Maintained)

* **Security Contact:** `[security@yourdomain.com / GitHub Security Advisories URL]`

* **Expected Response Time:** `[e.g., Within 48 hours]`

* **Supported Versions:**

  | Version | Supported | 
  | ----- | ----- | 
  | `[e.g., 1.x]` | Yes | 
  | `[e.g., < 1.0]` | No | 

## 2. Reporting a Vulnerability

* **Do not** open public GitHub issues, pull requests, or forum posts for suspected security vulnerabilities.

* Report privately via the **Security Contact** above with:

  1. Description of the vulnerability and affected component/file.

  2. Minimal reproduction steps or proof of concept (PoC).

  3. Potential impact and any suggested remediation.

* Please allow reasonable time for investigation and patching before public disclosure.

## 3. Disclosure & Response Process

1. **Acknowledgment:** The maintainer will acknowledge receipt of your report within the expected response time.

2. **Investigation & Fix:** The issue will be reproduced, assessed for severity, and patched privately.

3. **Release & Credit:** Once a patch is released, a security advisory may be published with credit to the reporter (unless anonymity is requested).

## 4. Security Best Practices for Contributors

* Never commit secrets, API keys, tokens, passwords, or `.env` files to the repository—use `.env.example` for placeholder templates.

* Keep dependencies up to date and verify package authenticity before adding new dependencies.

* Ensure sensitive endpoints enforce proper authentication, authorization, and server-side input validation.

## 5. AI Agent Security Rules (Mandatory)

### 5.1 File Authority & Precedence
- `SECURITY.md` and `AGENTS.md` are read-only to the AI agent; only the human maintainer may edit them.
- If a task conflicts with this policy, security requirements take precedence: the agent must stop and ask before proceeding.

### 5.2 Secrets & Sensitive Data
- Never read, print in chat, log, commit, or hardcode real secrets (`.env`, API keys, tokens, passwords, private keys, certificates, machine or user identifiers).
- Reading non-secret templates (e.g., `.env.example`) to verify variable names is permitted.
- On accidental exposure: stop immediately, alert the maintainer, recommend rotation, and remove the secret from tracked files and logs.

### 5.3 Destructive & Privileged Operations
- Never run cleanup or deletion commands against real user/system paths during development. Use dry-run, temporary fixtures, or a disposable VM.
- Commands that request Administrator/UAC elevation, modify services, registry, event logs, or permanently delete files require explicit maintainer approval before being added to generated output.
- Generated cleanup scripts must default to safe behavior: dry-run preview available, explicit confirmation, and a restore point before permanent deletion.
- No generated command may bypass the generator's safety options (dry-run, selected-options-only, target validation).

### 5.4 Generated Code & Injection Safety
- Treat every user-supplied value (folder paths, filenames, free text) as untrusted input.
- Validate or escape before interpolation into generated `.bat`, `cmd`, or PowerShell: reject or encode `" & | < > ^ % !` and CR/LF, and reject path traversal (`..`) and protected system roots.
- Never interpolate untrusted data into `del`/`rd`, `reg`, `echo` redirections, or PowerShell `-Command` without correct quoting rules.
- Verify generated artifacts (syntax check + dry-run output) before shipping.

### 5.5 Dependencies & Supply Chain
- Verify package/asset name, publisher, and latest stable version before adding or upgrading dependencies.
- Do not load third-party scripts or styles from a CDN without integrity verification (SRI) or self-hosting; never run unverified remote install scripts (`curl ... | sh`).
- Adding, replacing, or removing core dependencies requires explicit approval.

### 5.6 Data, Network & Privacy
- Do not send source code, configs, logs, or user data to unapproved external services.
- The tool must work offline with no hidden telemetry or analytics calls.
- Do not weaken security headers, TLS, firewall, sandbox/container privileges, or CI/CD permissions.

### 5.7 Error Handling & Honest Reporting
- Never suppress errors to make output look successful; surface failures, exit codes, and skipped targets.
- Do not expose stack traces, internal paths, or environment details beyond what the report needs.
- Never fabricate test results. A task is complete only after verification.

### 5.8 Pre-Completion Security Checklist
Before marking any change complete:
1. No secrets or credentials in staged files, logs, or generated output.
2. Destructive commands are gated by dry-run/confirmation and target validation.
3. All untrusted input is escaped in generated scripts.
4. Dependency/CDN integrity verified; no new remote install scripts.
5. Two-stage testing done: unit/edge cases first, then regression.