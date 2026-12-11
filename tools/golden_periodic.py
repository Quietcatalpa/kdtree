"""Golden toroidal queries on synthetic 2-D and 3-D seam and corner points."""

import json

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


def cases():
    return [
        dict(
            name="uniform_2d",
            boxsize=8,
            points=[[0, 0], [7.75, 0], [0, 7.5], [7.75, 7.75], [4, 4],
                    [1, 7.5], [6, 2], [0, 0], [4, 0], [0, 4]],
            queries=[[0, 0], [8.25, -0.25], [7.875, 7.75], [12, -12]],
            radii=[2.125, 0, 0.75, 0.75, 4, 9],
        ),
        dict(
            name="per_axis_3d",
            boxsize=[8, 12, 16],
            points=[[0, 0, 0], [7.75, 0.25, 15.5], [0, 11.5, 15.75], [7.5, 11.75, 0],
                    [7.5, 11.75, 15.75], [4, 6, 8], [1, 11.5, 6], [6, 3, 1],
                    [4, 0, 0], [0, 6, 0], [0, 0, 8]],
            queries=[[0, 0, 0], [8.25, -12.25, 32.125], [7.875, 11.75, 15.5], [4, 6, 8]],
            radii=[3.125, 0, 0.875, 0.875, 6, 20],
        ),
    ]


def expected_for(tree, queries, radii, k, p):
    q = np.remainder(queries, tree.boxsize)
    radius = radii[2]
    indices, distances = sorted_knn(tree, queries, k, p)
    bounded_indices, bounded_distances = sorted_knn(tree, queries, k, p, bound=radius)
    return dict(
        p=str(p),
        indices=indices,
        distances=distances,
        bounded_indices=bounded_indices,
        bounded_distances=bounded_distances,
        radius=tree.query_ball_point(q, radius, p=p, return_sorted=True).tolist(),
        pairs=sorted(tree.query_pairs(radius, p=p)),
        counts=[int(tree.count_neighbors(tree, r, p=p)) for r in radii],
    )


def write_case(body, case, k):
    name = case["name"]
    size = case["boxsize"]
    boxsize = f"PerAxis({mbt_floats(size)})" if isinstance(size, list) else f"Uniform({mbt_float(size)})"
    body.append(f"""
///|
fn periodic_fixture_{name}() -> (@kdtree.Points, @kdtree.BoxSize, Array[FixedArray[Double]]) raise {{
  (@kdtree.Points::from_rows({mbt_rows(case["points"], mbt_floats)}),
   @kdtree.BoxSize::{boxsize}, {mbt_rows(case["queries"], mbt_floats)})
}}
""")
    tree = cKDTree(case["points"], boxsize=size)
    radii = case["radii"]
    expected = []
    for p, metric in METRICS:
        want = expected_for(tree, case["queries"], radii, k, p)
        expected.append(want)
        pairs = mbt_ints(i for pair in want["pairs"] for i in pair)
        body.append(f"""
///|
test "golden periodic {name} {metric}" {{
  let (points, boxsize, queries) = periodic_fixture_{name}()
  check_periodic_golden(points, boxsize, queries, @kdtree.Metric::{metric}, {k},
    {mbt_rows(want["indices"], mbt_ints)}, {mbt_rows(want["distances"], mbt_floats)},
    {mbt_rows(want["bounded_indices"], mbt_ints)},
    {mbt_rows(want["bounded_distances"], mbt_floats)},
    {mbt_rows(want["radius"], mbt_ints)}, {pairs},
    {mbt_floats(radii)}, {mbt_ints(want["counts"])})
}}
""")
    return {**case, "k": k, "expected": expected}


def write_periodic_goldens():
    body = []
    fixtures = [write_case(body, case, k=5) for case in cases()]
    count = sum(len(case["expected"]) for case in fixtures)
    payload = dict(scipy=scipy.__version__, cases=fixtures)
    write_json_text(GOLDEN / "periodic.json", json.dumps(payload))
    path = ROOT / "golden_periodic_gen_test.mbt"
    write_moonbit(path, "".join(body))
    print("wrote", path.relative_to(ROOT), f"({count} golden tests)")
    return count
