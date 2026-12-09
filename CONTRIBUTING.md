# Contributing to VSL

Thank you for contributing to `vlang-science/vsl`. Please read this guide before writing code or opening a
pull request.

---

## Step 0 — Issue First (Mandatory Policy)

**Every new feature, refactor, API addition, or module change must be discussed in a GitHub issue
BEFORE you open a PR.**

1. Check [`ROADMAP.md`](ROADMAP.md) and [GitHub Project #1 (Vlang ML Roadmap)](https://github.com/orgs/vlang-science/projects/1) for an existing scoped issue you can claim.
2. If no issue exists, open one using
   [`feature-request.yml`](.github/ISSUE_TEMPLATE/feature-request.yml) (or `bug-report.yml` /
   `documentation.yml`) so maintainers can align on scope, API shape, and module placement.
3. **Danger.js enforcement:** the PR description must contain a closing or reference keyword
   followed by an issue, for example `Closes #123`, `Fixes #123`, `Resolves #123`, `Refs #123`,
   `Part of #123`, `owner/repo#123`, or a full issue URL. A bare `#123` (or a PR number in the
   title) does not count, and neither does text inside HTML comments. PRs without a linked issue
   fail the Danger check.

---

## Step 1 — Module Placement and Architecture

Before creating any file, read [`AGENTS.md`](AGENTS.md) and
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

- VSL is the numerical foundation. Tensors, autograd, and neural networks belong in [`vlang-science/vtl`](https://github.com/vlang-science/vtl).
- **Do not create new top-level directories or `v.mod` submodules** unless the linked issue
  explicitly approves them. Danger.js warns on every PR that adds one.
- Extend the canonical module: RNG and distributions in `dist/`, interpolation and splines in
  `poly/`, sparse formats and solvers in `la/`, root finding in `roots/`, special functions in
  `fun/`, GPU kernels in the existing backend (`cuda/`, `vulkan/`, `vcl/`) plus `compute/`
  dispatch.

---

## Step 2 — Fork and Branch Workflow (`git` + `gh`)

VSL uses `main` as its default branch.

1. Fork `vlang-science/vsl` and clone it:

```bash
gh repo fork vlang-science/vsl --clone
cd vsl
git remote -v   # origin -> your fork, upstream -> https://github.com/vlang-science/vsl.git
```

If you cloned `vlang-science/vsl` directly, rename the remotes instead:

```bash
git remote rename origin upstream
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/vsl.git
```

2. Create a topic branch from an up-to-date `upstream/main`:

```bash
git fetch upstream
git checkout -b feat/123-short-description upstream/main
```

3. Commit logical changes with Conventional Commit or area-prefixed subjects (`blas:`, `la:`,
   `ml:`, `compute:`, `cuda:`, `docs:`, `ci:`, `tests:`, `bench:`):

```bash
git commit -m "la: add sparse Cholesky factorization (#123)"
```

4. Rebase on `upstream/main`, push to your fork, and open a PR that references the issue:

```bash
git pull --rebase upstream main
git push -u origin HEAD
gh pr create --repo vlang-science/vsl --title "la: add sparse Cholesky factorization" --body "Closes #123"
```

Never push directly to `vlang-science/vsl`; push only to your fork. If your branch falls behind, rebase on
`upstream/main` instead of merging, and use `--force-with-lease` for your own topic branch only.

---

## Step 3 — Coding, Doc, and Test Standards

### Formatting and public documentation

- Format V files before committing (`v fmt -w <files>`).
- Every `pub fn`, `pub struct`, `pub interface`, `pub enum`, `pub type`, and `pub const` outside
  tests, examples, benchmarks, and C bindings must have an immediate `//` doc comment on the line
  directly above it (skipping `@[...]` attributes).

```bash
python3 tools/audit_public_docs.py --summary
# Must print: missing_public_docs=0
```

### Backends and layout

- Every `_d_<flag>.v` file called from shared code needs a paired `_notd_<flag>.v` stub with
  identical signatures so default builds compile.
- Public APIs are row-major; convert to column-major at the backend boundary (`row_to_col_major`,
  `col_to_row_major`). Document the layout of any function that takes flat slices.
- Return V errors (`!`) for invalid input instead of panicking, and validate dimensions and byte
  counts before allocation.
- Persistence and file-loading code must follow the safety bar in Section 7 of
  [`AGENTS.md`](AGENTS.md).

### Test conventions (avoid the `or { return }` trap)

- Tests live next to the module as `*_test.v`. Use tolerances for floating-point assertions.
- Register new test directories in `bin/test-windows` (`portable_packages` or
  `excluded_test_dirs`), then run `./bin/test-windows --check` from the directory that contains
  the `vsl` checkout.
- **Never chain several `or { return }` blocks inside one `fn test_*`.** The first early `return`
  silently skips every assertion after it:

```v ignore
// BAD: the second call is unreachable when the first one errors
fn test_bad() {
	_ = parse_shape([]) or { return }
	_ = parse_shape([-1]) or { return }
}

// GOOD: one failure mode per test function
fn test_parse_shape_rejects_empty() {
	if _ := parse_shape([]) {
		assert false, 'expected an error for an empty shape'
	}
}

fn test_parse_shape_rejects_negative() {
	if _ := parse_shape([-1]) {
		assert false, 'expected an error for a negative dimension'
	}
}
```

### Benchmarks

Never time `v run`. Compile with `-prod` (`-no-prod-options -cflags -O3 -cflags -fno-lto` on
Linux), run the binary separately, pin `OPENBLAS_NUM_THREADS`, `OMP_NUM_THREADS`, and `VJOBS`,
warm up outside the timed loop, and include hardware, flags, and before/after numbers in your PR.

---

## Step 4 — Local Verification Before Opening a PR

V compiler runs can use several GiB of memory. Check that no other V process is running, run
commands one at a time, and cap resources with `systemd-run` from the directory that contains your
`vsl` checkout (for example `~/.vmodules`):

```bash
# 1. Confirm no other V process is running
pgrep -a -x v || true

# 2. Run a targeted package test under a 2 GiB cap
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc test ./vsl/blas/

# 3. Formatting and Markdown checks on files you changed
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc fmt -verify ./vsl/la/blas.v
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc check-md -hide-warnings ./vsl/CONTRIBUTING.md

# 4. Repository gates
cd "$HOME/.vmodules/vsl"
python3 tools/audit_public_docs.py --summary
./bin/test-windows --check
bash -n bin/test bin/test-windows
node --test .github/danger/dangerfile.test.mjs   # only when touching Danger files
```

On macOS or machines without `systemd-run`, run the same `v` commands directly, but still
serialize them. `./bin/test` runs the full suite and examples (see [`README.md`](README.md));
prefer targeted package tests locally and let CI run the matrix. Fix failing CI jobs by pushing
more commits to your topic branch.

---

## CUDA Backend Development

VSL supports GPU acceleration through NVIDIA CUDA (cuBLAS and cuDNN). See
[`cuda/README.md`](cuda/README.md) for architecture and status, and
[ADR-001](docs/adr/ADR-001-multi-backend-gpu-compute-vsl.md) for the decision record.

```sh
# Arch Linux setup: driver, CUDA Toolkit (includes cuBLAS) and cuDNN
sudo pacman -S nvidia nvidia-utils cuda cudnn
nvcc --version && nvidia-smi

# Build and test with the CUDA backend
v -d cuda run your_app.v
./bin/test --use-cuda
v -d cuda vet .
```

New CUDA contributions must keep the CPU fallback working, provide paired `_d_cuda` / `_notd_cuda`
files, and add scoped numerical validation.

---

## Commit and PR Hygiene Summary

- Write commits, PR titles and bodies, issues, and docs in English.
- Keep PRs focused; Danger.js warns above 800 changed lines or 20 files, and when `.v` sources
  change without a `*_test.v` file.
- Fill in every section of [`.github/PULL_REQUEST_TEMPLATE.md`](.github/PULL_REQUEST_TEMPLATE.md).
