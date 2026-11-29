module main

import vsl.interpolate

fn report(name string, curve interpolate.Interpolator) {
	at_half := curve.eval(0.5) or {
		eprintln('${name}: eval failed: ${err}')
		return
	}
	slope := curve.derivative(0.5) or {
		eprintln('${name}: derivative failed: ${err}')
		return
	}
	area := curve.integral(0.0, 3.0) or {
		eprintln('${name}: integral failed: ${err}')
		return
	}
	println("${name}: f(0.5)=${at_half:.8f}, f'(0.5)=${slope:.8f}, integral[0,3]=${area:.8f}")
}

fn main() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 4.0, 9.0]

	mut linear := interpolate.LinearInterpolator.new(x, y) or {
		eprintln('linear construction failed: ${err}')
		return
	}
	report('linear', &linear)

	mut natural := interpolate.CubicSpline.new(x, y, .natural, 0.0, 0.0) or {
		eprintln('natural spline failed: ${err}')
		return
	}
	report('natural spline', &natural)

	mut clamped := interpolate.CubicSpline.new(x, y, .clamped, 0.0, 6.0) or {
		eprintln('clamped spline failed: ${err}')
		return
	}
	report('clamped spline', &clamped)

	mut pchip := interpolate.PchipInterpolator.new(x, y) or {
		eprintln('PCHIP failed: ${err}')
		return
	}
	report('PCHIP', &pchip)
}
