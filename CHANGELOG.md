# Changelog

## Unreleased

- Added `KdTree::count_neighbors` and `KdTree::count_neighbors_many` for 64-bit cumulative
  pair counts under L1, L2, and L∞. Both methods include the radius boundary and count
  self-pairs and both orders of qualifying pairs in a self-join.
