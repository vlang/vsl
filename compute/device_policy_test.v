module compute

import math

fn test_partition_range_boundaries() {
	assert partition_range(10, 3)! == [[0, 4], [4, 7], [7, 10]]
	assert partition_range(6, 3)! == [[0, 2], [2, 4], [4, 6]]
	assert partition_range(5, 5)! == [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5]]
	assert partition_range(1, 1)! == [[0, 1]]
	assert partition_range(0, 1)! == [[0, 0]]

	ranges := partition_range(23, 4)!
	mut total_covered := 0
	for range in ranges {
		assert range[1] > range[0]
		total_covered += range[1] - range[0]
	}
	assert total_covered == 23
	partition_range(3, 4) or {
		return
	}
	assert false, 'expected more parts than items to be rejected'
}

fn test_single_device_policy() {
	config := new_device_policy(.single, 4, 2) or {
		assert false, 'policy creation failed'
		return
	}
	assert config.assignments(6)! == [2, 2, 2, 2, 2, 2]
}

fn test_round_robin_policy() {
	config := new_device_policy(.round_robin, 3, 0)!
	assert config.assignments(8)! == [0, 1, 2, 0, 1, 2, 0, 1]
}

fn test_blocked_policy() {
	config := new_device_policy(.blocked, 3, 0)!
	assert config.assignments(10)! == [0, 0, 0, 0, 1, 1, 1, 2, 2, 2]
}

fn test_device_policy_rejects_zero_devices() {
	new_device_policy(.single, 0, 0) or {
		return
	}
	assert false, 'expected zero devices to be rejected'
}

fn test_device_policy_rejects_out_of_range_device() {
	new_device_policy(.single, 2, 3) or {
		return
	}
	assert false, 'expected an out-of-range device to be rejected'
}

// The next tests bypass new_device_policy on purpose: a direct public literal
// must not reach `work_index % cfg.device_count` and panic.
fn zero_device_count_literal() DevicePolicyConfig {
	return DevicePolicyConfig{
		policy:       .round_robin
		device_count: 0
		device:       0
	}
}

fn out_of_range_device_literal() DevicePolicyConfig {
	return DevicePolicyConfig{
		policy:       .single
		device_count: 2
		device:       5
	}
}

fn test_zero_device_count_literal_fails_validate() {
	zero_device_count_literal().validate() or {
		return
	}
	assert false, 'expected a zero device_count literal to be rejected'
}

fn test_zero_device_count_literal_fails_assignments() {
	zero_device_count_literal().assignments(3) or {
		return
	}
	assert false, 'expected assignments to reject a zero device_count literal'
}

fn test_zero_device_count_literal_fails_dispatch() {
	ctx := new_context(.cpu)
	dispatch(ctx, zero_device_count_literal(), 3, fn (_ int, _ int) ![]f64 {
		return [f64(0.0)]
	}) or {
		return
	}
	assert false, 'expected dispatch to reject a zero device_count literal'
}

fn test_out_of_range_device_literal_fails_validate() {
	out_of_range_device_literal().validate() or {
		return
	}
	assert false, 'expected an out-of-range device literal to be rejected'
}

fn test_out_of_range_device_literal_fails_assignments() {
	out_of_range_device_literal().assignments(3) or {
		return
	}
	assert false, 'expected assignments to reject an out-of-range device literal'
}

fn test_out_of_range_device_literal_fails_device_for() {
	out_of_range_device_literal().device_for(0, 3) or {
		return
	}
	assert false, 'expected device_for to reject an out-of-range device literal'
}

fn test_direct_literal_valid_config_still_works() {
	cfg := DevicePolicyConfig{
		policy:       .round_robin
		device_count: 3
		device:       0
	}
	assert cfg.assignments(6)! == [0, 1, 2, 0, 1, 2]
}

fn test_device_capability_query() {
	cpu := new_cpu_backend()
	capability := device_capability(cpu.name(), 1) or {
		assert false, 'capability query failed'
		return
	}
	assert capability.backend == cpu.name()
	assert capability.device_count == 1
	assert !capability.supports_multi
	multi := device_capability('fake', 4)!
	assert multi.supports_multi
}

fn test_dispatch_gathers_in_work_order() {
	ctx := new_context(.cpu)
	config := new_device_policy(.round_robin, 2, 0)!
	mut observed_devices := []int{len: 5}
	result := dispatch(ctx, config, 5, fn [mut observed_devices] (work_index int, device int) ![]f64 {
		observed_devices[work_index] = device
		return [f64(work_index) * 2.0]
	}) or {
		assert false, 'dispatch failed: ${err}'
		return
	}
	assert result == [f64(0.0), 2.0, 4.0, 6.0, 8.0]
	assert observed_devices == [0, 1, 0, 1, 0]
}

fn test_dispatch_reports_callback_errors() {
	ctx := new_context(.cpu)
	config := new_device_policy(.single, 1, 0)!
	dispatch(ctx, config, 3, fn (_ int, _ int) ![]f64 {
		return error('callback failed')
	}) or {
		assert math.abs(1.0 - 1.0) < 1e-12
		return
	}
	assert false, 'expected a callback error to propagate'
}
