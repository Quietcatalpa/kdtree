// Exhaustive reference queries used to check the tree's results.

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
