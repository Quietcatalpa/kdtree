# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.2] - 2026-12-28

### Added

- CI also runs the quick start, the reviewer script and the tests on Windows and on ARM Linux, native backend included.

### Documentation

- Every documented command now works as the first one on a fresh clone: the quick start includes `moon update`, and commands no longer pass `--frozen`, which fails until the dependencies have been installed.
- The README lists every third-party project in one table, with its link, license, and what it is used for.

## [0.3.1] - 2026-12-22

### Added

- CI requires the test suite to pass on the `native` backend as well.

### Fixed

- CSV files that are not UTF-8 (Excel's default "CSV" on Chinese Windows) are reported as such instead of printing garbled labels or an unknown column.

## [0.3.0] - 2026-12-15

### Fixed

- Exit with status 2 for CLI usage and input errors.
- Validate CLI flags and missing values before selecting a query mode. Accept a UTF-8 BOM on the header and reject unterminated CSV quotes.

### Added

- Exercise the real CLI and an in-memory JS export in CI, including changed inputs.
- Added a Chinese guide with a tested reviewer workflow and benchmark details.
- Reproducible cross-runtime benchmarks with checked results in `tools/compare.py`.
- `Show` for `KdError`, so callers can print validation errors with the relevant dimensions or argument details.

### Documentation

- Documented consumer package imports, offline workspace setup, runnable library examples, and the types used for batch queries.

## [0.2.0] - 2026-12-12

### Added

- Periodic boundary support (`BoxSize::Uniform` and `BoxSize::PerAxis`) via the optional `boxsize?` parameter on `KdTree::new` and `--boxsize` in the CLI, supporting toroidal k-NN, radius, seam-crossing box (`lo > hi`), pairs, and neighbor-count queries.
- `KdTree::distance_to` to measure point-to-query distances in Cartesian or periodic geometry.
- Dual-tree neighbor counting via `KdTree::count_neighbors` and `KdTree::count_neighbors_many` for scalar and batched cumulative 64-bit pair counts under L1, L2, and L∞.
- Deterministic DBSCAN clustering example (`examples/dbscan`) built on `KdTree::radius_many`, with SciPy `cKDTree` golden tests.
- Complete `///` API doc comments with runnable doc tests across all public packages, a reorganized `README.md` with table of contents and feature overview, and this `CHANGELOG.md`.

### Changed

- `KdTree::count_within` now accumulates matched subtree sizes directly during traversal without collecting or sorting point indices.
- Large k-NN queries (`min(k, n) > 32`) now maintain candidates in a bounded binary max-heap instead of shifting sorted arrays.
- Reorganized internal modules across the core library (point storage, metrics, validation, exhaustive reference), CLI (`args`, `csv`, `execute`, `render`), and SciPy golden test generators while preserving public contracts.

## [0.1.0] - 2026-12-11

### Added

- Validated row-major point storage (`Points::from_rows`, `Points::at`, `Points::point`), Minkowski metrics (`Metric::Manhattan`, `Euclidean`, `Chebyshev`) with power-of-two scaling for L2 at extreme magnitudes, and explicit error diagnostics (`KdError`).
- Iterative sliding-midpoint `KdTree` construction (`KdTree::new`, `node_count`, `depth`) and exact spatial queries (`knn`, `knn_many`, `knn_with_stats`, `within_radius`, `radius_many`, `within_radius_with_stats`, `count_within`, `within_box`, `within_box_with_stats`, `pairs_within`, `pairs_within_with_stats`) with deterministic tie-breaking by ascending index.
- Exhaustive reference functions (`brute_knn`, `brute_radius`, `brute_box`) sharing argument validation with the tree.
- Command-line tool (`cmd/main` and `cli`) supporting CSV point tables, `--cols` and `--label` selection, single and batch queries, plain-text and `--json` output, and search statistics.
- Reproducible examples and benchmarks: reviewer quick-start (`examples/quickstart`), two-moons k-NN classifier (`examples/moons`, `examples/knn_classify`), search-work sampler (`examples/work_stats`), and `wasm-gc`/JS benchmarks (`examples/bench`).
- Automated verification against SciPy 1.15.3 `cKDTree` golden fixtures and exhaustive reference search, CI workflow, and MIT license.
