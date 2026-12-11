"""Golden deterministic DBSCAN labels using SciPy cKDTree."""

import json
import math

import numpy as np
import scipy
from scipy.spatial import cKDTree

from golden_common import (
    GOLDEN,
    ROOT,
    mbt_float,
    mbt_floats,
    mbt_ints,
    mbt_rows,
    write_json_text,
    write_moonbit,
)


def dbscan_scipy(points, eps, min_samples, p=2.0):
    """Deterministic DBSCAN matching the MoonBit example rules."""
    n = len(points)
    if n == 0:
        return []
    tree = cKDTree(points)
    neighbors = tree.query_ball_point(points, eps, p=p, return_sorted=True)
    is_core = [len(nb) >= min_samples for nb in neighbors]
    labels = [-1] * n
    cluster_id = 0
    for seed in range(n):
        if not is_core[seed] or labels[seed] != -1:
            continue
        labels[seed] = cluster_id
        stack = [seed]
        while stack:
            u = stack.pop()
            for v in neighbors[u]:
                if is_core[v] and labels[v] == -1:
                    labels[v] = cluster_id
                    stack.append(v)
        cluster_id += 1
    for i in range(n):
        if not is_core[i]:
            for nb in neighbors[i]:
                if is_core[nb]:
                    labels[i] = labels[nb]
                    break
    return labels


def make_moons_with_noise(seed=20261215, n_moons=200, n_noise=20, noise=0.08):
    rng = np.random.default_rng(seed)
    t = rng.uniform(0.0, math.pi, size=n_moons)
    half = np.arange(n_moons) % 2
    x = np.where(half == 0, np.cos(t), 1.0 - np.cos(t))
    y = np.where(half == 0, np.sin(t), 0.5 - np.sin(t))
    pts = np.column_stack([x, y]) + rng.uniform(-noise, noise, size=(n_moons, 2))
    outliers = np.column_stack([
        rng.uniform(-1.4, 2.4, size=n_noise),
        rng.uniform(-0.9, 1.4, size=n_noise),
    ])
    return np.vstack([pts, outliers]).round(6).tolist()


def cases():
    rng = np.random.default_rng(20261216)
    grid_pts = rng.integers(-2, 4, size=(40, 2)).astype(float)
    grid_pts[-6:] = grid_pts[:6]
    border_chain = [
        [0.0, 0.0], [0.0, 0.4], [0.0, -0.4], [0.5, 0.0], [1.3, 0.0],
        [4.8, 0.5], [5.4, 0.5], [5.4, 0.9], [5.4, 0.1],
        [2.1, 0.0], [2.1, 0.4], [2.9, 0.5], [3.4, 0.5], [2.9, 0.9], [2.9, 0.1],
        [4.1, 0.5], [10.0, 10.0],
    ]
    duplicates = [
        [0.0, 0.0], [0.0, 0.0], [0.0, 0.0],
        [1.0, 0.0], [1.0, 0.0], [5.0, 5.0],
    ]
    isolated = [[float(i * 2), float(i * 2)] for i in range(6)]
    return [
        ("two_moons_noise", make_moons_with_noise(), 0.25, 5, 2.0, "Euclidean"),
        ("border_chain_tie", border_chain, 1.0, 4, 2.0, "Euclidean"),
        ("duplicates_zero_eps", duplicates, 0.0, 2, 2.0, "Euclidean"),
        ("grid_manhattan", grid_pts.tolist(), 1.5, 3, 1.0, "Manhattan"),
        ("grid_chebyshev", grid_pts.tolist(), 1.0, 3, math.inf, "Chebyshev"),
        ("empty_points", [], 0.5, 3, 2.0, "Euclidean"),
        ("all_noise", isolated, 0.2, 3, 2.0, "Euclidean"),
    ]


def write_dbscan_goldens():
    body = []
    fixtures = []
    for name, points, eps, min_samples, p, metric in cases():
        labels = dbscan_scipy(points, eps, min_samples, p=p)
        fixtures.append(
            dict(
                name=name,
                points=points,
                eps=eps,
                min_samples=min_samples,
                p=str(p),
                metric=metric,
                labels=labels,
            )
        )
        points_expr = (
            "@kdtree.Points::from_rows([], empty_dim=2)"
            if len(points) == 0
            else f"@kdtree.Points::from_rows({mbt_rows(points, mbt_floats)})"
        )
        body.append(
            f"""
///|
test "golden dbscan {name}" {{
  let points = {points_expr}
  check_dbscan_golden(
    points,
    {mbt_float(eps)},
    {min_samples},
    @kdtree.Metric::{metric},
    {mbt_ints(labels)},
  )
}}
"""
        )
    payload = dict(scipy=scipy.__version__, cases=fixtures)
    write_json_text(GOLDEN / "dbscan.json", json.dumps(payload))
    path = ROOT / "examples" / "dbscan" / "golden_dbscan_gen_wbtest.mbt"
    write_moonbit(path, "".join(body))
    print("wrote", path.relative_to(ROOT), f"({len(fixtures)} golden tests)")
    return len(fixtures)
