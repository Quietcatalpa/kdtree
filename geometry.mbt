///|
// MoonBit specializes each traversal for its geometry. The Cartesian
// specialization needs no period checks in its node or point loops.
priv trait Geometry {
  fn delta(Self, Int32, Double, Double) -> Double
  fn point_distance(Self, Points, Int32, FixedArray[Double], Metric) -> Double
  fn min_gap(Self, Int32, Double, Double, Double, Double) -> Double
  fn max_gap(Self, Int32, Double, Double, Double, Double) -> Double
  fn coverage(Self, Double, Double, Double, Double) -> BoxCoverage
}

///|
priv enum Cartesian {
  Cartesian
}

///|
priv enum BoxCoverage {
  Outside
  Partial
  Inside
}

///|
impl Geometry for Cartesian with fn delta(_, _, a, b) {
  a - b
}

///|
impl Geometry for Cartesian with fn point_distance(_, points, i, q, metric) {
  points.distance_to(i, q, metric)
}

///|
impl Geometry for Cartesian with fn min_gap(_, _, a_lo, a_hi, b_lo, b_hi) {
  if a_hi < b_lo {
    b_lo - a_hi
  } else if a_lo > b_hi {
    a_lo - b_hi
  } else {
    0.0
  }
}

///|
impl Geometry for Cartesian with fn max_gap(_, _, a_lo, a_hi, b_lo, b_hi) {
  let a = (a_lo - b_hi).abs()
  let b = (a_hi - b_lo).abs()
  if a > b {
    a
  } else {
    b
  }
}

///|
impl Geometry for Cartesian with fn coverage(_, a_lo, a_hi, b_lo, b_hi) {
  if a_hi < b_lo || a_lo > b_hi {
    Outside
  } else if a_lo < b_lo || a_hi > b_hi {
    Partial
  } else {
    Inside
  }
}

///|
impl Geometry for Periodic with fn delta(self, j, a, b) {
  periodic_delta(a, b, self.lengths[j])
}

///|
impl Geometry for Periodic with fn point_distance(self, points, i, q, metric) {
  let base = i * points.dim
  metric.distance_by(points.dim, j => {
    periodic_delta(points.coords[base + j], q[j], self.lengths[j])
  })
}

///|
impl Geometry for Periodic with fn min_gap(self, j, a_lo, a_hi, b_lo, b_hi) {
  // Overlapping intervals can coincide. Otherwise the shortest route uses
  // either the two nearest endpoints or the two endpoints nearest the seam.
  if a_hi < b_lo {
    Double::min(b_lo - a_hi, a_lo + (self.lengths[j] - b_hi))
  } else if a_lo > b_hi {
    Double::min(a_lo - b_hi, b_lo + (self.lengths[j] - a_hi))
  } else {
    0.0
  }
}

///|
impl Geometry for Periodic with fn max_gap(self, j, a_lo, a_hi, b_lo, b_hi) {
  // The differences span [a_lo - b_hi, a_hi - b_lo]. The circular
  // distance peaks at either antipode, or at an endpoint of this interval.
  let lo = a_lo - b_hi
  let hi = a_hi - b_lo
  let length = self.lengths[j]
  let half = length * 0.5
  let ends = Double::max(
    periodic_delta(a_lo, b_hi, length),
    periodic_delta(a_hi, b_lo, length),
  )
  if (lo <= half && half <= hi) || (lo <= -half && -half <= hi) {
    Double::max(half, ends)
  } else {
    ends
  }
}

///|
impl Geometry for Periodic with fn coverage(_, a_lo, a_hi, b_lo, b_hi) {
  if b_lo <= b_hi {
    return Geometry::coverage(Cartesian, a_lo, a_hi, b_lo, b_hi)
  }
  // The wrapped interval is a union of two closed pieces in canonical
  // coordinates. The gap between them is open.
  if a_hi <= b_hi || a_lo >= b_lo {
    Inside
  } else if a_lo > b_hi && a_hi < b_lo {
    Outside
  } else {
    Partial
  }
}

///|
fn[G : Geometry] Node::min_distance(
  self : Node,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
  metric : Metric,
  geometry : G,
) -> Double {
  metric.distance_by(self.lo.length(), j => {
    geometry.min_gap(j, lo[j], hi[j], self.lo[j], self.hi[j])
  })
}

///|
fn[G : Geometry] Node::max_distance(
  self : Node,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
  metric : Metric,
  geometry : G,
) -> Double {
  metric.distance_by(self.lo.length(), j => {
    geometry.max_gap(j, lo[j], hi[j], self.lo[j], self.hi[j])
  })
}
