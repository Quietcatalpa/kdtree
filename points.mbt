///|
/// `n` points in `dim` dimensions, stored row by row.
pub struct Points {
  n : Int32
  dim : Int32
  coords : FixedArray[Double]
}

///|
/// Builds a point set from rows of equal length with finite coordinates.
/// `empty_dim` supplies the dimension when there are no rows.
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
