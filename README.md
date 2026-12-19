# Blob_infra

Everything that runs the Blob system as a whole, as opposed to any one service: the full local stack, the CI workflows every repo shares, and (later) the cloud resources and Kubernetes deploy config. Why it exists and what belongs here: [ADR 0014](https://github.com/Blob-org/Blob_docs/blob/main/docs/decisions/0014-infra-repo.md).

Each service still lives in its own repo ([ADR 0008](https://github.com/Blob-org/Blob_docs/blob/main/docs/decisions/0008-repo-per-service.md)) with its code, tests, `Dockerfile` and a `compose.yaml` for working on it alone. Nothing here is needed to build or test one service.

| Folder | What | Status |
| --- | --- | --- |
| `stack/` | Start, stop and collect logs for the whole system | Phase 1 |
| `.github/workflows/reusable-*.yml` | Branch-name, PR and security checks every repo calls | Phase 1 |
| `tests/` | Tests that run the shared issue check's own script | Phase 1 |
| `terraform/` | EKS, S3 bucket rules, IAM, SES, RDS (Postgres), MSK (Kafka) | Phase 2 |
| `deploy/`, `env/` | A Helm chart per service, staging and prod values | Phase 3 |

No secret is ever committed here: this repo is public, like the service repos. Environments name their secrets; the values live in AWS and GitHub.

## Run the whole system

Check out the repos side by side:

```text
Blob_auth/  Blob_storage/  Blob_api_gateway/  Blob_frontend/  Blob_observability/  Blob_infra/
```

Then, from `Blob_infra`, with Docker and Bun installed:

```sh
./stack/up.sh                          # auth, storage, gateway, frontend
WITH_OBSERVABILITY=1 ./stack/up.sh     # plus Loki, Alloy and Grafana
./stack/logs.sh                        # every container's log in stack/logs/
./stack/down.sh                        # stop everything and delete its data
```

| Service | URL |
| --- | --- |
| Frontend | <http://localhost:5173> |
| Gateway | <http://localhost:8080> |
| Auth | <http://localhost:4000> |
| Storage | <http://localhost:3000> (S3Mock on 9090, Kafka on 9094) |
| Grafana | <http://localhost:3001> (with `WITH_OBSERVABILITY=1`) |

Each stack starts from its own repo's `compose.yaml`. Auth goes first because it creates the shared `blob-storage` network. If auth has no `.env`, `up.sh` generates throwaway signing and MFA keys.

Settings (environment variables):

- `AUTH_DIR`, `STORAGE_DIR`, `GATEWAY_DIR`, `FRONTEND_DIR`, `OBSERVABILITY_DIR`: where a repo is, if not next to this one.
- `STACK_OVERRIDES=<dir>`: adds `<dir>/<stack>.override.yaml` on top of a stack's `compose.yaml` (stacks: `auth`, `storage`, `gateway`, `frontend`, `observability`). Blob_e2e uses this for its small upload limits.
- `LOGS_DIR`: where `logs.sh` writes (default `stack/logs`).

## Shared workflows

Every repo runs the same branch-name, PR and security checks. Instead of a copy each, they call the versions here, pinned by commit:

```yaml
# .github/workflows/branch-name.yml
name: Branch name
on:
  push:
    branches-ignore: [main]
  pull_request:
permissions:
  contents: read
jobs:
  branch-name:
    uses: Blob-org/Blob_infra/.github/workflows/reusable-branch-name.yml@c1b723c08491b4fd83faef512053061e693089d8 # v1.1.0
```

```yaml
# .github/workflows/pr-checks.yml
name: PR checks
on:
  pull_request:
    types: [opened, reopened, edited, synchronize, labeled, unlabeled]
concurrency:
  group: pr-checks-${{ github.event.pull_request.number }}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  pr-checks:
    uses: Blob-org/Blob_infra/.github/workflows/reusable-pr-checks.yml@c1b723c08491b4fd83faef512053061e693089d8 # v1.1.0
    permissions:
      contents: read
      issues: read
```

```yaml
# .github/workflows/security.yml
name: Security
on:
  push:
    branches: [main]
  pull_request:
  schedule:
    - cron: "23 5 * * 1"
  workflow_dispatch:
concurrency:
  group: security-${{ github.ref }}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  security:
    uses: Blob-org/Blob_infra/.github/workflows/reusable-security.yml@c1b723c08491b4fd83faef512053061e693089d8 # v1.1.0
    with:
      image: true       # false where there is no Dockerfile (docs, observability, e2e)
      bun_audit: true   # false where there is no bun.lock (docs, observability)
      # codeql_languages: '["actions"]'  # where there's no JS/TS outside hidden folders (docs, observability)
    permissions:
      contents: read
      actions: read
      security-events: write
```

What a caller needs to know:

- **Check names change.** A called job shows up as `<caller job> / <job>`, e.g. `pr-checks / labels` instead of `labels`. Update the required status checks in each repo's branch protection when it switches over.
- **Pinned by commit.** Callers pin a commit SHA with its release in a comment (`@<sha> # v1.1.0`), as they do for every other action, so a moved tag can't change what runs in their CI. Dependabot's `github-actions` updates read the comment and open a PR in each repo when a newer release is tagged here, on their weekly run once it is 14 days old. For an urgent fix, update the pins by hand.
- **Releases.** A change here reaches no repo until it is released: merge it, then tag `v1.x.y` on `main` (`v2.0.0` for a breaking change, such as a removed input or a renamed job). The shared workflows check out nothing from this repo, so the `uses:` line is the only place a version is named.
- **Visibility.** Public repos can only call workflows in public repos, which is why this repo is public.
- **CodeQL languages.** `reusable-security.yml` scans JavaScript/TypeScript and the workflow files by default. A repo with no JS/TS outside hidden folders (Blob_docs, Blob_observability) passes `codeql_languages: '["actions"]'`, or CodeQL fails with "could not process any code".

This repo runs the same checks on itself through local callers (`branch-name.yml`, `pr-checks.yml`, `security.yml`), so a change is tested in its own PR before it is tagged.

## Working here

```sh
bun install
bun run lint && bun run typecheck && bun run test
shellcheck -x stack/*.sh
go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.12
```

CI (`ci.yml`) runs the same. PRs follow the same rules as every Blob repo: a branch named `<feat|fix|docs|chore>/<issue>-slug`, a linked open issue and a type label.
