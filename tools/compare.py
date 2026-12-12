"""Reproduce the release-mode comparison from the repository root."""
import os
from pathlib import Path
import subprocess
from statistics import median
from time import perf_counter

for key in ("OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS"):
    os.environ[key] = "1"

import numpy as np
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[1]


def moon(target):
    proc = subprocess.run(
        ["moon", "run", "--frozen", "--release", "--target", target, "tools/compare"],
        cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True,
    )
    rows = {}
    for line in proc.stdout.splitlines():
        n, k, *values = line.split(",")
        rows.setdefault((int(n), int(k)), []).append(list(map(float, values)))
    return rows


def inputs(size):
    state = 20261212
    for _ in range(size):
        state = state * 48271 % 2147483647
        yield state / 2147483647


def reference(n, dim):
    values = np.fromiter(inputs((n + 64) * dim), float).reshape(-1, dim)
    points, queries = values[:n], values[n:]

    def build(data=points):
        return cKDTree(data, leafsize=16, balanced_tree=False, compact_nodes=False)

    tree, other = build(), build(queries)
    radius = 0.05
    expected = [tree.query(queries, 5)[1].sum(), tree.count_neighbors(other, radius)]
    tasks = [(1, build), (10, lambda: tree.query(queries, 1)),
             (10, lambda: tree.query(queries, 5)),
             (10, lambda: tree.query_ball_point(queries, radius, return_sorted=True)),
             (1, lambda: tree.count_neighbors(other, radius))]
    samples = []
    for _ in range(4):
        row = []
        for reps, action in tasks:
            start = perf_counter()
            for _ in range(reps):
                action()
            row.append(1000 * (perf_counter() - start) / reps)
        samples.append(row)
    return list(map(median, zip(*samples[1:]))), expected


def main():
    results = [moon(t) for t in ("wasm-gc", "js")]
    columns = [f"{runtime}_{op}_ms" for runtime in ("scipy", "wasm_gc", "js")
               for op in ("build", "knn1", "knn5", "radius", "count")]
    print("n", "d", *columns, sep=",")
    for key in [(n, d) for n in (10000, 100000) for d in (2, 3, 5, 8)]:
        timings, expected = reference(*key)
        for backend in results:
            samples = np.array(backend[key])
            if samples.shape != (3, len(timings) + len(expected)):
                raise ValueError(f"unexpected sample shape for {key}")
            for sample in samples:
                np.testing.assert_allclose(sample[-len(expected):], expected,
                                           rtol=0, atol=0, equal_nan=False)
        values = list(timings)
        for backend in results:
            values.extend(np.median(backend[key], axis=0)[:len(timings)])
        print(*key, *(f"{v:.4f}" for v in values), sep=",", flush=True)


if __name__ == "__main__":
    main()
