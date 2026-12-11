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
/// A k-d tree over a fixed set of points.
pub struct KdTree {
  points : Points
  /// Maximum number of points in a leaf.
  leaf_size : Int32
  priv index : FixedArray[Int32]
  priv nodes : Array[Node]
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
/// Builds the tree. `leaf_size` (default 16, as in SciPy) trades build time
/// against query time.
pub fn KdTree::new(
  points : Points,
  leaf_size~ : Int32 = 16,
) -> KdTree raise KdError {
  if leaf_size < 1 {
    raise BadArgument("leaf_size must be at least 1")
  }
  let t : KdTree = {
    points,
    leaf_size,
    index: FixedArray::makei(points.n, i => i),
    nodes: [],
  }
  if points.n > 0 {
    t.build()
  }
  t
}

///|
/// Number of nodes (for tests and statistics).
pub fn KdTree::node_count(self : KdTree) -> Int32 {
  self.nodes.length()
}

///|
/// Depth of the deepest leaf (a single leaf has depth 1).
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
/// Distance from `q` to the nearest point of a node's box.
fn KdTree::box_distance(
  self : KdTree,
  id : Int32,
  q : FixedArray[Double],
  metric : Metric,
) -> Double {
  let nd = self.nodes[id]
  metric.distance_by(self.points.dim, j => {
    if q[j] < nd.lo[j] {
      nd.lo[j] - q[j]
    } else if q[j] > nd.hi[j] {
      q[j] - nd.hi[j]
    } else {
      0.0
    }
  })
}

///|
/// A neighbour found by a query: its index in the input and its distance.
#derive(Debug, Eq)
pub struct Neighbor {
  index : Int32
  distance : Double
}

///|
/// Orders neighbours by distance, then by index (so ties are deterministic).
pub fn Neighbor::compare_to(self : Neighbor, other : Neighbor) -> Int32 {
  let c = self.distance.compare(other.distance)
  if c != 0 {
    c
  } else {
    self.index.compare(other.index)
  }
}

///|
/// The current best candidates, sorted by (distance, index).
priv struct Best {
  k : Int32
  dist : Array[Double]
  idx : Array[Int32]
}

///|
fn Best::full(self : Best) -> Bool {
  self.dist.length() >= self.k
}

///|
/// Whether (d, i) would enter the candidate list.
fn Best::accepts(self : Best, d : Double, i : Int32) -> Bool {
  if !self.full() {
    return true
  }
  let w = self.dist.length() - 1
  d < self.dist[w] || (d == self.dist[w] && i < self.idx[w])
}

///|
fn Best::insert(self : Best, d : Double, i : Int32) -> Unit {
  // position after all entries that sort before (d, i)
  let mut lo = 0
  let mut hi = self.dist.length()
  while lo < hi {
    let m = (lo + hi) / 2
    if self.dist[m] < d || (self.dist[m] == d && self.idx[m] < i) {
      lo = m + 1
    } else {
      hi = m
    }
  }
  self.dist.insert(lo, d)
  self.idx.insert(lo, i)
  if self.dist.length() > self.k {
    ignore(self.dist.pop())
    ignore(self.idx.pop())
  }
}

///|
fn KdTree::knn_search(
  self : KdTree,
  q : FixedArray[Double],
  metric : Metric,
  bound : Double,
  best : Best,
  stats : SearchStats,
) -> Unit {
  // Always enter the root. Recheck each pending child against the current
  // best candidates, which may have improved while visiting its sibling.
  let bounded = !bound.is_inf()
  let stack = [(0, @double.neg_infinity)]
  while stack.pop() is Some((id, distance)) {
    if bounded && distance >= bound {
      continue
    }
    if best.full() && distance > best.dist[best.dist.length() - 1] {
      continue
    }
    stats.nodes_visited = stats.nodes_visited + 1
    let nd = self.nodes[id]
    if nd.split_dim < 0 {
      for p in nd.start..<nd.end {
        let i = self.index[p]
        stats.distance_evals = stats.distance_evals + 1
        let d = self.points.distance_to(i, q, metric)
        if (!bounded || d < bound) && best.accepts(d, i) {
          best.insert(d, i)
        }
      }
    } else {
      let dl = self.box_distance(nd.left, q, metric)
      let dr = self.box_distance(nd.right, q, metric)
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
/// The `k` nearest points to `q`, nearest first; ties are broken by the
/// smaller index (SciPy leaves the order of tied points unspecified).
/// A finite `upper_bound` is exclusive. The default infinite bound also
/// returns points whose distances overflow to infinity.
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
/// Runs `knn` for each query and returns one result per input row, in order.
/// `k` and `upper_bound` are validated even when `queries` is empty.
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
/// Work done by one query: how many tree nodes were entered after pruning
/// and how many point distances were computed during the search.
pub struct SearchStats {
  mut nodes_visited : Int32
  mut distance_evals : Int32
}

///|
/// `knn` that also reports how much of the tree it had to look at.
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
  let best : Best = { k, dist: [], idx: [], }
  if self.points.n > 0 {
    self.knn_search(q, metric, upper_bound, best, stats)
  }
  let found = Array::makei(best.dist.length(), r => {
    index: best.idx[r],
    distance: best.dist[r],
  })
  (found, stats)
}
