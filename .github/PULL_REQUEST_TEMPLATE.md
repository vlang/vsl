## Linked Issue
<!--
Required by Danger.js: a closing/reference keyword followed by the issue, on its own line.
Accepted: Closes|Fixes|Resolves|Refs|Part of + #123, owner/repo#123, or a full issue URL.
A bare #123 or a PR number in the title does not count. Text in HTML comments is ignored.
-->
Closes #

## Summary
<!-- Describe what this PR changes and why; link ROADMAP.md / Project #1 context. -->

## Architecture & Module Placement
- [ ] This change fits into canonical existing modules documented in `AGENTS.md` and
  `docs/ARCHITECTURE.md` (no unnecessary new top-level directories or submodules).
- [ ] Tensors, autograd, and neural-network code belong in `vlang-science/vtl`, not here.
- [ ] Paired `_d_*` / `_notd_*` stubs remain synchronized (if touching conditional backend code).
- [ ] Row-major public API and column-major backend conversions are preserved (if touching
  `blas/`, `compute/`, or GPU backends).

## Verification Checklist
- [ ] `v fmt -verify` passes on changed `.v` files
- [ ] `python3 tools/audit_public_docs.py --summary` reports `missing_public_docs=0`
- [ ] Targeted `v test` for touched packages passes locally (no chained `or { return }` blocks in
  one `fn test_*`)
- [ ] New test directories are registered in `bin/test-windows` (`./bin/test-windows --check`)
- [ ] `v check-md -hide-warnings` passes on modified Markdown files
- [ ] Benchmark evidence attached for performance-sensitive changes (command, hardware, flags,
  before/after)
