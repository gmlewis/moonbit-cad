#!/usr/bin/env python3
"""Unit tests for the height-scheduled LQR block emitted into lqr_model.py.

The generated module embeds a POSES table of (name, com_height_m, (k1, k2))
tuples and a `k_at_height(com_height_m)` function that interpolates between
them. These tests exec a synthetic copy of that module shape (mirroring the
emitter in control.mbt) and check the interpolation semantics: endpoints,
midpoints, clamping outside the range, the single-pose fallback, and the
empty-table error.
"""

import unittest

TEMPLATE = '''
GRAVITY = 9.80665
POSES = (
    ("crouched", 0.30, (8.0, 4.0)),
    ("standing", 0.40, (10.0, 5.0)),
    ("tall", 0.50, (14.0, 7.0)),
)

def k_at_height(com_height_m):
    """Linearly interpolated LQR gain K = (k_theta, k_theta_dot)."""
    if len(POSES) == 0:
        raise ValueError("no LQR operating points were generated")
    if len(POSES) == 1:
        return POSES[0][2]
    first, last = POSES[0], POSES[-1]
    if com_height_m <= first[1]:
        return first[2]
    if com_height_m >= last[1]:
        return last[2]
    for lo, hi in zip(POSES, POSES[1:]):
        if lo[1] <= com_height_m <= hi[1]:
            span = hi[1] - lo[1]
            t = 0.0 if span <= 0.0 else (com_height_m - lo[1]) / span
            return tuple(a + t * (b - a) for a, b in zip(lo[2], hi[2]))
    return last[2]

K_AT_HEIGHT = k_at_height
'''

SINGLE_POSE = TEMPLATE.replace(
    'POSES = (\n    ("crouched", 0.30, (8.0, 4.0)),\n    ("standing", 0.40, (10.0, 5.0)),\n    ("tall", 0.50, (14.0, 7.0)),\n)',
    'POSES = (\n    ("standing", 0.40, (10.0, 5.0)),\n)',
)

EMPTY_POSES = TEMPLATE.replace(
    'POSES = (\n    ("crouched", 0.30, (8.0, 4.0)),\n    ("standing", 0.40, (10.0, 5.0)),\n    ("tall", 0.50, (14.0, 7.0)),\n)',
    'POSES = ()',
)


def load(source):
    module = {}
    exec(source, module)
    return module


class LqrPoseInterpolationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = load(TEMPLATE)

    def test_endpoints_return_exact_pose_gains(self):
        self.assertEqual(self.mod["k_at_height"](0.30), (8.0, 4.0))
        self.assertEqual(self.mod["k_at_height"](0.40), (10.0, 5.0))
        self.assertEqual(self.mod["k_at_height"](0.50), (14.0, 7.0))

    def test_midpoints_interpolate_linearly(self):
        k = self.mod["k_at_height"](0.35)
        self.assertAlmostEqual(k[0], 9.0)
        self.assertAlmostEqual(k[1], 4.5)
        k = self.mod["k_at_height"](0.45)
        self.assertAlmostEqual(k[0], 12.0)
        self.assertAlmostEqual(k[1], 6.0)

    def test_quarter_height_interpolates(self):
        k = self.mod["k_at_height"](0.325)
        self.assertAlmostEqual(k[0], 8.5)
        self.assertAlmostEqual(k[1], 4.25)

    def test_out_of_range_clamps_to_nearest_pose(self):
        self.assertEqual(self.mod["k_at_height"](0.0), (8.0, 4.0))
        self.assertEqual(self.mod["k_at_height"](-5.0), (8.0, 4.0))
        self.assertEqual(self.mod["k_at_height"](1.0), (14.0, 7.0))

    def test_single_pose_fallback(self):
        mod = load(SINGLE_POSE)
        self.assertEqual(mod["k_at_height"](0.0), (10.0, 5.0))
        self.assertEqual(mod["k_at_height"](0.4), (10.0, 5.0))
        self.assertEqual(mod["k_at_height"](99.0), (10.0, 5.0))

    def test_empty_poses_raise(self):
        mod = load(EMPTY_POSES)
        with self.assertRaises(ValueError):
            mod["k_at_height"](0.4)

    def test_generated_template_matches_emitter_shape(self):
        # The generator in control.mbt emits POSES entries of the form
        # `("name", <height>, (<k0>, <k1>)),` — keep the tuple layout stable.
        for line in TEMPLATE.splitlines():
            stripped = line.strip()
            if stripped.startswith('("') and stripped.endswith(")),"):
                self.assertRegex(stripped, r'^\("[^"]+", [0-9.]+, \([0-9.e+-]+, [0-9.e+-]+\)\),$')


if __name__ == "__main__":
    unittest.main()
