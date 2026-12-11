///|
priv struct RadiusCounts {
  radii : Array[Double]
  deltas : Array[Int64]
}

///|
fn RadiusCounts::first_at_least(
  self : RadiusCounts,
  start : Int32,
  end : Int32,
  distance : Double,
) -> Int32 {
  let mut lo = start
  let mut hi = end
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if self.radii[mid] < distance {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  lo
}

///|
// A prefix sum later applies this count to every radius in [start, end).
fn RadiusCounts::add(
  self : RadiusCounts,
  start : Int32,
  end : Int32,
  count : Int64,
) -> Unit {
  if start < end {
    self.deltas[start] += count
    if end < self.deltas.length() {
      self.deltas[end] -= count
    }
  }
}

///|
fn Node::min_distance_to(self : Node, other : Node, metric : Metric) -> Double {
  metric.distance_by(self.lo.length(), j => {
    // The intervals overlap unless one ends before the other starts.
    if self.hi[j] < other.lo[j] {
      other.lo[j] - self.hi[j]
    } else if other.hi[j] < self.lo[j] {
      self.lo[j] - other.hi[j]
    } else {
      0.0
    }
  })
}

///|
fn Node::max_distance_to(self : Node, other : Node, metric : Metric) -> Double {
  metric.distance_by(self.lo.length(), j => {
    Double::max(
      (self.lo[j] - other.hi[j]).abs(),
      (self.hi[j] - other.lo[j]).abs(),
    )
  })
}

///|
fn KdTree::count_leaf_pairs(
  self : KdTree,
  other : KdTree,
  a : Node,
  b : Node,
  metric : Metric,
  counts : RadiusCounts,
  start : Int32,
  end : Int32,
) -> Unit {
  for p in a.start..<a.end {
    let i = self.index[p]
    for q in b.start..<b.end {
      let j = other.index[q]
      let distance = metric.distance_by(self.points.dim, d => {
        self.points.at(i, d) - other.points.at(j, d)
      })
      let first = counts.first_at_least(start, end, distance)
      counts.add(first, end, 1L)
    }
  }
}

///|
fn KdTree::count_sorted_radii(
  self : KdTree,
  other : KdTree,
  radii : Array[Double],
  metric : Metric,
) -> Array[Int64] {
  let counts = { radii, deltas: Array::make(radii.length(), 0L), }
  // Each job holds a node pair and the range of radii still undecided for it.
  let stack = [(0, 0, 0, radii.length())]
  while stack.pop() is Some((left, right, start, end)) {
    let a = self.nodes[left]
    let b = other.nodes[right]
    let first = counts.first_at_least(start, end, a.min_distance_to(b, metric))
    if first == end {
      continue
    }
    let full = counts.first_at_least(first, end, a.max_distance_to(b, metric))
    let a_size = a.end - a.start
    let b_size = b.end - b.start
    counts.add(full, end, a_size.to_int64() * b_size.to_int64())
    if first == full {
      continue
    }
    // Split one side to partition its Cartesian product with the other side.
    if a.split_dim >= 0 && (b.split_dim < 0 || a_size >= b_size) {
      stack.push((a.right, right, first, full))
      stack.push((a.left, right, first, full))
    } else if b.split_dim >= 0 {
      stack.push((left, b.right, first, full))
      stack.push((left, b.left, first, full))
    } else {
      self.count_leaf_pairs(other, a, b, metric, counts, first, full)
    }
  }
  for i in 1..<counts.deltas.length() {
    counts.deltas[i] += counts.deltas[i - 1]
  }
  counts.deltas
}

///|
/// Counts ordered pairs drawn from `self` and `other` with distance `<= r`.
/// For a self-join, this includes each point paired with itself and both
/// orders of every qualifying pair of distinct indices.
pub fn KdTree::count_neighbors(
  self : KdTree,
  other : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> Int64 raise KdError {
  self.count_neighbors_many(other, [r], metric~)[0]
}

///|
/// Counts pairs at every radius in one traversal and returns the cumulative
/// counts in input order. Accepts zero, repeated radii and positive infinity.
/// Either tree can be empty. Nonempty trees must have the same dimension.
pub fn KdTree::count_neighbors_many(
  self : KdTree,
  other : KdTree,
  radii : Array[Double],
  metric~ : Metric = Euclidean,
) -> Array[Int64] raise KdError {
  let mut sorted = true
  for i, r in radii {
    check_radius_arg(r)
    if i > 0 && r < radii[i - 1] {
      sorted = false
    }
  }
  if self.points.n == 0 || other.points.n == 0 {
    return Array::make(radii.length(), 0L)
  }
  if self.points.dim != other.points.dim {
    raise DimensionMismatch(expected=self.points.dim, got=other.points.dim)
  }
  if radii.is_empty() {
    return []
  }
  if sorted {
    return self.count_sorted_radii(other, radii, metric)
  }
  let order = Array::makei(radii.length(), i => i)
  order.sort_by_key(i => radii[i])
  let counts = self.count_sorted_radii(other, order.map(i => radii[i]), metric)
  let out = Array::make(radii.length(), 0L)
  for i, original in order {
    out[original] = counts[i]
  }
  out
}
