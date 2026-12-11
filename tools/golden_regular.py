"""Golden queries on the original seeded continuous datasets."""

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
    write_json_text,
    write_moonbit,
)

def cases():
    rng = np.random.default_rng(20261211)
    out = {}
    out["uniform2d_500"] = rng.uniform(-1.0, 1.0, size=(500, 2)).round(6)
    out["gauss5d_300"] = rng.normal(size=(300, 5)).round(6)
    centers = rng.uniform(-5, 5, size=(4, 3))
    pts = np.vstack([c + 0.3 * rng.normal(size=(100, 3)) for c in centers])
    out["clusters3d_400"] = pts.round(6)
    out["line1d_200"] = np.sort(rng.uniform(0, 100, size=(200, 1)), axis=0).round(6)
    return out, rng


def add_batch_goldens(body, name, tree, queries, payload):
    payload["knn_many"] = []
    payload["radius_many"] = []
    body.append(f"""
///|
fn queries_{name}() -> Array[FixedArray[Double]] {{
  {mbt_rows(queries, mbt_floats)}
}}
""")
    for p, metric in METRICS:
        # Share one radius across rows, with a mix of shorter and longer results.
        ninth = tree.query(queries, k=9, p=p)[0][:, -1]
        radius = float(np.median(ninth) * 1.0000001)
        for k, bound in [(1, math.inf), (5, math.inf), (17, math.inf), (17, radius)]:
            d, idx = tree.query(queries, k=k, p=p, distance_upper_bound=bound)
            distances, indices = [], []
            for d_row, i_row in zip(d.reshape(-1, k), idx.reshape(-1, k)):
                # SciPy pads missing neighbours with distance inf and index n.
                present = i_row < tree.n
                distances.append(d_row[present].tolist())
                indices.append(i_row[present].tolist())
            expected, bounded = bounded_knn_expected(p, k, distances, indices, bound)
            payload["knn_many"].append(expected)
            body.append(f"""
///|
test "golden kdtree {name} knn_many {metric} k={k}{bounded}" {{
  check_knn_many(points_{name}(), queries_{name}(), {k}, @kdtree.Metric::{metric},
    {mbt_float(bound)}, {mbt_rows(indices, mbt_ints)}, {mbt_rows(distances, mbt_floats)})
}}
""")
        inside = tree.query_ball_point(queries, radius, p=p, return_sorted=True).tolist()
        payload["radius_many"].append(dict(p=str(p), r=radius, i=inside))
        body.append(f"""
///|
test "golden kdtree {name} radius_many {metric}" {{
  check_radius_many(points_{name}(), queries_{name}(), {mbt_float(radius)},
    @kdtree.Metric::{metric}, {mbt_rows(inside, mbt_ints)})
}}
""")
    return len(payload["knn_many"]) + len(payload["radius_many"])


def append_point_query_cases(body, name, tree, queries, payload):
    count = 0
    for qi, q in enumerate(queries):
        for p, metric in METRICS:
            for k in [1, 5, 17]:
                d, idx = tree.query(q, k=k, p=p)
                d = np.atleast_1d(d)
                idx = np.atleast_1d(idx)
                payload["knn"].append(dict(q=qi, p=str(p), k=k, d=d.tolist(), i=idx.tolist()))
                body.append(f"""
///|
test "golden kdtree {name} knn q{qi} {metric} k={k}" {{
  check_knn(points_{name}(), {mbt_floats(q)}, {k}, @kdtree.Metric::{metric}, {mbt_ints(idx)}, {mbt_floats(d)})
}}
""")
                count += 1
            # radius: the distance to the 9th neighbour, nudged so no point sits on the boundary
            d9 = tree.query(q, k=9, p=p)[0][-1]
            r = float(np.nextafter(d9, np.inf) * 1.0000001)
            inside = tree.query_ball_point(q, r, p=p, return_sorted=True)
            payload["radius"].append(dict(q=qi, p=str(p), r=r, i=list(map(int, inside))))
            body.append(f"""
///|
test "golden kdtree {name} radius q{qi} {metric}" {{
  check_radius(points_{name}(), {mbt_floats(q)}, {mbt_float(r)}, @kdtree.Metric::{metric}, {mbt_ints(inside)})
}}
""")
            count += 1
    return count


def write_regular_goldens():
    data, rng = cases()
    body = []
    batch_body = []
    count = 0
    batch_count = 0
    for name, pts in data.items():
        dim = pts.shape[1]
        tree = cKDTree(pts)
        body.append(f"""
///|
fn points_{name}() -> @kdtree.Points raise {{
  @kdtree.Points::from_rows({mbt_rows(pts, mbt_floats)})
}}
""")
        queries = rng.uniform(pts.min(axis=0) - 0.2, pts.max(axis=0) + 0.2, size=(8, dim)).round(6)
        payload = dict(scipy=scipy.__version__, points=pts.tolist(), queries=queries.tolist(), knn=[], radius=[])
        count += append_point_query_cases(body, name, tree, queries, payload)
        # all pairs closer than a radius chosen to give a few hundred pairs
        r_pairs = {
            "uniform2d_500": 0.04,
            "gauss5d_300": 0.9,
            "clusters3d_400": 0.12,
            "line1d_200": 0.3,
        }[name]
        for p, metric in METRICS:
            pairs = sorted(tree.query_pairs(r_pairs, p=p))
            payload.setdefault("pairs", []).append(dict(p=str(p), r=r_pairs, pairs=pairs))
            flat = [v for pr in pairs for v in pr]
            body.append(f"""
///|
test "golden kdtree {name} pairs {metric}" {{
  check_pairs(points_{name}(), {mbt_float(r_pairs)}, @kdtree.Metric::{metric}, {mbt_ints(flat)})
}}
""")
            count += 1
        batch_count += add_batch_goldens(batch_body, name, tree, queries, payload)
        write_json_text(GOLDEN / f"{name}.json", json.dumps(payload))
    path = ROOT / "golden_gen_test.mbt"
    write_moonbit(path, "".join(body + batch_body))
    print("wrote", path.relative_to(ROOT), f"({count + batch_count} golden tests, {batch_count} batch)")
    return count + batch_count
