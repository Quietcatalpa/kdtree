// A static k-d tree with the sliding-midpoint splitting rule
// (Maneewongvatana and Mount 1999), the rule SciPy's cKDTree uses: each
// node is cut at the middle of its widest side, and if that leaves one side
// empty the cut slides to the nearest point. Every node keeps the tight
// bounding box of its points, which queries use to skip whole subtrees.

///|
priv struct Node {
  /// Points of this node are `index[start..<end]`.
  start : Int32
  end : Int32
  /// Splitting dimension, or -1 for a leaf.
  split_dim : Int32
  left : Int32
  mut right : Int32
  /// Tight bounding box of the node's points.
  lo : FixedArray[Double]
  hi : FixedArray[Double]
}

///|
/// A static sliding-midpoint k-d tree over a fixed set of points.
///
/// Build a tree once with `KdTree::new`, then run exact k-NN, radius, box,
/// pair, or dual-tree neighbor-count queries in Cartesian or periodic geometry.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 0.0], [3.0, 4.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   assert_eq(tree.knn([0.1, 0.0], 1).map(nb => nb.index), [0])
/// }
/// ```
pub struct KdTree {
  /// Validated point set indexed by this tree.
  points : Points
  /// Maximum number of points stored in a leaf (unless all points in a node coincide).
  leaf_size : Int32
  priv index : FixedArray[Int32]
  priv nodes : Array[Node]
  priv periodic : Periodic?
}

///|
fn KdTree::bounds(
  self : KdTree,
  start : Int32,
  end : Int32,
) -> (FixedArray[Double], FixedArray[Double]) {
  let d = self.points.dim
  let lo = FixedArray::make(d, @double.infinity)
  let hi = FixedArray::make(d, @double.neg_infinity)
  for p in start..<end {
    let i = self.index[p]
    for j in 0..<d {
      let v = self.points.at(i, j)
      if v < lo[j] {
        lo[j] = v
      }
      if v > hi[j] {
        hi[j] = v
      }
    }
  }
  (lo, hi)
}

///|
fn KdTree::partition(
  self : KdTree,
  start : Int32,
  end : Int32,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> (Int32, Int32)? {
  if end - start <= self.leaf_size {
    return None
  }
  // widest side of the box
  let mut dim = 0
  let mut width = -1.0
  for j in 0..<self.points.dim {
    if hi[j] - lo[j] > width {
      width = hi[j] - lo[j]
      dim = j
    }
  }
  if width <= 0.0 {
    // all points coincide: keep them in one leaf
    return None
  }
  let split = 0.5 * (lo[dim] + hi[dim])
  // partition: coordinate < split to the left
  let mut mid = start
  for p in start..<end {
    if self.points.at(self.index[p], dim) < split {
      let t = self.index[p]
      self.index[p] = self.index[mid]
      self.index[mid] = t
      mid = mid + 1
    }
  }
  if mid == start {
    // slide the cut down to the smallest point
    let mut best = start
    for p in start..<end {
      if self.points.at(self.index[p], dim) <
        self.points.at(self.index[best], dim) {
        best = p
      }
    }
    let t = self.index[start]
    self.index[start] = self.index[best]
    self.index[best] = t
    mid = start + 1
  } else if mid == end {
    // slide the cut up to the largest point
    let mut best = start
    for p in start..<end {
      if self.points.at(self.index[p], dim) >
        self.points.at(self.index[best], dim) {
        best = p
      }
    }
    let t = self.index[end - 1]
    self.index[end - 1] = self.index[best]
    self.index[best] = t
    mid = end - 1
  }
  Some((dim, mid))
}

///|
fn KdTree::build(self : KdTree) -> Unit {
  let stack : Array[(Int32, Int32, Int32?)] = [(0, self.points.n, None)]
  while stack.pop() is Some((start, end, right_of)) {
    let id = self.nodes.length()
    if right_of is Some(parent) {
      self.nodes[parent].right = id
    }
    let (lo, hi) = self.bounds(start, end)
    let node = match self.partition(start, end, lo, hi) {
      None => { start, end, split_dim: -1, left: -1, right: -1, lo, hi, }
      Some((dim, mid)) => {
        // In preorder the left child is next. Link the right child once
        // its position is known after building the entire left subtree.
        stack.push((mid, end, Some(id)))
        stack.push((start, mid, None))
        { start, end, split_dim: dim, left: id + 1, right: -1, lo, hi, }
      }
    }
    self.nodes.push(node)
  }
}

///|
/// Builds a static sliding-midpoint k-d tree over `points`.
///
/// An empty `points` produces a tree with `node_count() == 0` and `depth() == 0`.
///
/// Parameters:
/// - `points`: Validated point set to index.
/// - `leaf_size`: Maximum points per leaf (default `16`, matching SciPy); must be at least `1`.
/// - `boxsize`: Optional periodic boundary lengths (`Uniform` or `PerAxis`). When set,
///   all coordinates in `points` must lie in `[0, L)` for each period `L`.
///
/// Errors:
/// - `KdError::BadArgument` if `leaf_size < 1`, if any `boxsize` length is non-positive
///   or non-finite, or if any point lies outside `[0, L)`.
/// - `KdError::DimensionMismatch` if `boxsize` is `PerAxis` with length `!= points.dim`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.25, 0.25], [7.75, 0.25]])
///   let tree = @kdtree.KdTree::new(pts, leaf_size=4, boxsize=Uniform(8.0))
///   assert_eq(tree.node_count(), 1)
///   assert_eq(tree.depth(), 1)
/// }
/// ```
pub fn KdTree::new(
  points : Points,
  leaf_size~ : Int32 = 16,
  boxsize? : BoxSize,
) -> KdTree raise KdError {
  if leaf_size < 1 {
    raise BadArgument("leaf_size must be at least 1")
  }
  let periodic = match boxsize {
    Some(size) => Some(Periodic::new(points, size))
    None => None
  }
  let t : KdTree = {
    points,
    leaf_size,
    index: FixedArray::makei(points.n, i => i),
    nodes: [],
    periodic,
  }
  if points.n > 0 {
    t.build()
  }
  t
}

///|
/// Returns the total number of internal and leaf nodes in the tree (`0` when empty).
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0], [2.0]])
///   let tree = @kdtree.KdTree::new(pts, leaf_size=1)
///   assert_eq(tree.node_count(), 5)
/// }
/// ```
pub fn KdTree::node_count(self : KdTree) -> Int32 {
  self.nodes.length()
}

///|
/// Returns the depth of the deepest leaf (`0` when empty, `1` for a single leaf).
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0]])
///   assert_eq(@kdtree.KdTree::new(pts, leaf_size=2).depth(), 1)
///   assert_eq(@kdtree.KdTree::new(pts, leaf_size=1).depth(), 2)
/// }
/// ```
pub fn KdTree::depth(self : KdTree) -> Int32 {
  if self.nodes.is_empty() {
    return 0
  }
  let stack = [(0, 1)]
  let mut deepest = 0
  while stack.pop() is Some((id, level)) {
    if level > deepest {
      deepest = level
    }
    let nd = self.nodes[id]
    if nd.split_dim >= 0 {
      stack.push((nd.right, level + 1))
      stack.push((nd.left, level + 1))
    }
  }
  deepest
}

///|
/// A neighbor returned by a k-NN query: its zero-based input index and distance.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [2.0]])
///   let nb = @kdtree.KdTree::new(pts).knn([0.5], 1)[0]
///   assert_eq(nb.index, 0)
///   assert_eq(nb.distance, 0.5)
/// }
/// ```
#derive(Debug, Eq)
pub struct Neighbor {
  /// Zero-based index of the point in `Points`.
  index : Int32
  /// Distance from the query point under the selected metric and geometry.
  distance : Double
}

///|
/// Orders two neighbors by ascending `distance`, breaking exact ties by ascending `index`.
///
/// Parameters:
/// - `other`: Neighbor to compare against `self`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [2.0]])
///   let nn = @kdtree.KdTree::new(pts).knn([1.0], 2)
///   assert_true(nn[0].compare_to(nn[1]) < 0)
/// }
/// ```
pub fn Neighbor::compare_to(self : Neighbor, other : Neighbor) -> Int32 {
  let c = self.distance.compare(other.distance)
  if c != 0 {
    c
  } else {
    self.index.compare(other.index)
  }
}

///|
fn[G : Geometry] KdTree::knn_search(
  self : KdTree,
  q : FixedArray[Double],
  metric : Metric,
  bound : Double,
  best : Best,
  stats : SearchStats,
  geometry : G,
) -> Unit {
  // Always enter the root. Recheck each pending child against the current
  // best candidates, which may have improved while visiting its sibling.
  let bounded = !bound.is_inf()
  let stack = [(0, @double.neg_infinity)]
  while stack.pop() is Some((id, distance)) {
    if bounded && distance >= bound {
      continue
    }
    if best.full() && distance > best.worst_distance() {
      continue
    }
    stats.nodes_visited = stats.nodes_visited + 1
    let nd = self.nodes[id]
    if nd.split_dim < 0 {
      for p in nd.start..<nd.end {
        let i = self.index[p]
        stats.distance_evals = stats.distance_evals + 1
        let d = geometry.point_distance(self.points, i, q, metric)
        if (!bounded || d < bound) && best.accepts(d, i) {
          best.insert(d, i)
        }
      }
    } else {
      let dl = self.nodes[nd.left].min_distance(q, q, metric, geometry)
      let dr = self.nodes[nd.right].min_distance(q, q, metric, geometry)
      if dl <= dr {
        stack.push((nd.right, dr))
        stack.push((nd.left, dl))
      } else {
        stack.push((nd.left, dl))
        stack.push((nd.right, dr))
      }
    }
  }
}

///|
/// Finds up to `k` nearest points to `q`, ordered by distance then ascending index.
///
/// A finite `upper_bound` is exclusive (`distance < upper_bound`), which may return
/// fewer than `k` neighbors. The default infinite bound also returns points whose
/// Euclidean distance overflows to `@double.infinity`.
///
/// Parameters:
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `k`: Maximum number of neighbors to return; must be at least `1`.
/// - `metric`: Distance metric (default `Euclidean`).
/// - `upper_bound`: Exclusive upper bound on distance (default `@double.infinity`);
///   must be positive and not `NaN`.
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `k < 1` or `upper_bound <= 0.0` or `upper_bound.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 0.0], [0.0, 1.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   assert_eq(tree.knn([0.0, 0.0], 2).map(nb => nb.index), [0, 1])
/// }
/// ```
pub fn KdTree::knn(
  self : KdTree,
  q : FixedArray[Double],
  k : Int32,
  metric~ : Metric = Euclidean,
  upper_bound~ : Double = @double.infinity,
) -> Array[Neighbor] raise KdError {
  self.knn_with_stats(q, k, metric~, upper_bound~).0
}

///|
/// Runs `knn` for every query row in `queries`, returning results in input order.
///
/// Parameters:
/// - `queries`: `Array[FixedArray[Double]]`, with each vector of length `self.points.dim`.
/// - `k`: Maximum number of neighbors per query; validated even when `queries` is empty.
/// - `metric`: Distance metric (default `Euclidean`).
/// - `upper_bound`: Exclusive distance upper bound (default `@double.infinity`);
///   validated even when `queries` is empty.
///
/// Errors:
/// - `KdError::BadArgument` if `k < 1` or `upper_bound <= 0.0` or `upper_bound.is_nan()`.
/// - `KdError::DimensionMismatch` if any row in `queries` has length `!= self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `queries` is `NaN` or infinite.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [2.0], [5.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   let queries : Array[FixedArray[Double]] = [[0.2], [4.9]]
///   let res = tree.knn_many(queries, 1)
///   assert_eq(res.map(row => row[0].index), [0, 2])
/// }
/// ```
pub fn KdTree::knn_many(
  self : KdTree,
  queries : Array[FixedArray[Double]],
  k : Int32,
  metric~ : Metric = Euclidean,
  upper_bound~ : Double = @double.infinity,
) -> Array[Array[Neighbor]] raise KdError {
  if queries.is_empty() {
    check_knn_args(k, upper_bound)
  }
  queries.map(q => self.knn(q, k, metric~, upper_bound~))
}

///|
/// Work done by a single-query tree traversal.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0]])
///   let (_, stats) = @kdtree.KdTree::new(pts).knn_with_stats([0.0], 1)
///   assert_eq(stats.nodes_visited, 1)
///   assert_eq(stats.distance_evals, 2)
/// }
/// ```
pub struct SearchStats {
  /// Number of tree nodes entered after bounding-box pruning.
  mut nodes_visited : Int32
  /// Number of point-to-query distance calculations performed (`0` for box queries).
  mut distance_evals : Int32
}

///|
/// Runs `knn` and also returns `SearchStats` for the traversal.
///
/// Parameters:
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `k`: Maximum number of neighbors to return; must be at least `1`.
/// - `metric`: Distance metric (default `Euclidean`).
/// - `upper_bound`: Exclusive upper bound on distance (default `@double.infinity`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `k < 1` or `upper_bound <= 0.0` or `upper_bound.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0], [2.0]])
///   let (nn, stats) = @kdtree.KdTree::new(pts).knn_with_stats([0.0], 1)
///   assert_eq(nn.map(nb => nb.index), [0])
///   assert_true(stats.nodes_visited >= 1)
/// }
/// ```
pub fn KdTree::knn_with_stats(
  self : KdTree,
  q : FixedArray[Double],
  k : Int32,
  metric~ : Metric = Euclidean,
  upper_bound~ : Double = @double.infinity,
) -> (Array[Neighbor], SearchStats) raise KdError {
  let stats : SearchStats = { nodes_visited: 0, distance_evals: 0, }
  check_query(self.points, q)
  check_knn_args(k, upper_bound)
  let best = Best::new(k, self.points.n)
  if self.points.n > 0 {
    match self.periodic {
      Some(periodic) =>
        self.knn_search(
          periodic.wrap(q),
          metric,
          upper_bound,
          best,
          stats,
          periodic,
        )
      None => self.knn_search(q, metric, upper_bound, best, stats, Cartesian)
    }
  }
  (best.into_neighbors(), stats)
}
