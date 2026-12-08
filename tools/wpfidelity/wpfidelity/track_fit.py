"""Small dense least-squares toolkit for `wpfidelity track` (#128). Standard library only.

Why not numpy/scipy: the core package is standard library only (pyproject), numpy
is not installed on the capture host, and the problems here are tiny (about ten
to twenty parameters against a few hundred to a few thousand residuals). A
damped Gauss-Newton (Levenberg-Marquardt) with a block-sparse finite-difference
Jacobian is fast enough in pure Python and is tested on analytic problems in
tests/test_track_fit.py.

Residual functions are *blocked*: `fun(x, blocks)` returns a list with one list
of residuals per block (a block is typically one repeat of an animation), and
computes only the blocks in `blocks` (None means all; skipped blocks may be
returned as None). `groups[j]` names the blocks parameter j influences, so a
per-repeat parameter costs one block evaluation per Jacobian column instead of
a full evaluation.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field


class SingularMatrix(ValueError):
    pass


def solve(a: list[list[float]], b: list[float]) -> list[float]:
    """Solve a x = b by Gaussian elimination with partial pivoting (copies its inputs)."""
    n = len(a)
    m = [list(row) + [b[i]] for i, row in enumerate(a)]
    scale = max((abs(v) for row in a for v in row), default=0.0) or 1.0
    for col in range(n):
        piv = max(range(col, n), key=lambda r: abs(m[r][col]))
        if abs(m[piv][col]) <= 1e-14 * scale:
            raise SingularMatrix(f'singular matrix at column {col}')
        m[col], m[piv] = m[piv], m[col]
        p = m[col][col]
        for r in range(col + 1, n):
            f = m[r][col] / p
            if f:
                row_r, row_c = m[r], m[col]
                for c in range(col, n + 1):
                    row_r[c] -= f * row_c[c]
    x = [0.0] * n
    for r in range(n - 1, -1, -1):
        s = m[r][n] - sum(m[r][c] * x[c] for c in range(r + 1, n))
        x[r] = s / m[r][r]
    return x


def inverse(a: list[list[float]]) -> list[list[float]]:
    n = len(a)
    cols = [solve(a, [1.0 if i == j else 0.0 for i in range(n)]) for j in range(n)]
    return [[cols[j][i] for j in range(n)] for i in range(n)]


def _flat(blocks) -> list[float]:
    return [v for b in blocks if b is not None for v in b]


@dataclass
class LsqResult:
    x: list[float]
    rss: float
    n: int                      # number of residuals
    iterations: int
    converged: bool
    covariance: list[list[float]] | None   # s^2 (J^T J)^-1, None when singular or n <= p
    stderr: list[float | None] = field(default_factory=list)
    correlation: list[list[float | None]] | None = None

    @property
    def rms(self) -> float:
        return math.sqrt(self.rss / self.n) if self.n else 0.0


def least_squares(fun, x0, *, lower=None, upper=None, step=None, groups=None, max_iter: int = 100,
                  ftol: float = 1e-9, xtol: float = 1e-10, lam0: float = 1e-3) -> LsqResult:
    """Levenberg-Marquardt with Marquardt diagonal scaling and box bounds (projected steps).

    fun(x, blocks) -> list of residual lists (see module docstring). The
    Jacobian uses central differences with per-parameter `step` (default
    1e-6 * max(1, |x_j|)), restricted to `groups[j]` blocks when given.
    """
    p = len(x0)
    lower = list(lower) if lower is not None else [-math.inf] * p
    upper = list(upper) if upper is not None else [math.inf] * p
    x = [min(max(v, lower[j]), upper[j]) for j, v in enumerate(x0)]

    def clip(v):
        return [min(max(v[j], lower[j]), upper[j]) for j in range(p)]

    blocks = fun(x, None)
    r = _flat(blocks)
    rss = sum(v * v for v in r)
    lam = lam0
    it = 0
    converged = False
    small_run = 0   # consecutive accepted steps with negligible gain

    def jacobian(x, blocks):
        nblocks = len(blocks)
        offsets, pos = [], 0
        for b in blocks:
            offsets.append(pos)
            pos += len(b) if b is not None else 0
        cols = []
        for j in range(p):
            h = step[j] if step is not None else 1e-6 * max(1.0, abs(x[j]))
            want = sorted(groups[j]) if groups is not None and groups[j] is not None else list(range(nblocks))
            xp, xm = list(x), list(x)
            hp = min(h, upper[j] - x[j]) if upper[j] - x[j] > 0 else 0.0
            hm = min(h, x[j] - lower[j]) if x[j] - lower[j] > 0 else 0.0
            if hp == 0.0 and hm == 0.0:
                cols.append({})
                continue
            xp[j] += hp
            xm[j] -= hm
            bp = fun(xp, want)
            bm = fun(xm, want) if hm > 0 else blocks
            col = {}
            for k in want:
                if bp[k] is None:
                    continue
                for i, (a, c) in enumerate(zip(bp[k], bm[k])):
                    d = (a - c) / (hp + hm)
                    if d:
                        col[offsets[k] + i] = d
            cols.append(col)
        return cols, pos

    def normal(cols, r):
        jtj = [[0.0] * p for _ in range(p)]
        jtr = [0.0] * p
        for a in range(p):
            ca = cols[a]
            jtr[a] = sum(v * r[i] for i, v in ca.items())
            for b in range(a, p):
                cb = cols[b]
                if len(ca) > len(cb):
                    s = sum(v * ca[i] for i, v in cb.items() if i in ca)
                else:
                    s = sum(v * cb[i] for i, v in ca.items() if i in cb)
                jtj[a][b] = jtj[b][a] = s
        return jtj, jtr

    cols, _ = jacobian(x, blocks)
    jtj, jtr = normal(cols, r)
    while it < max_iter:
        it += 1
        improved = False
        for _ in range(30):
            a = [row[:] for row in jtj]
            for j in range(p):
                a[j][j] += lam * (jtj[j][j] if jtj[j][j] > 0 else 1.0)
            try:
                delta = solve(a, [-v for v in jtr])
            except SingularMatrix:
                lam *= 10.0
                continue
            xn = clip([x[j] + delta[j] for j in range(p)])
            bn = fun(xn, None)
            rn = _flat(bn)
            rssn = sum(v * v for v in rn)
            if math.isfinite(rssn) and rssn <= rss:
                small_step = all(abs(xn[j] - x[j]) <= xtol * (abs(x[j]) + xtol) for j in range(p))
                small_gain = (rss - rssn) <= ftol * max(rss, 1e-300)
                x, blocks, r, rss = xn, bn, rn, rssn
                lam = max(lam / 3.0, 1e-12)
                improved = True
                small_run = small_run + 1 if (small_step or small_gain) else 0
                if small_run >= 2:
                    converged = True
                break
            lam *= 4.0
            if lam > 1e12:
                break
        if not improved:
            converged = True  # no downhill step at any damping: a (local) minimum within tolerance
            break
        cols, _ = jacobian(x, blocks)
        jtj, jtr = normal(cols, r)
        if converged:
            break

    n = len(r)
    cov = None
    stderr: list[float | None] = [None] * p
    corr = None
    if n > p:
        try:
            inv = inverse(jtj)
            s2 = rss / (n - p)
            cov = [[v * s2 for v in row] for row in inv]
            stderr = [math.sqrt(cov[j][j]) if cov[j][j] >= 0 and math.isfinite(cov[j][j]) else None for j in range(p)]
            corr = [[(cov[a][b] / (stderr[a] * stderr[b])) if stderr[a] and stderr[b] else None for b in range(p)]
                    for a in range(p)]
        except SingularMatrix:
            cov = None
    return LsqResult(x=x, rss=rss, n=n, iterations=it, converged=converged, covariance=cov, stderr=stderr,
                     correlation=corr)
