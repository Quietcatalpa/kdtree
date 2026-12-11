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
/// Accumulates one coordinate difference: sum of squares for L2,
/// sum of magnitudes for L1, maximum magnitude for L-infinity.
#inline
fn Metric::accumulate(self : Metric, acc : Double, diff : Double) -> Double {
  let a = diff.abs()
  match self {
    Manhattan => acc + a
    Euclidean => acc + a * a
    Chebyshev => if a > acc { a } else { acc }
  }
}

///|
fn scaled_euclidean(
  dim : Int32,
  diff : (Int32) -> Double,
  scale : Double,
) -> Double {
  let mut sum = 0.0
  for j in 0..<dim {
    let x = diff(j) * scale
    sum += x * x
  }
  sum.sqrt() / scale
}

///|
#inline
fn euclidean_by(dim : Int32, diff : (Int32) -> Double) -> Double {
  // Find the first nonzero difference before squaring. True zero takes
  // one pass, and tiny nonzero differences can still trigger scaling.
  for j in 0..<dim {
    let x = diff(j)
    if x != 0.0 {
      let mut sum = x * x
      for l in (j + 1)..<dim {
        let y = diff(l)
        sum += y * y
      }
      if sum >= 0x1.0p-900 && sum <= 0x1.0p900 {
        return sum.sqrt()
      }
      return finish_euclidean(sum, dim, diff)
    }
  }
  0.0
}

///|
fn finish_euclidean(
  sum : Double,
  dim : Int32,
  diff : (Int32) -> Double,
) -> Double {
  // Scale by exact powers of two before squaring at either end of the range.
  // Keep the three ranges ordered across rounding at the cutoffs, so that
  // the distances to the box corners still bound every point in the box.
  if sum < 0x1.0p-900 {
    let d = scaled_euclidean(dim, diff, 0x1.0p700)
    if d < 0x1.0p-450 {
      d
    } else {
      0x1.0p-450
    }
  } else if sum > 0x1.0p900 {
    let d = scaled_euclidean(dim, diff, 0x1.0p-700)
    if d > 0x1.0p450 {
      d
    } else {
      0x1.0p450
    }
  } else {
    sum.sqrt()
  }
}

///|
#inline
fn Metric::distance_by(
  self : Metric,
  dim : Int32,
  diff : (Int32) -> Double,
) -> Double {
  if self == Euclidean {
    return euclidean_by(dim, diff)
  }
  let mut sum = 0.0
  for j in 0..<dim {
    sum = self.accumulate(sum, diff(j))
  }
  sum
}

///|
/// The distance between two points under this metric.
pub fn Metric::distance(
  self : Metric,
  a : FixedArray[Double],
  b : FixedArray[Double],
) -> Double {
  self.distance_by(a.length(), j => a[j] - b[j])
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
/// Distance from point `i` to `q`.
fn Points::distance_to(
  self : Points,
  i : Int32,
  q : FixedArray[Double],
  metric : Metric,
) -> Double {
  let base = i * self.dim
  metric.distance_by(self.dim, j => self.coords[base + j] - q[j])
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
    distance: points.distance_to(i, q, metric),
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
  check_radius_arg(r)
  let out : Array[Int32] = []
  for i in 0..<points.n {
    if points.distance_to(i, q, metric) <= r {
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
