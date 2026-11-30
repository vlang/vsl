module compute

import vsl.errors

// DevicePolicy selects how work items map to configured devices. A policy is
// always explicit: compute operations never split work implicitly.
pub enum DevicePolicy {
	single
	round_robin
	blocked
}

// DevicePolicyConfig describes how work items map to configured devices.
// Use new_device_policy to build validated configs; direct literals are
// validated by the public policy methods before any work is scheduled.
@[params]
pub struct DevicePolicyConfig {
pub:
	policy       DevicePolicy = .single
	device_count int          = 1
	device       int
}

// validate checks the invariants of a DevicePolicyConfig. It is called by every
// public policy method, so a config built directly from a literal cannot bypass
// the checks performed by new_device_policy.
pub fn (cfg DevicePolicyConfig) validate() ! {
	if cfg.device_count < 1 {
		return errors.error('device policy requires at least one device', .einval)
	}
	if cfg.device < 0 || cfg.device >= cfg.device_count {
		return errors.error('selected device is outside the configured device set', .einval)
	}
}

// new_device_policy validates an explicit device policy.
pub fn new_device_policy(policy DevicePolicy, device_count int, device int) !DevicePolicyConfig {
	cfg := DevicePolicyConfig{policy, device_count, device}
	cfg.validate() or {
		return err
	}
	return cfg
}

// partition_range splits [0, total) into `parts` contiguous ranges. Earlier
// ranges receive the extra items when the split is uneven, and every range is
// non-empty when parts <= total.
pub fn partition_range(total int, parts int) ![][]int {
	if total < 0 || parts < 1 {
		return errors.error('partition requires non-negative total and positive parts', .einval)
	}
	if parts > total && total > 0 {
		return errors.error('partition cannot have more parts than items', .einval)
	}
	if total == 0 {
		result := [][]int{len: parts, init: [0, 0]}
		return result
	}
	base := total / parts
	remainder := total % parts
	mut result := [][]int{len: parts}
	mut start := 0
	for i in 0 .. parts {
		mut width := base
		if i < remainder {
			width++
		}
		result[i] = [start, start + width]
		start += width
	}
	return result
}

// device_for maps one work item to a configured device.
pub fn (cfg DevicePolicyConfig) device_for(work_index int, total int) !int {
	cfg.validate() or {
		return err
	}
	if work_index < 0 || work_index >= total {
		return errors.error('work index is outside the workload', .einval)
	}
	match cfg.policy {
		.single {
			return cfg.device
		}
		.round_robin {
			return work_index % cfg.device_count
		}
		.blocked {
			parts := if cfg.device_count > total { total } else { cfg.device_count }
			ranges := partition_range(total, parts) or {
				return err
			}
			for device in 0 .. ranges.len {
				if work_index >= ranges[device][0] && work_index < ranges[device][1] {
					return device
				}
			}
			return cfg.device_count - 1
		}
	}
	return cfg.device
}

// assignments returns the device index for every work item, preserving order.
pub fn (cfg DevicePolicyConfig) assignments(total int) ![]int {
	cfg.validate() or {
		return err
	}
	if total < 0 {
		return errors.error('workload size must be non-negative', .einval)
	}
	mut result := []int{len: total}
	for i in 0 .. total {
		result[i] = cfg.device_for(i, total) or {
			return err
		}
	}
	return result
}

// DeviceCapability reports what a backend can actually do. It is a query only;
// it never enables multi-device execution by itself.
pub struct DeviceCapability {
pub:
	backend        string
	device_count   int
	supports_multi bool
}

// device_capability reports the device capacity advertised by a backend name.
pub fn device_capability(backend_name string, device_count int) !DeviceCapability {
	if device_count < 1 {
		return errors.error('capability query requires at least one device', .einval)
	}
	return DeviceCapability{
		backend:        backend_name
		device_count:   device_count
		supports_multi: device_count > 1
	}
}

// dispatch runs a per-item callback under an explicit device policy and gathers
// results in work-item order. The callback is invoked sequentially, which makes
// the gathering deterministic; actual multi-device execution remains opt-in work
// tracked in issue #525.
pub fn dispatch(ctx &ComputeContext, cfg DevicePolicyConfig, total int, work fn (int, int) ![]f64) ![]f64 {
	_ = ctx
	assigned := cfg.assignments(total) or {
		return err
	}
	mut gathered := [][]f64{len: total}
	for i in 0 .. total {
		gathered[i] = work(i, assigned[i]) or {
			return err
		}
	}
	mut result := []f64{}
	for chunk in gathered {
		result << chunk
	}
	return result
}
