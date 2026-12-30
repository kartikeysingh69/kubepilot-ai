# Troubleshooting Log

Real blockers and how we diagnosed/fixed them — logged honestly as we build KubePilot AI.

## 2026-12-30 — Phase 6: GitHub Actions runs stuck in `Queued`

**Symptom:**
- After opening and merging PR #1 (`feature/ci` → `main` at `815ea91`), both runs stayed `Queued` for 15+ minutes:
  - `CI #1` (PR #1): `https://github.com/kartikeysingh69/kubepilot-ai/actions/runs/52799450923`
  - `CI #2` (`main`): `https://github.com/kartikeysingh69/kubepilot-ai/actions/runs/52799476147`
- Clicking inside `pytest` showed:
  ```
  Evaluating test.if
  Evaluating: success()
  Result: true
  Requested labels: ubuntu-latest
  Job defined at: kartikeysingh69/kubepilot-ai/.github/workflows/ci.yml@refs/heads/main
  Waiting for a runner to pick up this job...
  ```

**What was verified:**
- Workflow YAML syntax is valid (`pytest`, `gitleaks`, `docker-build-and-trivy`), zero errors.
- `githubstatus.com` reported `Actions: operational`.
- All 3 gates were verified locally (`pytest` 6/6 passed, `gitleaks` 14 commits / no leaks, `trivy` 0 fixable CRITICAL/HIGH on Debian 13.8 + Python packages) — see `docs/phase-6-verify.txt`.
- Unauthenticated GitHub API temporarily hit 60 req/hr limit (`403 rate limit exceeded`).
- Browser automation could not cancel/re-run because Chrome's `"Allow remote debugging?"` prompt timed out.

**Next actions to try:**
1. Cancel the stale queued runs (`CI #1`, `CI #2`) in GitHub UI and click **Re-run all jobs** on `CI #2`.
2. If still stuck, check `https://github.com/settings/billing` or GitHub email/account notices for any Actions runner hold.
3. Optional test: pin `runs-on: ubuntu-24.04` instead of `ubuntu-latest`.
4. Once green, enable Branch Protection on `main` (require `pytest`, `gitleaks`, `docker-build-and-trivy`), push a failing-test PR to capture the blocked-PR screenshot in `docs/`, then fix/close it.
