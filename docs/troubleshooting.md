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

**Resolution (2026-12-31):**
- Resolved! GitHub's `ubuntu-24.04` runner picked up `CI #4` (`e55105f`) and **all 3 jobs passed green**:
  - `pytest` — success
  - `gitleaks` — success
  - `docker-build-and-trivy` — success
  - URL: `https://github.com/kartikeysingh69/kubepilot-ai/actions/runs/52803822313`
- Lesson: pinning `ubuntu-24.04` works cleanly, and occasional GitHub-hosted runner queue delays clear on their own without weakening CI gates.

**Remaining Phase 6 proof:**
- Enable Branch Protection on `main` (require `pytest`, `gitleaks`, `docker-build-and-trivy`).
- Open failing-test PR from `test/ci-gate-proof`, capture blocked-PR screenshot in `docs/phase-6-blocked-pr.png`, then close/delete the test branch.

## 2027-01-01 — Phase 12: GitHub OIDC `Not authorized to perform sts:AssumeRoleWithWebIdentity`

**Symptom:**
- `AWS OIDC Identity Check` (run `53180634561`) failed at `aws-actions/configure-aws-credentials@v6`:
  `Could not assume role with OIDC: Not authorized to perform sts:AssumeRoleWithWebIdentity`

**Root cause (diagnosed via AWS CloudTrail `ap-south-1`):**
- `aws cloudtrail lookup-events --region ap-south-1 --lookup-attributes AttributeKey=EventName,AttributeValue=AssumeRoleWithWebIdentity` showed the exact `sub` claim GitHub sent:
  `repo:kartikeysingh69@299786174/kubepilot-ai@1513494822:ref:refs/heads/main`
- GitHub embeds immutable numeric owner/repo IDs (`@<owner_id>`, `@<repo_id>`) to block username/repo-rename impersonation attacks. Our trust policy expected the legacy string without IDs.

**Fix (committed; pending re-apply once AWS resumes):**
- Updated `terraform/github_oidc.tf` and `terraform/variables.tf` (`github_oidc_subject`) to match the exact immutable ID-pinned claim with `StringEquals`.
- Gated `.github/workflows/oidc-check.yml` behind `workflow_dispatch` / `vars.AWS_ACTIVE == 'true'` while the AWS Free plan account is paused.
