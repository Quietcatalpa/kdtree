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
const L2_SQUARED_SUM_MIN = 0x1.0p-900

///|
const L2_SQUARED_SUM_MAX = 0x1.0p900

///|
const L2_SCALE_UP = 0x1.0p700

///|
const L2_SCALE_DOWN = 0x1.0p-700

///|
const L2_NORM_MIN_CLAMP = 0x1.0p-450

///|
const L2_NORM_MAX_CLAMP = 0x1.0p450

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
      if sum >= L2_SQUARED_SUM_MIN && sum <= L2_SQUARED_SUM_MAX {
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
  if sum < L2_SQUARED_SUM_MIN {
    let d = scaled_euclidean(dim, diff, L2_SCALE_UP)
    if d < L2_NORM_MIN_CLAMP {
      d
    } else {
      L2_NORM_MIN_CLAMP
    }
  } else if sum > L2_SQUARED_SUM_MAX {
    let d = scaled_euclidean(dim, diff, L2_SCALE_DOWN)
    if d > L2_NORM_MAX_CLAMP {
      d
    } else {
      L2_NORM_MAX_CLAMP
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
