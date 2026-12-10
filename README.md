# kdtree

Exact nearest-neighbour search for MoonBit: build a k-d tree over points once, then ask for the k nearest points, everything within a radius, or everything inside a box -- results checked point-for-point against SciPy's cKDTree.

> **Status: under development** for the MoonBit Hackathon 2026 (December round).
> Sections marked *TODO* are filled in as features land; nothing below is claimed until it has a test.

## Install

```bash
moon add Quietcatalpa/kdtree
```

## Quick start

*TODO -- a runnable example with its real output.*

```bash
moon run cmd/main -- --points cities.csv --query 116.4,39.9 --k 3
```

## API at a glance

*TODO*

## How it is verified

Every numeric result is compared against SciPy 1.15.3 scipy.spatial.cKDTree (BSD-3-Clause).
`tools/gen_golden.py` regenerates the expected values into `testdata/golden/`
(pinned versions in `tools/requirements.txt`); `moon test` checks them.

```bash
python -m pip install -r tools/requirements.txt
python tools/gen_golden.py
moon test
```

## Not in scope

- Approximate nearest-neighbour search (use an HNSW library such as yiwnagmolu/moonhnsw)
- Insert / delete after build (the tree is static; rebuild instead)
- Metrics other than Minkowski p = 1, 2, infinity
- GPU or SIMD acceleration

## Known limitations

*None recorded yet.*

## Development notes

AI tools were used to help write code, tests and documentation. Design decisions,
scope and the verification method (golden tests against the reference
implementation) are the author's, and every result is checked by the tests above.

## References

- SciPy 1.15.3 `scipy.spatial.cKDTree` -- reference implementation for all golden tests (BSD-3-Clause). No code is copied.
- Bentley (1975), 'Multidimensional binary search trees used for associative searching'.
- Friedman, Bentley & Finkel (1977), 'An algorithm for finding best matches in logarithmic expected time'.
- Maneewongvatana & Mount (1999), 'It's okay to be skinny, if your friends are fat' -- sliding-midpoint splitting.

## License

MIT -- see [LICENSE](LICENSE).
