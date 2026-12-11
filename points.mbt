///|
/// `n` points in `dim` dimensions, stored in row-major order.
///
/// The coordinate of point `i` in dimension `j` sits at `coords[i * dim + j]`,
/// so `coords.length() == n * dim`. Do not mutate `coords` after passing a
/// `Points` value to `KdTree::new`, because the tree caches bounding boxes and
/// point permutations from construction time.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[1.0, 2.0], [3.0, 4.0]])
///   assert_eq(pts.n, 2)
///   assert_eq(pts.dim, 2)
///   assert_eq(pts.at(1, 0), 3.0)
/// }
/// ```
pub struct Points {
  /// Number of points in the set.
  n : Int32
  /// Number of coordinates per point.
  dim : Int32
  /// Row-major coordinate buffer of length `n * dim`.
  coords : FixedArray[Double]
}

///|
/// Builds a validated point set from rows of equal length with finite coordinates.
///
/// Parameters:
/// - `rows`: Coordinate rows, one `Array[Double]` per point.
/// - `empty_dim`: Dimension assigned when `rows` is empty (default `0`).
///
/// Errors:
/// - `KdError::BadArgument` if `rows` is empty and `empty_dim < 0`.
/// - `KdError::DimensionMismatch` if any row has a different length from `rows[0]`.
/// - `KdError::NotFinite` if any coordinate is `NaN` or infinite.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 1.0], [2.0, 3.0]])
///   assert_eq(pts.n, 2)
///   let empty = @kdtree.Points::from_rows([], empty_dim=3)
///   assert_eq(empty.dim, 3)
/// }
/// ```
pub fn Points::from_rows(
  rows : Array[Array[Double]],
  empty_dim~ : Int32 = 0,
) -> Points raise KdError {
  let n = rows.length()
  let dim = if n == 0 { empty_dim } else { rows[0].length() }
  if dim < 0 {
    raise BadArgument("empty_dim must be non-negative")
  }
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
/// Returns coordinate `j` of point `i`.
///
/// Parameters:
/// - `i`: Zero-based point index; callers must ensure `0 <= i < self.n`.
/// - `j`: Zero-based dimension index; callers must ensure `0 <= j < self.dim`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[1.5, -2.0], [4.0, 5.5]])
///   assert_eq(pts.at(0, 1), -2.0)
///   assert_eq(pts.at(1, 0), 4.0)
/// }
/// ```
pub fn Points::at(self : Points, i : Int32, j : Int32) -> Double {
  self.coords[i * self.dim + j]
}

///|
/// Returns a fresh `FixedArray[Double]` containing the coordinates of point `i`.
///
/// Parameters:
/// - `i`: Zero-based point index; callers must ensure `0 <= i < self.n`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[1.0, 2.0], [3.0, 4.0]])
///   let p : FixedArray[Double] = [3.0, 4.0]
///   assert_eq(pts.point(1), p)
/// }
/// ```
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
