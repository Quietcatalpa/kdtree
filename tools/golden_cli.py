"""Golden references for CLI JSON and the reviewer quickstart."""

import csv
import json
import math

import numpy as np
import scipy
from scipy.spatial import cKDTree

from golden_common import (
    CLI_METRICS,
    GOLDEN,
    ROOT,
    mbt_floats,
    mbt_ints,
    mbt_rows,
    sorted_knn,
    write_json_text,
    write_moonbit,
)


def mbt_text(lines, indent):
    return "\n".join(" " * indent + "#|" + line for line in lines)


def neighbor(labels, i, **fields):
    return dict(index=int(i), label=labels[i], **fields)


def add_cli_metric_cases(add_case, labels, tree, points, queries, first_query_csv, k, r):
    for metric, (p, _) in CLI_METRICS.items():
        indices, distances = sorted_knn(tree, queries, tree.n, p)
        by_index = [dict(zip(ids, ds)) for ids, ds in zip(indices, distances)]
        knn_rows = [
            dict(query=q.tolist(), neighbors=[neighbor(labels, i, distance=ds[i]) for i in ids[:k]])
            for q, ids, ds in zip(queries, indices, by_index)
        ]
        inside = tree.query_ball_point(queries, r, p=p, return_sorted=True)
        radius_rows = [
            dict(query=q.tolist(), neighbors=[neighbor(labels, i, distance=ds[i]) for i in ids])
            for q, ids, ds in zip(queries, inside, by_index)
        ]
        opts = ["--metric", metric]
        for name, query_args, rows in [
            ("single", ["--query", first_query_csv], slice(1)),
            ("batch", ["--queries", "queries.csv"], slice(None)),
        ]:
            add_case(f"{name} nearest {metric}", opts + query_args + ["--k", str(k)],
                     "nearest", metric=metric, k=k, queries=knn_rows[rows])
            add_case(f"{name} radius {metric}", opts + query_args + ["--radius", str(r)],
                     "radius", metric=metric, radius=r, queries=radius_rows[rows])
        pair_indices, pair_distances = sorted_knn(tree, points, tree.n, p)
        pair_by_index = [dict(zip(ids, ds)) for ids, ds in zip(pair_indices, pair_distances)]
        pairs = [
            dict(indices=[i, j], labels=[labels[i], labels[j]], distance=pair_by_index[i][j])
            for i, j in sorted(tree.query_pairs(r, p=p))
        ]
        add_case(f"pairs {metric}", opts + ["--pairs", str(r)],
                 "pairs", metric=metric, radius=r, pairs=pairs)


def write_cli_goldens():
    rng = np.random.default_rng(20261214)
    points = rng.integers([-8, -5], [9, 6], size=(18, 2))
    points[-4:] = points[:4]
    queries = np.array([[0, 0], points[0], [18, 18]])
    labels = [f"p{i}" for i in range(len(points))]
    tree = cKDTree(points)
    k, r = 4, 3.0

    def csv_row(row):
        return ",".join(map(str, row))

    points_csv = ["label,x,y"] + [
        f"{label},{csv_row(row)}" for label, row in zip(labels, points)
    ]
    queries_csv = [csv_row(row) for row in queries]

    body = [f"""
///|
let cli_golden_points : String =
{mbt_text(points_csv, 2)}

///|
let cli_golden_queries : String =
{mbt_text(queries_csv, 2)}
"""]
    cases = {}

    def add_case(name, args, mode, **fields):
        expected = dict(mode=mode, columns=["x", "y"], point_count=tree.n, **fields)
        cases[name] = dict(args=args, expected=expected)
        args_literal = json.dumps(args)
        expected_literal = mbt_text([json.dumps(expected)], 6)
        body.append(f"""
///|
test "golden CLI JSON {name}" {{
  check_cli_golden(cli_golden_points, cli_golden_queries, {args_literal}, (
{expected_literal}
  ))
}}
""")

    add_cli_metric_cases(add_case, labels, tree, points, queries, queries_csv[0], k, r)

    half_widths = np.array([4, 2])
    box_indices = cKDTree(points / half_widths).query_ball_point(
        [0, 0], 1.0, p=math.inf, return_sorted=True,
    )
    lo, hi = (-half_widths).tolist(), half_widths.tolist()
    add_case("box", ["--box", f"{csv_row(lo)}:{csv_row(hi)}"], "box",
             lo=lo, hi=hi, neighbors=[neighbor(labels, i) for i in box_indices])

    path = ROOT / "cli" / "golden_json_gen_test.mbt"
    write_moonbit(path, "".join(body))
    payload = dict(scipy=scipy.__version__, leaf_sizes=[1, 4, 32],
                   points_csv=points_csv, queries_csv=queries_csv, cases=cases)
    write_json_text(GOLDEN / "cli_json_grid.json", json.dumps(payload))
    print("wrote", path.relative_to(ROOT), f"({len(cases)} golden tests)")
    return len(cases)


def write_quickstart_golden():
    example = ROOT / "examples" / "quickstart"
    args = (example / "request.txt").read_text(encoding="utf-8").split()
    options = dict(zip(args[::2], args[1::2], strict=True))
    with (ROOT / options["--points"]).open(encoding="utf-8", newline="") as file:
        sites = list(csv.DictReader(file))
    points = [[float(site[axis]) for axis in ("x", "y")] for site in sites]
    labels = [site[options["--label"]] for site in sites]
    query = [float(value) for value in options["--query"].split(",")]
    k = int(options["--k"])
    p, metric = CLI_METRICS[options["--metric"]]
    (indices,), (distances,) = sorted_knn(cKDTree(points), [query], k, p)
    payload = dict(
        scipy=scipy.__version__, args=args, points=points, labels=labels,
        query=query, k=k, p=str(p), indices=indices, distances=distances,
    )
    write_json_text(GOLDEN / "quickstart.json", json.dumps(payload, indent=2) + "\n")
    path = ROOT / "quickstart_gen_test.mbt"
    write_moonbit(path, f"""
///|
test "reviewer quickstart matches SciPy and brute force" {{
  let points = @kdtree.Points::from_rows({mbt_rows(points, mbt_floats)})
  let query : FixedArray[Double] = {mbt_floats(query)}
  let metric = @kdtree.Metric::{metric}
  let tree = @kdtree.KdTree::new(points)
  let got = tree.knn(query, {k}, metric~)
  assert_scipy_neighbors(got, {mbt_ints(indices)}, {mbt_floats(distances)}, relative_tolerance=0.0)
  assert_eq(got, @kdtree.brute_knn(points, query, {k}, metric~))
}}
""")
    print("wrote", path.relative_to(ROOT), "(1 golden test)")
    return 1
