"""Golden cumulative pair counts on synthetic point sets."""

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
    write_json_text,
    write_moonbit,
)


def cases():
    rng = np.random.default_rng(20261211)
    grid = [[x, y] for x in range(5) for y in range(4)]
    shifted = [[x, y] for x in range(3, 8) for y in range(2, 5)]
    return [
        ("grid_cross", grid, shifted, 1, [0, 1, 1.5, 2, 5, 20]),
        ("grid_self", grid, None, 1, [0, 1, 1.5, 2, 5, 20]),
        ("duplicates", [[0, 0], [0, 0], [3, 4]], [[0, 0], [3, 4], [3, 4], [6, 8]],
         0, [0, 1, 4, 5, 7, 10, 14]),
        ("continuous", rng.normal(size=(17, 3)).round(4).tolist(),
         rng.normal(size=(23, 3)).round(4).tolist(), 2, [0, 0.25, 1, 1.5, 3, 20]),
    ]


def write_points(body, name, rows):
    body.append(f"""
///|
fn count_points_{name}() -> @kdtree.Points raise {{
  @kdtree.Points::from_rows({mbt_rows(rows, mbt_floats)})
}}
""")


def append_case(body, name, points, other, scalar_radius, radii):
    write_points(body, name, points)
    tree = cKDTree(points)
    right_tree = tree
    right_points = "None"
    if other is not None:
        write_points(body, f"{name}_other", other)
        right_tree = cKDTree(other)
        right_points = f"Some(count_points_{name}_other())"
    expected = []
    for p, metric in METRICS:
        scalar = int(tree.count_neighbors(right_tree, scalar_radius, p=p))
        cumulative = tree.count_neighbors(right_tree, radii, p=p).tolist()
        expected.append(dict(p=str(p), scalar=scalar, cumulative=cumulative))
        body.append(f"""
///|
test "golden count_neighbors {name} {metric}" {{
  check_count_neighbors(count_points_{name}(), {right_points},
    @kdtree.Metric::{metric}, {mbt_float(scalar_radius)}, {scalar},
    {mbt_floats(radii)}, {mbt_ints(cumulative)})
}}
""")
    return dict(name=name, points=points, other=other, scalar_radius=scalar_radius,
                radii=radii, expected=expected)


def write_count_neighbors_goldens():
    body = []
    fixtures = [append_case(body, *case) for case in cases()]
    count = sum(len(case["expected"]) for case in fixtures)
    payload = dict(scipy=scipy.__version__, cases=fixtures)
    write_json_text(GOLDEN / "count_neighbors.json", json.dumps(payload))
    path = ROOT / "golden_count_neighbors_gen_test.mbt"
    write_moonbit(path, "".join(body))
    print("wrote", path.relative_to(ROOT), f"({count} golden tests)")
    return count
