# Changelog

## Unreleased

- Added periodic boundary support (`BoxSize::Uniform` and `BoxSize::PerAxis`) via the
  optional `boxsize?` parameter on `KdTree::new` and the `--boxsize` CLI option across all
  k-NN, radius, box (including seam-crossing `lo > hi`), pairs, and neighbor-count queries.
- Added `KdTree::distance_to` to measure point-to-query distances in the tree's Cartesian or
  periodic geometry.
- Added `KdTree::count_neighbors` and `KdTree::count_neighbors_many` for 64-bit cumulative
  pair counts under L1, L2, and L∞. Both methods include the radius boundary and count
  self-pairs and both orders of qualifying pairs in a self-join.
