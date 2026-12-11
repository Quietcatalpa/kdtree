// Exhaustive reference queries used to check the tree's results.

///|
/// Finds the `k` nearest points to `q` by exhaustive scan, ordered by distance
/// then ascending point index. Returns fewer than `k` when `points.n < k`.
///
/// Parameters:
/// - `points`: Point set to scan.
/// - `q`: Query coordinates of length `points.dim`.
/// - `k`: Maximum number of neighbors to return; must be at least `1`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `k < 1`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 0.0], [0.0, 2.0]])
///   let nn = @kdtree.brute_knn(pts, [0.0, 0.0], 2)
///   assert_eq(nn.map(nb => nb.index), [0, 1])
/// }
/// ```
pub fn brute_knn(
  points : Points,
  q : FixedArray[Double],
  k : Int32,
  metric~ : Metric = Euclidean,
) -> Array[Neighbor] raise KdError {
  check_query(points, q)
  check_k(k)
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
/// Returns the ascending indices of all points within distance `r` of `q` (inclusive)
/// by exhaustive scan.
///
/// Parameters:
/// - `points`: Point set to scan.
/// - `q`: Query coordinates of length `points.dim`.
/// - `r`: Search radius; must be non-negative and not `NaN` (`@double.infinity` is valid).
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 0.0], [3.0, 0.0]])
///   assert_eq(@kdtree.brute_radius(pts, [0.0, 0.0], 1.0), [0, 1])
/// }
/// ```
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
/// Returns the ascending indices of all points inside the closed box `lo <= x <= hi`
/// by exhaustive scan.
///
/// Parameters:
/// - `points`: Point set to scan.
/// - `lo`: Lower corner coordinates of length `points.dim`.
/// - `hi`: Upper corner coordinates of length `points.dim`; each `lo[j] <= hi[j]`.
///
/// Errors:
/// - `KdError::DimensionMismatch` if `lo` or `hi` does not have length `points.dim`.
/// - `KdError::NotFinite` if any coordinate in `lo` or `hi` is `NaN` or infinite.
/// - `KdError::BadArgument` if `lo[j] > hi[j]` in any dimension.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0], [2.0, 2.0]])
///   assert_eq(@kdtree.brute_box(pts, [0.0, 0.0], [1.0, 1.0]), [0, 1])
/// }
/// ```
pub fn brute_box(
  points : Points,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Array[Int32] raise KdError {
  check_box_args(points, lo, hi)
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
