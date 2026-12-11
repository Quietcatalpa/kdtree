// Range queries on a KdTree: all points within a radius of a query point,
// and all points inside an axis-aligned box. Subtrees whose bounding box
// cannot contain a match are skipped; subtrees whose box lies entirely
// inside the query region are reported without testing each point.

///|
priv enum RadiusOutput {
  CollectIndices(Array[Int32])
  CountOnly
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
  r : Double,
  metric : Metric,
  output : RadiusOutput,
) -> (Int32, Int32, Int32) {
  match self.periodic {
    Some(periodic) =>
      self.radius_search_with(periodic.wrap(q), r, metric, output, periodic)
    None => self.radius_search_with(q, r, metric, output, Cartesian)
  }
}

///|
fn[G : Geometry] KdTree::radius_search_with(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric : Metric,
  output : RadiusOutput,
  geometry : G,
) -> (Int32, Int32, Int32) {
  let stack = [0]
  let mut count = 0
  let mut nodes_visited = 0
  let mut distance_evals = 0
  while stack.pop() is Some(id) {
    let nd = self.nodes[id]
    if nd.min_distance(q, q, metric, geometry) > r {
      continue
    }
    nodes_visited += 1
    if nd.max_distance(q, q, metric, geometry) <= r {
      match output {
        CollectIndices(out) => self.collect_all(id, out)
        CountOnly => count += nd.end - nd.start
      }
      continue
    }
    if nd.split_dim < 0 {
      for p in nd.start..<nd.end {
        let i = self.index[p]
        distance_evals += 1
        if geometry.point_distance(self.points, i, q, metric) <= r {
          match output {
            CollectIndices(out) => out.push(i)
            CountOnly => count += 1
          }
        }
      }
    } else {
      stack.push(nd.right)
      stack.push(nd.left)
    }
  }
  let hits = match output {
    CollectIndices(out) => out.length()
    CountOnly => count
  }
  (hits, nodes_visited, distance_evals)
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
  if self.points.n == 0 {
    return (out, { nodes_visited: 0, distance_evals: 0, })
  }
  let (_, nodes_visited, distance_evals) = self.radius_search(
    q,
    r,
    metric,
    CollectIndices(out),
  )
  out.sort()
  (out, { nodes_visited, distance_evals, })
}

///|
/// Number of points within distance `r` of `q` (boundary included).
pub fn KdTree::count_within(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Int32 raise KdError {
  check_query(self.points, q)
  check_radius_arg(r)
  if self.points.n == 0 {
    return 0
  }
  self.radius_search(q, r, metric, CountOnly).0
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
fn[G : Geometry] KdTree::box_search(
  self : KdTree,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
  out : Array[Int32],
  stats : SearchStats,
  geometry : G,
) -> Unit {
  let stack = [0]
  visit~: while stack.pop() is Some(id) {
    let nd = self.nodes[id]
    let mut inside = true
    for j in 0..<self.points.dim {
      match geometry.coverage(nd.lo[j], nd.hi[j], lo[j], hi[j]) {
        Outside => continue visit~
        Partial => inside = false
        Inside => ()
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
          if geometry.coverage(v, v, lo[j], hi[j]) is Outside {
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
/// in ascending order. On a periodic axis, `lo > hi` crosses the seam.
/// Periodic corners need `0 <= lo < L` and `0 <= hi <= L`.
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
  let out : Array[Int32] = []
  let stats : SearchStats = { nodes_visited: 0, distance_evals: 0, }
  match self.periodic {
    Some(periodic) => {
      check_query(self.points, lo)
      check_query(self.points, hi)
      periodic.check_box(lo, hi)
      if self.points.n > 0 {
        self.box_search(lo, hi, out, stats, periodic)
      }
    }
    None => {
      check_box_args(self.points, lo, hi)
      if self.points.n > 0 {
        self.box_search(lo, hi, out, stats, Cartesian)
      }
    }
  }
  out.sort()
  (out, stats)
}
