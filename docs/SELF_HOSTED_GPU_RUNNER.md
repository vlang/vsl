# Self-hosted GPU runner (RTX 3060)

Owner guide for registering the GPU machine so `.github/workflows/benchmark-gpu.yml` can run
the CUDA benchmark suite (vlang-science/vsl#528). Hosted runners have no GPU, so the CPU workflow
`benchmark-matrix.yml` records the `cuda` suite as `skipped`.

## Prerequisites

- NVIDIA driver working (`nvidia-smi -L` lists the RTX 3060) and the CUDA toolkit installed.
- `git`, `gcc`, `python3` with `venv`, and the BLAS/LAPACK/GSL development packages.
- A dedicated unprivileged user, for example `gh-runner`, with no sudo rights and no access
  to personal files or credentials.

## Register the runner

1. In the repository (or organization) go to Settings, Actions, Runners, New self-hosted
   runner, Linux x64. Copy the download commands and the one-time registration token.
2. As the unprivileged user, follow the official `actions/runner` steps:

   ```sh
   mkdir -p ~/actions-runner && cd ~/actions-runner
   # download and extract the tarball exactly as shown on the GitHub page, then:
   ./config.sh --url https://github.com/vlang-science/vsl --token <TOKEN> \
     --name rtx3060 --labels gpu,cuda --work _work --unattended
   ```

   The default labels `self-hosted,linux,x64` are added automatically, so the job's
   `runs-on: [self-hosted, linux, x64, gpu, cuda]` matches. For an organization runner use
   `--url https://github.com/vlang` and restrict it to this repository with a runner group.
3. Run it as a systemd user service (enable lingering once with
   `loginctl enable-linger gh-runner`). Create `~/.config/systemd/user/gh-runner.service`:

   ```ini
   [Service]
   WorkingDirectory=%h/actions-runner
   ExecStart=%h/actions-runner/run.sh
   Restart=on-failure
   MemoryHigh=6G
   MemoryMax=8G
   MemorySwapMax=0
   CPUQuota=200%

   [Install]
   WantedBy=default.target
   ```

   Then `systemctl --user daemon-reload && systemctl --user enable --now gh-runner`.

### Memory limit tradeoff

The local V policy is 2 GiB with no swap, which is enough for compiling and unit tests. The
CUDA benchmarks allocate large host buffers and compile with `-prod`, so the example above
uses 6 to 8 GiB. A lower cap protects the desktop but can OOM-kill the run and distort
timings; a higher cap is safer for results but can starve the machine. Pick the largest value
you can spare, and use `--quick` (smaller sizes) if you must stay near 2 GiB. Timings are only
comparable when nothing else uses the GPU, so avoid gaming or rendering during a run.

## Security notes

- The GPU workflow is `workflow_dispatch` only. Never add `pull_request`,
  `pull_request_target`, `push` or `schedule` triggers: anyone who can open a PR could
  otherwise run code on your machine.
- In Settings, Actions, General set "Fork pull request workflows from outside collaborators"
  to "Require approval for all outside collaborators".
- Keep the runner user unprivileged, keep tokens out of its environment, and prefer a
  runner group limited to this repository. Only dispatch from `main` or a reviewed ref.
- Workflow permissions are `contents: read`; checkout uses `persist-credentials: false`.

## Dispatch the job

```sh
gh workflow run benchmark-gpu.yml -R vlang-science/vsl --ref main -f quick=false
gh run list -R vlang-science/vsl --workflow benchmark-gpu.yml --limit 1
gh run download <run-id> -R vlang-science/vsl -n benchmark-matrix-cuda
```

The job fails immediately with a clear message when `nvidia-smi` is missing or reports no GPU.
The Markdown table is also appended to the run summary.
