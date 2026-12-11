module compute

import os
import runtime
import strings

// BackendMaturity reports the verified readiness tier of a compute backend.
pub enum BackendMaturity {
	stable
	beta
	experimental
	hardware_unverified
	planned
}

// CpuSimdCapabilities reports host CPU architecture and detected SIMD/BLAS capabilities.
pub struct CpuSimdCapabilities {
pub:
	arch            string
	logical_cpus    int
	has_sse42       bool
	has_avx         bool
	has_avx2        bool
	has_fma         bool
	has_neon        bool
	cblas_enabled   bool
	lapacke_enabled bool
}

// BackendCapabilityReport records compile-time availability, runtime verification, maturity tier, and fallback policy for a backend.
pub struct BackendCapabilityReport {
pub:
	backend          Backend
	name             string
	compiled_in      bool
	runtime_verified bool
	maturity         BackendMaturity
	fallback_target  string
	detail           string
}

// ComputeEnvironmentReport captures the honest hardware/compiler capability matrix for the local host and active `ComputeContext`.
pub struct ComputeEnvironmentReport {
pub:
	cpu            CpuSimdCapabilities
	active_default Backend
	strict         bool
	backends       []BackendCapabilityReport
}

fn cpu_arch_name() string {
	$if amd64 || x86_64 {
		return 'x86_64'
	} $else $if arm64 || aarch64 {
		return 'arm64'
	} $else {
		return 'other'
	}
}

fn detect_linux_cpu_flags() map[string]bool {
	mut flags := map[string]bool{}
	$if linux {
		content := os.read_file('/proc/cpuinfo') or { return flags }
		for line in content.split_into_lines() {
			if line.starts_with('flags') || line.starts_with('Features') {
				if idx := line.index(':') {
					for tok in line[idx + 1..].fields() {
						flags[tok.to_lower()] = true
					}
					break
				}
			}
		}
	}
	return flags
}

// probe_cpu_simd_capabilities inspects host CPU SIMD flags and compile-time BLAS/LAPACK bindings without assuming unverified extensions.
pub fn probe_cpu_simd_capabilities() CpuSimdCapabilities {
	flags := detect_linux_cpu_flags()
	arch := cpu_arch_name()
	cblas := $if vsl_blas_cblas ?|| vsl_blas_generic_cblas ? { true } $else { false }
	lapacke := $if vsl_lapack_lapacke ? { true } $else { false }
	return CpuSimdCapabilities{
		arch:            arch
		logical_cpus:    runtime.nr_cpus()
		has_sse42:       flags['sse4_2']
		has_avx:         flags['avx']
		has_avx2:        flags['avx2']
		has_fma:         flags['fma']
		has_neon:        arch == 'arm64' || flags['asimd'] || flags['neon']
		cblas_enabled:   cblas
		lapacke_enabled: lapacke
	}
}

// probe_compute_environment inspects compiled backends, runtime device attachment on `ctx`, and honest maturity/fallback tiers.
// GPU backends without verified device execution are explicitly marked `.hardware_unverified` and never advertised as verified on CPU.
pub fn probe_compute_environment(ctx &ComputeContext) ComputeEnvironmentReport {
	cpu_caps := probe_cpu_simd_capabilities()
	fallback := if ctx.strict { 'none (strict)' } else { 'cpu' }

	cuda_compiled := $if cuda ? { true } $else { false }
	vulkan_compiled := $if vulkan ? { true } $else { false }
	vcl_compiled := $if vcl ?|| vsl_vcl_dlopencl ? { true } $else { false }

	cuda_attached := cuda_compiled && !isnil(ctx.cuda_device)
	vulkan_attached := vulkan_compiled && !isnil(ctx.vulkan_device)
	vcl_attached := vcl_compiled && !isnil(ctx.vcl_device)

	cpu_detail := if cpu_caps.has_avx2 && cpu_caps.has_fma {
		'Pure-V CPU verified; runtime AVX2+FMA dispatch available'
	} else {
		'Pure-V CPU verified; portable scalar loop fallback'
	}

	reports := [
		BackendCapabilityReport{
			backend:          .cpu
			name:             'cpu'
			compiled_in:      true
			runtime_verified: true
			maturity:         .stable
			fallback_target:  'self'
			detail:           cpu_detail
		},
		BackendCapabilityReport{
			backend:          .cuda
			name:             'cuda'
			compiled_in:      cuda_compiled
			runtime_verified: false
			maturity:         if cuda_attached { .experimental } else { .hardware_unverified }
			fallback_target:  fallback
			detail:           if cuda_compiled {
				if cuda_attached {
					'compiled with -d cuda; device handle attached (unverified kernel execution)'
				} else {
					'compiled with -d cuda; hardware-unverified (no verified CUDA device)'
				}
			} else {
				'not compiled (requires -d cuda); hardware-unverified'
			}
		},
		BackendCapabilityReport{
			backend:          .vulkan
			name:             'vulkan'
			compiled_in:      vulkan_compiled
			runtime_verified: false
			maturity:         if vulkan_attached { .experimental } else { .hardware_unverified }
			fallback_target:  fallback
			detail:           if vulkan_compiled {
				if vulkan_attached {
					'compiled with -d vulkan; device handle attached (unverified shader execution)'
				} else {
					'compiled with -d vulkan; hardware-unverified (no verified Vulkan device)'
				}
			} else {
				'not compiled (requires -d vulkan); hardware-unverified'
			}
		},
		BackendCapabilityReport{
			backend:          .vcl
			name:             'vcl'
			compiled_in:      vcl_compiled
			runtime_verified: false
			maturity:         if vcl_attached { .experimental } else { .hardware_unverified }
			fallback_target:  fallback
			detail:           if vcl_compiled {
				if vcl_attached {
					'compiled with OpenCL/VCL; device handle attached (unverified kernel execution)'
				} else {
					'compiled with OpenCL/VCL; hardware-unverified (no verified OpenCL device)'
				}
			} else {
				'not compiled (requires -d vcl or -d vsl_vcl_dlopencl); hardware-unverified'
			}
		},
	]

	return ComputeEnvironmentReport{
		cpu:            cpu_caps
		active_default: ctx.select_backend()
		strict:         ctx.strict
		backends:       reports
	}
}

// probe_default_compute_environment probes the default `.auto` `ComputeContext`.
pub fn probe_default_compute_environment() ComputeEnvironmentReport {
	ctx := new_context(.auto)
	return probe_compute_environment(ctx)
}

// format_compute_environment_report renders a human-readable maturity and hardware verification summary.
pub fn format_compute_environment_report(report ComputeEnvironmentReport) string {
	mut sb := strings.new_builder(512)
	sb.writeln('VSL Compute Environment Report')
	sb.writeln('  CPU arch=${report.cpu.arch}, logical_cpus=${report.cpu.logical_cpus}, avx2=${report.cpu.has_avx2}, fma=${report.cpu.has_fma}, sse4_2=${report.cpu.has_sse42}, cblas=${report.cpu.cblas_enabled}, lapacke=${report.cpu.lapacke_enabled}')
	sb.writeln('  Active default backend=${report.active_default}, strict=${report.strict}')
	for b in report.backends {
		sb.writeln('  - ${b.name}: compiled_in=${b.compiled_in}, runtime_verified=${b.runtime_verified}, maturity=${b.maturity}, fallback=${b.fallback_target} (${b.detail})')
	}
	return sb.str()
}
