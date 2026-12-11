"""Traversal, boundary and distance-scale golden queries."""

import json
import math

import numpy as np
import scipy
from scipy.spatial import cKDTree

from golden_common import (
    GOLDEN,
    METRICS,
    ROOT,
    bounded_knn_expected,
    mbt_float,
    mbt_floats,
    mbt_ints,
    mbt_rows,
    sorted_knn,
    write_json_text,
    write_moonbit,
)

def append_traversal_queries(body, payload, tree, queries, leaf_sizes):
    k, radius = 7, 4.0
    for p, metric in METRICS:
        for bound in [math.inf, radius]:
            indices, distances = sorted_knn(tree, queries, k, p, bound)
            expected, bounded = bounded_knn_expected(p, k, distances, indices, bound)
            payload["knn_many"].append(expected)
            body.append(f"""
///|
test "golden traversal grid knn_many {metric}{bounded}" {{
  for leaf_size in {leaf_sizes} {{
    check_knn_many(traversal_grid_points(), traversal_grid_queries(), {k},
      @kdtree.Metric::{metric}, {mbt_float(bound)}, {mbt_rows(indices, mbt_ints)},
      {mbt_rows(distances, mbt_floats)}, leaf_size~)
  }}
}}
""")
        inside = tree.query_ball_point(queries, radius, p=p, return_sorted=True).tolist()
        payload["radius_many"].append(dict(p=str(p), r=radius, i=inside))
        body.append(f"""
///|
test "golden traversal grid radius_many {metric}" {{
  for leaf_size in {leaf_sizes} {{
    check_radius_many(traversal_grid_points(), traversal_grid_queries(), {mbt_float(radius)},
      @kdtree.Metric::{metric}, {mbt_rows(inside, mbt_ints)}, leaf_size~)
  }}
}}
""")


def write_traversal_goldens():
    rng = np.random.default_rng(20261212)
    pts = rng.integers([-24, -3], [25, 4], size=(96, 2))
    pts[-24:] = pts[:24]
    queries = np.array([[0, 0], [0.5, 0.5], [-8, 2], [24, 4], [40, 10], pts[0]])
    tree = cKDTree(pts)
    leaf_sizes = [1, 4, 32]
    payload = dict(
        scipy=scipy.__version__, points=pts.tolist(), queries=queries.tolist(),
        leaf_sizes=leaf_sizes, knn_many=[], radius_many=[],
    )
    body = [f"""
///|
fn traversal_grid_points() -> @kdtree.Points raise {{
  @kdtree.Points::from_rows({mbt_rows(pts, mbt_floats)})
}}

///|
fn traversal_grid_queries() -> Array[FixedArray[Double]] {{
  {mbt_rows(queries, mbt_floats)}
}}
"""]
    append_traversal_queries(body, payload, tree, queries, leaf_sizes)
    # After scaling each axis, a unit Chebyshev ball is the desired rectangle.
    half_widths = np.array([4.0, 2.0])
    boxes = cKDTree(pts / half_widths).query_ball_point(
        queries / half_widths, 1.0, p=math.inf, return_sorted=True,
    ).tolist()
    payload["box"] = dict(half_widths=half_widths.tolist(), i=boxes)
    body.append(f"""
///|
test "golden traversal grid boxes" {{
  for leaf_size in {leaf_sizes} {{
    check_boxes(traversal_grid_points(), traversal_grid_queries(), {mbt_floats(half_widths)},
      {mbt_rows(boxes, mbt_ints)}, leaf_size~)
  }}
}}
""")
    path = ROOT / "golden_traversal_gen_test.mbt"
    write_moonbit(path, "".join(body))
    write_json_text(GOLDEN / "traversal_grid_96.json", json.dumps(payload))
    count = len(payload["knn_many"]) + len(payload["radius_many"]) + 1
    print("wrote", path.relative_to(ROOT), f"({count} golden tests)")
    return count


def append_boundary_metrics(body, name, case, tree, queries, leaf_sizes):
    for p, metric in METRICS:
        for k in [min(2, tree.n), tree.n + 3]:
            indices, distances = sorted_knn(tree, queries, k, p)
            case["knn_many"].append(dict(p=str(p), k=k, i=indices, d=distances))
            body.append(f"""
///|
test "golden boundary {name} knn_many {metric} k={k}" {{
  for leaf_size in {leaf_sizes} {{
    check_knn_many(boundary_points_{name}(), boundary_queries_{name}(), {k},
      @kdtree.Metric::{metric}, @double.infinity, {mbt_rows(indices, mbt_ints)},
      {mbt_rows(distances, mbt_floats)}, leaf_size~, relative_tolerance=0.0)
  }}
}}
""")
        inside = tree.query_ball_point(queries, 0.0, p=p, return_sorted=True).tolist()
        case["radius_many"].append(dict(p=str(p), r=0.0, i=inside))
        body.append(f"""
///|
test "golden boundary {name} zero radius {metric}" {{
  for leaf_size in {leaf_sizes} {{
    check_radius_many(boundary_points_{name}(), boundary_queries_{name}(), 0.0,
      @kdtree.Metric::{metric}, {mbt_rows(inside, mbt_ints)}, leaf_size~)
  }}
}}
""")
        pairs = sorted(tree.query_pairs(0.0, p=p))
        case["pairs"].append(dict(p=str(p), r=0.0, pairs=pairs))
        body.append(f"""
///|
test "golden boundary {name} zero radius pairs {metric}" {{
  for leaf_size in {leaf_sizes} {{
    check_pairs(boundary_points_{name}(), 0.0, @kdtree.Metric::{metric},
      {mbt_ints(i for pair in pairs for i in pair)}, leaf_size~)
  }}
}}
""")


def write_boundary_goldens():
    rng = np.random.default_rng(20261213)
    grid = rng.integers(-3, 4, size=(36, 20))
    grid[-8:] = grid[:8]
    datasets = {
        "singleton": ([[2.0, -1.0]], [[2.0, -1.0], [5.0, 3.0]]),
        "coincident": ([[2.0, -1.0]] * 6, [[2.0, -1.0], [2.0, 0.0]]),
        "signed_zero_1d": (
            [[-0.0], [1.0], [-1.0], [0.0], [2.0], [0.0]],
            [[0.0], [-0.0], [0.5], [1.0]],
        ),
        "grid_20d": (grid, np.vstack([grid[:2], rng.integers(-3, 4, size=(2, 20))])),
    }
    leaf_sizes = [1, 4, 32]
    payload = dict(scipy=scipy.__version__, leaf_sizes=leaf_sizes, cases={})
    body = []
    count = 0
    for name, (points, queries) in datasets.items():
        tree = cKDTree(points)
        case = dict(
            points=np.asarray(points).tolist(), queries=np.asarray(queries).tolist(),
            knn_many=[], radius_many=[], pairs=[],
        )
        payload["cases"][name] = case
        body.append(f"""
///|
fn boundary_points_{name}() -> @kdtree.Points raise {{
  @kdtree.Points::from_rows({mbt_rows(points, mbt_floats)})
}}

///|
fn boundary_queries_{name}() -> Array[FixedArray[Double]] {{
  {mbt_rows(queries, mbt_floats)}
}}
""")
        append_boundary_metrics(body, name, case, tree, queries, leaf_sizes)
        # A zero-radius Chebyshev ball is a closed box collapsed to its centre.
        boxes = tree.query_ball_point(queries, 0.0, p=math.inf, return_sorted=True).tolist()
        half_widths = [0.0] * tree.m
        case["box"] = dict(half_widths=half_widths, i=boxes)
        body.append(f"""
///|
test "golden boundary {name} zero-width boxes" {{
  for leaf_size in {leaf_sizes} {{
    check_boxes(boundary_points_{name}(), boundary_queries_{name}(),
      {mbt_floats(half_widths)}, {mbt_rows(boxes, mbt_ints)}, leaf_size~)
  }}
}}
""")
        count += len(case["knn_many"]) + len(case["radius_many"]) + len(case["pairs"]) + 1
    path = ROOT / "golden_boundary_gen_test.mbt"
    write_moonbit(path, "".join(body))
    write_json_text(GOLDEN / "boundary_cases.json", json.dumps(payload))
    print("wrote", path.relative_to(ROOT), f"({count} golden tests)")
    return count


def rescale_knn(indices, distances, exponent, overflow):
    def rescale_distance(value):
        try:
            return math.ldexp(value, exponent)
        except OverflowError:
            return math.inf

    distances = [[rescale_distance(d) for d in row] for row in distances]
    if overflow:
        # Rescaling can create ties at infinity. Order them by the original point IDs.
        for i, (dist, ids) in enumerate(zip(distances, indices, strict=True)):
            ordered = sorted(zip(dist, ids, strict=True))
            distances[i], indices[i] = map(list, zip(*ordered, strict=True))
    return indices, distances


def append_distance_case(body, name, exponent, points, queries, leaf_sizes):
    def rescale_rows(rows):
        return [[math.ldexp(value, exponent) for value in row] for row in rows]

    tree = cKDTree(points)
    overflow = name == "overflow"
    k = tree.n + 1 if overflow else tree.n
    scaled_points = rescale_rows(points)
    scaled_queries = rescale_rows(queries)
    case = dict(scale_exponent=exponent, points=scaled_points, queries=scaled_queries, metrics={})
    body.append(f"""
///|
fn distance_points_{name}() -> @kdtree.Points raise {{
  @kdtree.Points::from_rows({mbt_rows(scaled_points, mbt_floats)})
}}

///|
fn distance_queries_{name}() -> Array[FixedArray[Double]] {{
  {mbt_rows(scaled_queries, mbt_floats)}
}}
""")
    for (p, metric), radius in zip(METRICS, [5.0, 7.0, 4.0], strict=True):
        indices, distances = sorted_knn(tree, queries, k, p)
        bounded_indices, bounded_distances = sorted_knn(tree, queries, k, p, bound=radius)
        inside = tree.query_ball_point(queries, radius, p=p, return_sorted=True).tolist()
        pairs = sorted(tree.query_pairs(radius, p=p))
        bound = math.ldexp(radius, exponent)
        indices, distances = rescale_knn(indices, distances, exponent, overflow)
        bounded_distances = rescale_rows(bounded_distances)
        case["metrics"][metric] = dict(
            p=str(p), bound=bound,
            knn=dict(i=indices, d=[
                ["Infinity" if math.isinf(d) else d for d in row] for row in distances
            ]),
            bounded_knn=dict(i=bounded_indices, d=bounded_distances),
            radius_indices=inside, pairs=pairs,
        )
        body.append(f"""
///|
test "golden distance {name} {metric} strict k-NN and inclusive radius and pairs" {{
  let points = distance_points_{name}()
  let queries = distance_queries_{name}()
  let metric = @kdtree.Metric::{metric}
  let bound = {mbt_float(bound)}
  for leaf_size in {leaf_sizes} {{
    check_knn_many(points, queries, {k}, metric, @double.infinity,
      {mbt_rows(indices, mbt_ints)}, {mbt_rows(distances, mbt_floats)},
      leaf_size~, relative_tolerance=0.0)
    check_knn_many(points, queries, {k}, metric, bound,
      {mbt_rows(bounded_indices, mbt_ints)}, {mbt_rows(bounded_distances, mbt_floats)},
      leaf_size~, relative_tolerance=0.0)
    check_radius_many(points, queries, bound, metric, {mbt_rows(inside, mbt_ints)}, leaf_size~)
    check_pairs(points, bound, metric, {mbt_ints(i for pair in pairs for i in pair)}, leaf_size~)
  }}
}}
""")
    return case


def write_distance_goldens():
    """Query an integer grid before rescaling all coordinates and distances.

    Minkowski distances are homogeneous. Using binary exponents keeps this
    conversion exact while avoiding SciPy's L2 square overflow and underflow.
    """
    points = [[0, 0], [3, 4], [-3, 4], [6, 8], [0, 0], [1, 0], [0, 2], [0, 4]]
    queries = [[0, 0], [3, 4], [8, 8]]
    overflow_points = [[-7, -7], [3, 4], [-3, 4], [6, 7], [0, 0], [0, 0], [1, 0], [0, 2]]
    overflow_queries = [[0, 0], [3, 4], [7, 7]]
    cases = [
        ("small", -650, points, queries),
        ("unit", 0, points, queries),
        ("large", 650, points, queries),
        ("overflow", 1021, overflow_points, overflow_queries),
    ]
    leaf_sizes = [1, 4, 32]
    payload = dict(scipy=scipy.__version__, leaf_sizes=leaf_sizes, cases={})
    body = []
    count = 0
    for name, exponent, points, queries in cases:
        case = append_distance_case(body, name, exponent, points, queries, leaf_sizes)
        payload["cases"][name] = case
        count += len(case["metrics"])
    path = ROOT / "golden_distance_gen_test.mbt"
    write_moonbit(path, "".join(body))
    write_json_text(GOLDEN / "distance_scales.json", json.dumps(payload, allow_nan=False) + "\n")
    print("wrote", path.relative_to(ROOT), f"({count} golden tests)")
    return count
