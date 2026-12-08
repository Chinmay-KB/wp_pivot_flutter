"""Stdlib least-squares toolkit behind `wpfidelity track` (#128): analytic problems."""
import math
import random
import unittest

from wpfidelity.track_fit import SingularMatrix, inverse, least_squares, solve


class LinearAlgebraTests(unittest.TestCase):
    def test_solve_recovers_known_solution(self):
        rnd = random.Random(3)
        n = 7
        a = [[rnd.uniform(-1, 1) + (5 if i == j else 0) for j in range(n)] for i in range(n)]
        x = [rnd.uniform(-10, 10) for _ in range(n)]
        b = [sum(a[i][j] * x[j] for j in range(n)) for i in range(n)]
        for got, want in zip(solve(a, b), x):
            self.assertAlmostEqual(got, want, places=10)

    def test_solve_needs_pivoting(self):
        self.assertEqual([round(v, 12) for v in solve([[0.0, 1.0], [1.0, 0.0]], [2.0, 3.0])], [3.0, 2.0])

    def test_singular_raises(self):
        with self.assertRaises(SingularMatrix):
            solve([[1.0, 2.0], [2.0, 4.0]], [1.0, 2.0])

    def test_inverse(self):
        a = [[4.0, 1.0, 0.0], [1.0, 3.0, 1.0], [0.0, 1.0, 2.0]]
        inv = inverse(a)
        for i in range(3):
            for j in range(3):
                self.assertAlmostEqual(sum(a[i][k] * inv[k][j] for k in range(3)), 1.0 if i == j else 0.0, places=12)


class LeastSquaresTests(unittest.TestCase):
    def test_exponential_decay_exact(self):
        xs = [i * 0.1 for i in range(40)]
        truth = (3.0, 1.7, 0.5)
        ys = [truth[0] * math.exp(-truth[1] * x) + truth[2] for x in xs]

        def fun(p, blocks):
            return [[p[0] * math.exp(-p[1] * x) + p[2] - y for x, y in zip(xs, ys)]]

        res = least_squares(fun, [1.0, 0.5, 0.0], max_iter=200)
        for got, want in zip(res.x, truth):
            self.assertAlmostEqual(got, want, places=6)
        self.assertLess(res.rss, 1e-15)
        self.assertTrue(res.converged)

    def test_covariance_matches_linear_regression(self):
        rnd = random.Random(7)
        xs = [i / 10 for i in range(50)]
        ys = [2.0 + 0.7 * x + rnd.gauss(0, 0.1) for x in xs]

        def fun(p, blocks):
            return [[p[0] + p[1] * x - y for x, y in zip(xs, ys)]]

        res = least_squares(fun, [0.0, 0.0])
        n = len(xs)
        sx, sxx = sum(xs), sum(x * x for x in xs)
        det = n * sxx - sx * sx
        s2 = res.rss / (n - 2)
        self.assertAlmostEqual(res.stderr[0], math.sqrt(s2 * sxx / det), places=6)
        self.assertAlmostEqual(res.stderr[1], math.sqrt(s2 * n / det), places=6)
        self.assertAlmostEqual(res.correlation[0][1], -sx / math.sqrt(sxx * n), places=5)

    def test_bounds_are_respected(self):
        def fun(p, blocks):
            return [[p[0] - 5.0]]

        res = least_squares(fun, [0.0], lower=[-1.0], upper=[2.0])
        self.assertAlmostEqual(res.x[0], 2.0)

    def test_blocked_jacobian_matches_dense(self):
        # Shared slope, one intercept per block: groups restrict each intercept to its block.
        rnd = random.Random(1)
        data = [[(x, 1.5 * x + c + rnd.gauss(0, 0.01)) for x in range(10)] for c in (1.0, -2.0, 4.0)]

        def fun(p, blocks):
            return [None if blocks is not None and k not in blocks else [p[0] * x + p[1 + k] - y for x, y in d]
                    for k, d in enumerate(data)]

        dense = least_squares(fun, [0.0, 0.0, 0.0, 0.0])
        sparse = least_squares(fun, [0.0, 0.0, 0.0, 0.0], groups=[None, {0}, {1}, {2}])
        for a, b in zip(dense.x, sparse.x):
            self.assertAlmostEqual(a, b, places=8)
        self.assertAlmostEqual(sparse.x[0], 1.5, places=2)

    def test_no_nan_uncertainty_when_underdetermined(self):
        def fun(p, blocks):
            return [[p[0] + p[1] - 1.0]]   # one residual, two parameters: singular

        res = least_squares(fun, [0.0, 0.0])
        self.assertIsNone(res.covariance)
        self.assertEqual(res.stderr, [None, None])


if __name__ == '__main__':
    unittest.main()
