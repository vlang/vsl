"""Unit tests for run_matrix.py (parsing, pairing, skip and mismatch handling)."""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_matrix as rm  # noqa: E402


def ok(case, impl, median, **extra):
    record = {"suite": "s", "case": case, "impl": impl, "status": "ok", "median_ms": median}
    record.update(extra)
    return record


class ParsingTest(unittest.TestCase):
    def test_parse_records_ignores_other_lines(self):
        text = 'header\nVSLBENCH {"suite":"a","case":"b","impl":"vsl"}\nVSLBENCH not-json\n'
        self.assertEqual(rm.parse_records(text), [{"suite": "a", "case": "b", "impl": "vsl"}])

    def test_parse_blas_converts_units(self):
        text = "ddot                           | n=100          | 1.50 μs         | checksum=3.0\n"
        rows = rm.parse_blas(text)
        self.assertEqual(rows[0]["case"], "ddot_n=100")
        self.assertAlmostEqual(rows[0]["mean_ms"], 0.0015)
        self.assertEqual(rows[0]["checksum"], 3.0)

    def test_parse_numpy_pipe_pairs_v_and_numpy_rows(self):
        v_rows, _ = rm.parse_numpy_pipe("gemm | 128x128 | 1.5 | 2.8\n", "matmul", {"gemm": "gemm"})
        _, ref_rows = rm.parse_numpy_pipe("numpy gemm 128x128 | 2.50 ms | 1.7 GFLOPS\n", "matmul", {"gemm": "gemm"})
        self.assertEqual(v_rows[0]["case"], ref_rows[0]["case"])
        self.assertEqual(ref_rows[0]["gflops"], 1.7)

    def test_parse_lapack_row(self):
        rows = rm.parse_lapack("dgesv 64x64 | median 0.123 ms | checksum 1.5\n", "lapack", "vsl")
        self.assertEqual(rows[0]["median_ms"], 0.123)

    def test_parse_fft_selects_titled_table(self):
        text = "VSL PocketFFT real f64 forward transform\nsize,iterations,mean_us\n256,100,5.0\n"
        rows = rm.parse_fft(text, "VSL PocketFFT real f64", "vsl")
        self.assertAlmostEqual(rows[0]["mean_ms"], 0.005)


class PairingTest(unittest.TestCase):
    def test_ratio_is_reference_over_primary(self):
        result = rm.build_result("c", {"vsl": ok("c", "vsl", 2.0), "numpy": ok("c", "numpy", 6.0)}, "vsl")
        self.assertEqual(result["status"], "pass")
        self.assertAlmostEqual(result["numpy_over_vsl"], 3.0)
        self.assertEqual(result["ratio_statistic"], "median")

    def test_mismatching_outputs_withhold_ratio_and_fail(self):
        primary = ok("c", "vsl", 2.0, check_x=[1.0, 2.0], check_tol_abs=1e-9)
        other = ok("c", "numpy", 6.0, check_x=[1.0, 2.5])
        result = rm.build_result("c", {"vsl": primary, "numpy": other}, "vsl")
        self.assertEqual(result["status"], "fail")
        self.assertEqual(result["correctness_status"], "fail")
        self.assertIsNone(result["numpy_over_vsl"])

    def test_matching_outputs_pass_with_error_reported(self):
        primary = ok("c", "vsl", 2.0, check_x=[1.0], check_tol_rel=1e-6)
        other = ok("c", "numpy", 6.0, check_x=[1.0 + 1e-9])
        result = rm.build_result("c", {"vsl": primary, "numpy": other}, "vsl")
        self.assertEqual(result["correctness_status"], "pass")
        self.assertLess(result["max_abs_error"], 1e-8)

    def test_skipped_reference_is_listed_and_does_not_fake_ratio(self):
        skipped = rm.skipped_case("s", "c", "gsl", "no gsl")
        result = rm.build_result("c", {"vsl": ok("c", "vsl", 2.0), "gsl": skipped}, "vsl")
        self.assertEqual(result["status"], "pass")
        self.assertNotIn("gsl_over_vsl", result)
        self.assertEqual(result["skipped_references"], [{"impl": "gsl", "reason": "no gsl"}])

    def test_skipped_primary_propagates_reason(self):
        result = rm.build_result("c", {"vsl-cuda": rm.skipped_case("cuda", "c", "vsl-cuda", "no GPU")}, "vsl-cuda")
        self.assertEqual(result["status"], "skipped")
        self.assertEqual(result["skip_reason"], "no GPU")

    def test_gpu_ratios_include_transfer_inclusive_variants(self):
        primary = ok("c", "vsl-cuda", 1.0, end_to_end_ms=4.0, resident_total_ms=2.0)
        result = rm.build_result("c", {"vsl-cuda": primary, "numpy": ok("c", "numpy", 8.0)}, "vsl-cuda")
        self.assertAlmostEqual(result["numpy_over_vsl_cuda"], 8.0)
        self.assertAlmostEqual(result["numpy_over_vsl_cuda_end_to_end"], 2.0)
        self.assertAlmostEqual(result["numpy_over_vsl_cuda_resident_total"], 4.0)

    def test_failed_primary_validation_is_a_failure(self):
        primary = ok("c", "vsl-cuda", 1.0, correctness_status="fail")
        self.assertEqual(rm.build_result("c", {"vsl-cuda": primary}, "vsl-cuda")["status"], "fail")


class GateTest(unittest.TestCase):
    def test_cuda_gate_reports_reason_without_gpu(self):
        self.assertIn("nvidia-smi", rm.cuda_gate({"available": False, "reason": "nvidia-smi not found"}))
        self.assertIsNone(rm.cuda_gate({"available": True, "cuda_headers": True}))
        self.assertIn("headers", rm.cuda_gate({"available": True, "cuda_headers": False}))

    def test_markdown_and_json_are_strict(self):
        results = rm.aggregate([ok("c", "vsl", 2.0, shape="1x1"), ok("c", "numpy", 4.0)], {"s": "vsl"})
        payload = {"schema_version": 3, "generated_at": "now", "environment": {"gpu": {"available": False, "reason": "x"}, "gsl": {}},
                   "builds": [], "benchmarks": [{"benchmark": "s", "title": "S", "description": "d", "unit": "ms",
                                                 "baseline": ["numpy"], "results": results["s"]}]}
        json.dumps(payload, allow_nan=False)
        self.assertIn("numpy 4 ms (2x)", rm.render_markdown(payload))


if __name__ == "__main__":
    unittest.main()
