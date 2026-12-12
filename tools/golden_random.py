"""Seeded differential cases across dimensions, metrics and geometries."""

import json
from itertools import product

import numpy as np
import scipy
from scipy.spatial import cKDTree

from golden_common import (
    GOLDEN,
    METRICS,
    ROOT,
    mbt_float,
    mbt_floats,
    mbt_ints,
    mbt_rows,
    sorted_knn,
    write_json_text,
    write_moonbit,
)

SEED = 20261272
BOX_KINDS = ("cartesian", "uniform", "per_axis")
POINT_COUNT_RANGES = ((2, 16), (17, 64))
PERIODS = np.arange(6, 17)
CARTESIAN_LIMIT = 8
MAX_EXTRA_K = 5
WRAP_OFFSETS = (-2, -1, 1, 2)
# The Cartesian L2 sum changes order when SciPy fills four lanes twice.
SCIPY_L2_LANES = 4


def sample_box(rng, dim, kind):
    if kind == "cartesian":
        return None
    if kind == "uniform":
        return int(rng.choice(PERIODS))
    return rng.choice(PERIODS, size=dim, replace=False).tolist()


def sample_points_and_queries(rng, n, dim, boxsize, grid):
    lo, hi = (-CARTESIAN_LIMIT, CARTESIAN_LIMIT) if boxsize is None else (0, boxsize)
    sample = rng.integers if grid else rng.uniform
    points = sample(lo, hi, size=(n, dim))
    queries = sample(lo, hi, size=(3, dim))
    seam_radius = None
    if boxsize is not None:
        # Guarantee a nonzero closed-boundary hit across a seam, after wrapping.
        axis = int(rng.integers(dim))
        period = np.broadcast_to(boxsize, (dim,))[axis]
        seam_radius = 1 if grid else 0.25
        across_seam = period - seam_radius
        points[0, axis], seam = (0, across_seam) if rng.integers(2) else (across_seam, 0)
        queries[2] = points[0]
        queries[2, axis] = seam + rng.choice(WRAP_OFFSETS) * period
    if grid:
        # Force equal distances even in the sparsest high-dimensional grids.
        points[1] = points[0]
    queries[0] = points[0]
    return points, queries, seam_radius


def expected_queries(rng, tree, queries, k, p, grid, seam_radius):
    indices, distances = sorted_knn(tree, queries, tree.n, p)
    expected = []
    for i, (q, row_indices, row_distances) in enumerate(
        zip(queries, indices, distances, strict=True)
    ):
        if i == 0:
            radius = 0.0
        elif i == len(queries) - 1 and seam_radius is not None:
            radius = float(seam_radius)
        else:
            # Sample across result densities. An integer radius can land on a
            # grid point's exact distance and exercises inclusive comparisons.
            radius = float(rng.uniform(row_distances[0], row_distances[-1]))
            if grid:
                radius = float(round(radius))
        expected.append(dict(
            q=q.tolist(), radius=radius, knn_indices=row_indices[:k],
            knn_distances=row_distances[:k],
            radius_indices=tree.query_ball_point(q, radius, p=p, return_sorted=True),
        ))
    return expected


def sample_cases():
    rng = np.random.default_rng(SEED)
    strata = list(product(
        range(1, 9), METRICS, BOX_KINDS, (False, True), POINT_COUNT_RANGES,
    ))
    rng.shuffle(strata)
    for i, (dim, (p, metric), kind, grid, (low, high)) in enumerate(strata):
        n = int(rng.integers(low, high + 1))
        k = int(rng.integers(1, n + MAX_EXTRA_K + 1))
        boxsize = sample_box(rng, dim, kind)
        points, queries, seam_radius = sample_points_and_queries(rng, n, dim, boxsize, grid)
        tree = cKDTree(points, boxsize=boxsize)
        distribution = "grid" if grid else "continuous"
        # The periodic seam gap can also round differently on continuous points.
        exact_distances = grid or (
            boxsize is None and (metric != "Euclidean" or dim < 2 * SCIPY_L2_LANES)
        )
        yield dict(
            name=f"{i:03d} {dim}d {kind} {distribution} {metric}",
            dim=dim, p=str(p), metric=metric, distribution=distribution,
            boxsize=boxsize, k=k, points=points.tolist(),
            exact_distances=exact_distances,
            queries=expected_queries(rng, tree, queries, k, p, grid, seam_radius),
        )


def render_box(size):
    if size is None:
        return "None"
    if isinstance(size, list):
        return f"Some(PerAxis({mbt_floats(size)}))"
    return f"Some(Uniform({mbt_float(size)}))"


def render_query(query):
    return f"""{{
      q: {mbt_floats(query["q"])},
      radius: {mbt_float(query["radius"])},
      knn_indices: {mbt_ints(query["knn_indices"])},
      knn_distances: {mbt_floats(query["knn_distances"])},
      radius_indices: {mbt_ints(query["radius_indices"])},
    }}"""


def render_case(case):
    exact = ", relative_tolerance=0.0" if case["exact_distances"] else ""
    return f"""
///|
test "golden random {case["name"]}" {{
  check_random_golden(
    {mbt_rows(case["points"], mbt_floats)}, {render_box(case["boxsize"])},
    @kdtree.Metric::{case["metric"]}, {case["k"]},
    {mbt_rows(case["queries"], render_query)}{exact},
  )
}}
"""


def write_random_goldens():
    cases = list(sample_cases())
    payload = dict(scipy=scipy.__version__, numpy=np.__version__, seed=SEED, cases=cases)
    write_json_text(GOLDEN / "random_differential.json", json.dumps(payload, allow_nan=False))
    path = ROOT / "golden_random_gen_test.mbt"
    write_moonbit(path, "".join(map(render_case, cases)))
    print("wrote", path.relative_to(ROOT), f"({len(cases)} golden tests)")
    return len(cases)
