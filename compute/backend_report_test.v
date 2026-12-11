module compute

fn test_probe_default_compute_environment_reports_honest_cpu_and_unverified_gpu() {
	report := probe_default_compute_environment()
	assert report.cpu.logical_cpus >= 1
	assert report.cpu.arch != ''
	assert report.backends.len == 4

	mut saw_cpu := false
	for b in report.backends {
		if b.backend == .cpu {
			saw_cpu = true
			assert b.compiled_in
			assert b.runtime_verified
			assert b.maturity == .stable
		} else {
			// GPU backends without hardware verification must never report runtime_verified == true
			assert !b.runtime_verified
			assert b.maturity in [BackendMaturity.experimental, .hardware_unverified]
		}
	}
	assert saw_cpu

	text := format_compute_environment_report(report)
	assert text.contains('cpu: compiled_in=true, runtime_verified=true, maturity=stable')
}

fn test_probe_strict_context_reports_no_silent_fallback() {
	mut ctx := new_context(.vulkan)
	ctx.with_strict(true)
	report := probe_compute_environment(ctx)
	assert report.strict
	assert report.active_default == .vulkan
	for b in report.backends {
		if b.backend != .cpu {
			assert b.fallback_target == 'none (strict)'
		}
	}
}
