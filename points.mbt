// Point sets, distance metrics and an exhaustive reference search.
//
// The brute-force functions are deliberately simple: they define the exact
// answer that every tree query is tested against (and are fast enough for
// small inputs).

///|
/// Problems with the input points or query arguments.
#derive(Debug, Eq)
pub(all) suberror KdError {
  /// Rows have different lengths, or a query has the wrong dimension.
  DimensionMismatch(expected~ : Int32, got~ : Int32)
  /// A coordinate is NaN or infinite.
  NotFinite(point~ : Int32, dim~ : Int32)
  /// An argument is out of range (k < 1, negative radius, inverted box...).
  BadArgument(String)
}

///|
/// Minkowski distance used by queries.
#derive(Debug, Eq)
pub(all) enum Metric {
  /// L1, sum of absolute coordinate differences.
  Manhattan
  /// L2, the usual straight-line distance.
  Euclidean
  /// L-infinity, largest absolute coordinate difference.
  Chebyshev
}

///|
/// Accumulates one coordinate difference into a "reduced" distance: the sum
/// of squares for L2 (no square root yet), the sum for L1, the max for Linf.
fn Metric::accumulate(self : Metric, acc : Double, diff : Double) -> Double {
  let a = diff.abs()
  match self {
    Manhattan => acc + a
    Euclidean => acc + a * a
    Chebyshev => if a > acc { a } else { acc }
  }
}

///|
/// Reduced distance to real distance.
fn Metric::finish(self : Metric, reduced : Double) -> Double {
  match self {
    Euclidean => reduced.sqrt()
    _ => reduced
  }
}

///|
/// Real distance to reduced distance (for comparing against radii).
fn Metric::reduce(self : Metric, d : Double) -> Double {
  match self {
    Euclidean => d * d
    _ => d
  }
}

///|
/// All metrics have the same set of exact matches. Comparing coordinate
/// differences directly at zero avoids underflow when squaring for L2.
fn Metric::for_radius(self : Metric, r : Double) -> Metric {
  if r == 0.0 {
    Chebyshev
  } else {
    self
  }
}

///|
/// The distance between two points under this metric.
pub fn Metric::distance(
  self : Metric,
  a : FixedArray[Double],
  b : FixedArray[Double],
) -> Double {
  let mut acc = 0.0
  for j in 0..<a.length() {
    acc = self.accumulate(acc, a[j] - b[j])
  }
  self.finish(acc)
}

///|
/// `n` points in `dim` dimensions, stored row by row.
pub struct Points {
  n : Int32
  dim : Int32
  coords : FixedArray[Double]
}

///|
/// Builds a point set from rows of equal length with finite coordinates.
pub fn Points::from_rows(rows : Array[Array[Double]]) -> Points raise KdError {
  let n = rows.length()
  let dim = if n == 0 { 0 } else { rows[0].length() }
  let coords = FixedArray::make(n * dim, 0.0)
  for i in 0..<n {
    if rows[i].length() != dim {
      raise DimensionMismatch(expected=dim, got=rows[i].length())
    }
    for j in 0..<dim {
      let v = rows[i][j]
      if v.is_nan() || v.is_inf() {
        raise NotFinite(point=i, dim=j)
      }
      coords[i * dim + j] = v
    }
  }
  { n, dim, coords, }
}

///|
/// Coordinate `j` of point `i`.
pub fn Points::at(self : Points, i : Int32, j : Int32) -> Double {
  self.coords[i * self.dim + j]
}

///|
/// Point `i` as a new array.
pub fn Points::point(self : Points, i : Int32) -> FixedArray[Double] {
  FixedArray::makei(self.dim, j => self.coords[i * self.dim + j])
}

///|
/// Reduced distance from point `i` to `q`.
fn Points::reduced_to(
  self : Points,
  i : Int32,
  q : FixedArray[Double],
  metric : Metric,
) -> Double {
  let mut acc = 0.0
  let base = i * self.dim
  for j in 0..<self.dim {
    acc = metric.accumulate(acc, self.coords[base + j] - q[j])
  }
  acc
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
fn check_query(points : Points, q : FixedArray[Double]) -> Unit raise KdError {
  if q.length() != points.dim {
    raise DimensionMismatch(expected=points.dim, got=q.length())
  }
  for j in 0..<q.length() {
    if q[j].is_nan() || q[j].is_inf() {
      raise NotFinite(point=-1, dim=j)
    }
  }
}

///|
/// The `k` nearest points to `q` by exhaustive search, nearest first (ties
/// by smaller index). Returns fewer than `k` when there are fewer points.
pub fn brute_knn(
  points : Points,
  q : FixedArray[Double],
  k : Int32,
  metric~ : Metric = Euclidean,
) -> Array[Neighbor] raise KdError {
  check_query(points, q)
  if k < 1 {
    raise BadArgument("k must be at least 1, got \{k}")
  }
  let all = Array::makei(points.n, i => {
    index: i,
    distance: metric.finish(points.reduced_to(i, q, metric)),
  })
  all.sort_by((a, b) => a.compare_to(b))
  if all.length() > k {
    all.truncate(k)
  }
  all
}

///|
/// Indices of all points within distance `r` of `q` (inclusive), ascending.
pub fn brute_radius(
  points : Points,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[Int32] raise KdError {
  check_query(points, q)
  if r < 0.0 || r.is_nan() {
    raise BadArgument("radius must be non-negative")
  }
  let metric = metric.for_radius(r)
  let rr = metric.reduce(r)
  let out : Array[Int32] = []
  for i in 0..<points.n {
    if points.reduced_to(i, q, metric) <= rr {
      out.push(i)
    }
  }
  out
}

///|
/// Indices of all points inside the box `lo <= x <= hi` (inclusive),
/// ascending.
pub fn brute_box(
  points : Points,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Array[Int32] raise KdError {
  check_query(points, lo)
  check_query(points, hi)
  for j in 0..<points.dim {
    if lo[j] > hi[j] {
      raise BadArgument("box has lo > hi in dimension \{j}")
    }
  }
  let out : Array[Int32] = []
  for i in 0..<points.n {
    let mut inside = true
    for j in 0..<points.dim {
      let v = points.at(i, j)
      if v < lo[j] || v > hi[j] {
        inside = false
        break
      }
    }
    if inside {
      out.push(i)
    }
  }
  out
}
