# Maintainers & Maintenance Model

This document defines ownership, triage and review SLAs, release cadence, and CI cost model for
`vlang-science/vsl` (`ADR-005`).

## Ownership & Governance

- **Organization:** [Vlang Science](https://github.com/vlang-science)
- **Primary Module:** `vsl` (BLAS, LAPACK, linear algebra, ODEs, FFT, stats, ML, compute)
- **Maintainer Team:** `@vlang-science/maintainers` (lead: `@ulises-jeremias`)

## Triage & Review SLA

| Activity | Target SLA | Notes |
|---|---|---|
| Security / persistence reports | 72 hours initial ack | Private advisory (`SECURITY.md`) |
| Bug reports & regressions | 5 business days | Must include minimal V reproduction |
| Pull request first review | 7 business days | Link an issue (`Closes`/`Refs #n`) |
| `vsl`/`vtl` lockstep releases | Coordinated `v<version>` tags | Paired with `vlang-science/vtl` |

## Release Cadence

- **Versioning:** Semantic Versioning (`v0.2.0-beta.6`, ...) synchronized in lockstep with
  [`vlang-science/vtl`](https://github.com/vlang-science/vtl).
- **Dependencies:** `vsl` keeps `dependencies: []` in `v.mod`.
- **CI Runners:** GitHub-hosted `ubuntu-24.04` / `ubuntu-22.04` / `macos` / `windows` runners
  executing `./bin/test`, `V Lint Gate`, `MegaLinter`, and `Danger PR checks`; optional GPU suites
  run on self-hosted runners.
