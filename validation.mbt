///|
/// Errors raised when building `Points` or `KdTree`, or when validating query arguments.
/// Catch a `KdError` to handle its variants or print it with `println(error)`.
///
/// ```mbt check
/// test {
///   let bad = try {
///     ignore(@kdtree.Points::from_rows([[1.0, 2.0], [3.0]]))
///     false
///   } catch {
///     @kdtree.KdError::DimensionMismatch(expected=2, got=1) => true
///     _ => false
///   }
///   assert_true(bad)
/// }
/// ```
#derive(Debug, Eq)
pub(all) suberror KdError {
  /// Point rows, queries, box corners, or paired trees have mismatched dimensions.
  /// Expected number of coordinates.
  DimensionMismatch(
    expected~ : Int32,
    /// Actual number of coordinates received.
    got~ : Int32,
  )
  /// A coordinate in a point row (`point >= 0`), query, or box corner (`point == -1`) is `NaN` or infinite.
  /// Zero-based point index, or `-1` for a query vector or box corner.
  NotFinite(
    point~ : Int32,
    /// Zero-based dimension index of the non-finite value.
    dim~ : Int32,
  )
  /// An argument is out of range (`k < 1`, non-positive `upper_bound`, negative/NaN radius, inverted box, invalid `boxsize`, out-of-range index, or `leaf_size < 1`).
  BadArgument(String)
}

///|
/// Formats a validation error for display, including the argument details.
pub impl Show for KdError with fn output(self, logger) {
  match self {
    DimensionMismatch(expected~, got~) =>
      logger.write_string("expected \{expected} coordinates, got \{got}")
    NotFinite(point=-1, dim~) =>
      logger.write_string("query or box corner dimension \{dim} must be finite")
    NotFinite(point~, dim~) =>
      logger.write_string("point \{point}, dimension \{dim} must be finite")
    BadArgument(message) => logger.write_string(message)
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
