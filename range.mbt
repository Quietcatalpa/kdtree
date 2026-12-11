// Range queries on a KdTree: all points within a radius of a query point,
// and all points inside an axis-aligned box. Subtrees whose bounding box
// cannot contain a match are skipped; subtrees whose box lies entirely
// inside the query region are reported without testing each point.

///|
/// Reduced distance from `q` to the farthest corner of a node's box.
fn KdTree::box_far_reduced(
  self : KdTree,
  id : Int32,
  q : FixedArray[Double],
  metric : Metric,
) -> Double {
  let nd = self.nodes[id]
  let mut acc = 0.0
  for j in 0..<self.points.dim {
    let a = (q[j] - nd.lo[j]).abs()
    let b = (q[j] - nd.hi[j]).abs()
    acc = metric.accumulate(acc, if a > b { a } else { b })
  }
  acc
}

///|
fn KdTree::collect_all(self : KdTree, id : Int32, out : Array[Int32]) -> Unit {
  let nd = self.nodes[id]
  for p in nd.start..<nd.end {
    out.push(self.index[p])
  }
}

///|
fn KdTree::radius_search(
  self : KdTree,
  q : FixedArray[Double],
  rr : Double,
  metric : Metric,
  out : Array[Int32],
  stats : SearchStats,
) -> Unit {
  let stack = [0]
  while stack.pop() is Some(id) {
    if self.box_reduced(id, q, metric) > rr {
      continue
    }
    stats.nodes_visited += 1
    if self.box_far_reduced(id, q, metric) <= rr {
      // every corner is within reach, so every point is
      self.collect_all(id, out)
      continue
    }
    let nd = self.nodes[id]
    if nd.split_dim < 0 {
      for p in nd.start..<nd.end {
        let i = self.index[p]
        stats.distance_evals += 1
        if self.points.reduced_to(i, q, metric) <= rr {
          out.push(i)
        }
      }
    } else {
      stack.push(nd.right)
      stack.push(nd.left)
    }
  }
}

///|
/// Indices of all points within distance `r` of `q` (boundary included),
/// in ascending order (as SciPy's `query_ball_point(return_sorted=True)`).
pub fn KdTree::within_radius(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[Int32] raise KdError {
  self.within_radius_with_stats(q, r, metric~).0
}

///|
/// `within_radius` with the number of nodes entered and point distances tested.
pub fn KdTree::within_radius_with_stats(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> (Array[Int32], SearchStats) raise KdError {
  check_query(self.points, q)
  check_radius_arg(r)
  let out : Array[Int32] = []
  let stats : SearchStats = { nodes_visited: 0, distance_evals: 0, }
  if self.points.n > 0 {
    let metric = metric.for_radius(r)
    self.radius_search(q, metric.reduce(r), metric, out, stats)
  }
  out.sort()
  (out, stats)
}

///|
/// Runs `within_radius` for each query and returns one result per input row,
/// in order. `r` is validated even when `queries` is empty.
pub fn KdTree::radius_many(
  self : KdTree,
  queries : Array[FixedArray[Double]],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[Array[Int32]] raise KdError {
  if queries.is_empty() {
    check_radius_arg(r)
  }
  queries.map(q => self.within_radius(q, r, metric~))
}

///|
fn check_radius_arg(r : Double) -> Unit raise KdError {
  if r < 0.0 || r.is_nan() {
    raise BadArgument("radius must be non-negative")
  }
}

///|
fn KdTree::box_search(
  self : KdTree,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
  out : Array[Int32],
  stats : SearchStats,
) -> Unit {
  let stack = [0]
  visit~: while stack.pop() is Some(id) {
    let nd = self.nodes[id]
    let mut inside = true
    for j in 0..<self.points.dim {
      if nd.hi[j] < lo[j] || nd.lo[j] > hi[j] {
        continue visit~
      }
      if nd.lo[j] < lo[j] || nd.hi[j] > hi[j] {
        inside = false
      }
    }
    stats.nodes_visited += 1
    if inside {
      self.collect_all(id, out)
      continue visit~
    }
    if nd.split_dim < 0 {
      for p in nd.start..<nd.end {
        let i = self.index[p]
        let mut ok = true
        for j in 0..<self.points.dim {
          let v = self.points.at(i, j)
          if v < lo[j] || v > hi[j] {
            ok = false
            break
          }
        }
        if ok {
          out.push(i)
        }
      }
    } else {
      stack.push(nd.right)
      stack.push(nd.left)
    }
  }
}

///|
/// Indices of all points with `lo[j] <= x[j] <= hi[j]` in every dimension,
/// in ascending order.
pub fn KdTree::within_box(
  self : KdTree,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Array[Int32] raise KdError {
  self.within_box_with_stats(lo, hi).0
}

///|
/// `within_box` with the number of nodes entered. No point distances are tested.
pub fn KdTree::within_box_with_stats(
  self : KdTree,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> (Array[Int32], SearchStats) raise KdError {
  check_query(self.points, lo)
  check_query(self.points, hi)
  for j in 0..<self.points.dim {
    if lo[j] > hi[j] {
      raise BadArgument("box has lo > hi in dimension \{j}")
    }
  }
  let out : Array[Int32] = []
  let stats : SearchStats = { nodes_visited: 0, distance_evals: 0, }
  if self.points.n > 0 {
    self.box_search(lo, hi, out, stats)
  }
  out.sort()
  (out, stats)
}
