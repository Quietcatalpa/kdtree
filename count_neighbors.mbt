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
fn[G : Geometry] KdTree::count_leaf_pairs(
  self : KdTree,
  other : KdTree,
  a : Node,
  b : Node,
  metric : Metric,
  counts : RadiusCounts,
  start : Int32,
  end : Int32,
  geometry : G,
) -> Unit {
  for p in a.start..<a.end {
    let i = self.index[p]
    for q in b.start..<b.end {
      let j = other.index[q]
      let distance = metric.distance_by(self.points.dim, d => {
        geometry.delta(d, self.points.at(i, d), other.points.at(j, d))
      })
      let first = counts.first_at_least(start, end, distance)
      counts.add(first, end, 1L)
    }
  }
}

///|
fn[G : Geometry] KdTree::count_sorted_radii(
  self : KdTree,
  other : KdTree,
  radii : Array[Double],
  metric : Metric,
  geometry : G,
) -> Array[Int64] {
  let counts = { radii, deltas: Array::make(radii.length(), 0L), }
  // Each job holds a node pair and the range of radii still undecided for it.
  let stack = [(0, 0, 0, radii.length())]
  while stack.pop() is Some((left, right, start, end)) {
    let a = self.nodes[left]
    let b = other.nodes[right]
    let first = counts.first_at_least(
      start,
      end,
      a.min_distance(b.lo, b.hi, metric, geometry),
    )
    if first == end {
      continue
    }
    let full = counts.first_at_least(
      first,
      end,
      a.max_distance(b.lo, b.hi, metric, geometry),
    )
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
      self.count_leaf_pairs(other, a, b, metric, counts, first, full, geometry)
    }
  }
  for i in 1..<counts.deltas.length() {
    counts.deltas[i] += counts.deltas[i - 1]
  }
  counts.deltas
}

///|
/// Counts ordered pairs `(i, j)` with `i` from `self` and `j` from `other` whose
/// distance is at most `r` (boundary included).
///
/// For a self-join (`self.count_neighbors(self, r)`), this includes each point paired
/// with itself `(i, i)` and both orders `(i, j)` and `(j, i)` for distinct indices.
/// Either tree may be empty (returning `0L`).
///
/// Parameters:
/// - `other`: Second tree. When both trees are nonempty, they must share the same
///   dimension and both be Cartesian or have equal period lengths along each axis.
/// - `r`: Search radius; must be non-negative and not `NaN` (`@double.infinity` is valid).
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if `r < 0.0`, `r.is_nan()`, or nonempty trees have mismatched `boxsize`.
/// - `KdError::DimensionMismatch` if both trees are nonempty and have different dimensions.
///
/// ```mbt check
/// test {
///   let a = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0], [2.0]]))
///   let b = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0], [1.0]]))
///   assert_eq(a.count_neighbors(b, 1.0), 3L)
/// }
/// ```
pub fn KdTree::count_neighbors(
  self : KdTree,
  other : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> Int64 raise KdError {
  self.count_neighbors_many(other, [r], metric~)[0]
}

///|
/// Counts qualifying pairs for every radius in `radii` in a single dual-tree
/// traversal, returning cumulative `Int64` counts in input order.
///
/// Accepts unsorted, repeated, zero, and infinite radii, and returns `[]` when
/// `radii` is empty. Either tree may be empty.
///
/// Parameters:
/// - `other`: Second tree. When both trees are nonempty, they must share the same
///   dimension and both be Cartesian or have equal period lengths along each axis.
/// - `radii`: Radii to evaluate; each entry must be non-negative and not `NaN`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if any radius is `< 0.0` or `NaN`, or nonempty trees have mismatched `boxsize`.
/// - `KdError::DimensionMismatch` if both trees are nonempty and have different dimensions.
///
/// ```mbt check
/// test {
///   let a = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0], [3.0]]))
///   let b = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0], [4.0]]))
///   assert_eq(a.count_neighbors_many(b, [4.0, 0.0, 1.0]), [4L, 1L, 2L])
/// }
/// ```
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
  match (self.periodic, other.periodic) {
    (None, None) => self.count_radii(other, radii, metric, sorted, Cartesian)
    (Some(a), Some(b)) if a.lengths == b.lengths =>
      self.count_radii(other, radii, metric, sorted, a)
    _ =>
      raise BadArgument("trees must use matching boxsize for count_neighbors")
  }
}

///|
fn[G : Geometry] KdTree::count_radii(
  self : KdTree,
  other : KdTree,
  radii : Array[Double],
  metric : Metric,
  sorted : Bool,
  geometry : G,
) -> Array[Int64] {
  if radii.is_empty() {
    return []
  }
  if sorted {
    return self.count_sorted_radii(other, radii, metric, geometry)
  }
  let order = Array::makei(radii.length(), i => i)
  order.sort_by_key(i => radii[i])
  let counts = self.count_sorted_radii(
    other,
    order.map(i => radii[i]),
    metric,
    geometry,
  )
  let out = Array::make(radii.length(), 0L)
  for i, original in order {
    out[original] = counts[i]
  }
  out
}
