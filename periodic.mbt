///|
/// Period lengths for a flat-torus `KdTree`.
///
/// When passed to `KdTree::new(..., boxsize?)`, all stored points must lie in
/// `[0, L)` along each axis, while query vectors are wrapped modulo `L` into `[0, L)`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.25, 0.25], [7.75, 0.25]])
///   let tree = @kdtree.KdTree::new(pts, boxsize=Uniform(8.0))
///   assert_eq(tree.distance_to(0, [7.75, 0.25]), 0.5)
/// }
/// ```
#derive(Debug, Eq)
pub(all) enum BoxSize {
  /// Same positive finite period `L` applied to every coordinate axis.
  Uniform(Double)
  /// Distinct positive finite period per coordinate axis (length must equal `points.dim`).
  PerAxis(FixedArray[Double])
}

///|
priv struct Periodic {
  lengths : FixedArray[Double]
}

///|
fn Periodic::new(points : Points, size : BoxSize) -> Periodic raise KdError {
  let lengths = match size {
    Uniform(length) => {
      check_period(length, "boxsize")
      FixedArray::make(points.dim, length)
    }
    PerAxis(lengths) => {
      if lengths.length() != points.dim {
        raise DimensionMismatch(expected=points.dim, got=lengths.length())
      }
      FixedArray::makei(points.dim, j => {
        check_period(lengths[j], "boxsize in dimension \{j}")
        lengths[j]
      })
    }
  }
  for i in 0..<points.n {
    for j in 0..<points.dim {
      let x = points.at(i, j)
      if x < 0.0 || x >= lengths[j] {
        raise BadArgument(
          "point \{i}, dimension \{j} must be in [0, \{lengths[j]})",
        )
      }
    }
  }
  { lengths, }
}

///|
fn check_period(length : Double, name : String) -> Unit raise KdError {
  if length <= 0.0 || length.is_nan() || length.is_inf() {
    raise BadArgument("\{name} must be positive and finite")
  }
}

///|
fn Periodic::wrap(
  self : Periodic,
  q : FixedArray[Double],
) -> FixedArray[Double] {
  for j in 0..<q.length() {
    if q[j] < 0.0 || q[j] >= self.lengths[j] {
      return FixedArray::makei(q.length(), j => {
        let length = self.lengths[j]
        let rem = q[j] % length
        if rem < 0.0 {
          let wrapped = rem + length
          if wrapped == length {
            0.0
          } else {
            wrapped
          }
        } else {
          rem
        }
      })
    }
  }
  q
}

///|
#inline
fn periodic_delta(a : Double, b : Double, length : Double) -> Double {
  let lo = Double::min(a, b)
  let hi = Double::max(a, b)
  // Compute the gap across the seam without subtracting a rounded difference
  // from the period. This also avoids shifting coordinates by a full period.
  Double::min(hi - lo, lo + (length - hi))
}

///|
fn Periodic::check_box(
  self : Periodic,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Unit raise KdError {
  for j in 0..<lo.length() {
    let length = self.lengths[j]
    if lo[j] < 0.0 || lo[j] >= length || hi[j] < 0.0 || hi[j] > length {
      raise BadArgument(
        "box dimension \{j} needs lo in [0, \{length}) and hi in [0, \{length}]",
      )
    }
  }
}

///|
/// Computes the distance from stored point `index` to `q` in the tree's geometry
/// (Cartesian or periodic, wrapping `q` when `boxsize` is set).
///
/// Parameters:
/// - `index`: Zero-based point index in `0..<self.points.n`.
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if `index < 0` or `index >= self.points.n`.
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [3.0, 4.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   assert_eq(tree.distance_to(1, [0.0, 0.0]), 5.0)
/// }
/// ```
pub fn KdTree::distance_to(
  self : KdTree,
  index : Int32,
  q : FixedArray[Double],
  metric~ : Metric = Euclidean,
) -> Double raise KdError {
  if index < 0 || index >= self.points.n {
    raise BadArgument("point index \{index} is out of range")
  }
  check_query(self.points, q)
  match self.periodic {
    Some(periodic) =>
      Geometry::point_distance(
        periodic,
        self.points,
        index,
        periodic.wrap(q),
        metric,
      )
    None => self.points.distance_to(index, q, metric)
  }
}
