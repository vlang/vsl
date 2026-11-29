module main

import vsl.compute

fn main() {
	policies := [compute.DevicePolicy.single, .round_robin, .blocked]
	for policy in policies {
		config := compute.new_device_policy(policy, 4, 1) or {
			eprintln('policy creation failed: ${err}')
			return
		}
		println('policy=${policy}, devices=4, assignments=${config.assignments(12)!}')
	}

	println('partitions(23, 4)=${compute.partition_range(23, 4)!}')

	capability := compute.device_capability('cpu', 1) or {
		eprintln('capability query failed: ${err}')
		return
	}
	println('capability: backend=${capability.backend}, devices=${capability.device_count}, ' +
		'multi=${capability.supports_multi}')
}
