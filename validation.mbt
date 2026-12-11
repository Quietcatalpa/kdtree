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
fn check_radius_arg(r : Double) -> Unit raise KdError {
  if r < 0.0 || r.is_nan() {
    raise BadArgument("radius must be non-negative")
  }
}

///|
fn check_k(k : Int32) -> Unit raise KdError {
  if k < 1 {
    raise BadArgument("k must be at least 1, got \{k}")
  }
}

///|
fn check_knn_args(k : Int32, upper_bound : Double) -> Unit raise KdError {
  check_k(k)
  if upper_bound.is_nan() || upper_bound <= 0.0 {
    raise BadArgument("upper_bound must be positive")
  }
}

///|
fn check_box_args(
  points : Points,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Unit raise KdError {
  check_query(points, lo)
  check_query(points, hi)
  for j in 0..<points.dim {
    if lo[j] > hi[j] {
      raise BadArgument("box has lo > hi in dimension \{j}")
    }
  }
}
