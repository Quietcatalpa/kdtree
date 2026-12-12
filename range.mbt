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
/// Returns the ascending indices of all points within distance `r` of `q` (inclusive).
///
/// At `r = 0.0`, only points at the exact coordinates of `q` are returned (with `-0.0`
/// and `0.0` comparing equal).
///
/// Parameters:
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `r`: Search radius; must be non-negative and not `NaN` (`@double.infinity` is valid).
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 0.0], [2.0, 0.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   assert_eq(tree.within_radius([0.0, 0.0], 1.0), [0, 1])
/// }
/// ```
pub fn KdTree::within_radius(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[Int32] raise KdError {
  self.within_radius_with_stats(q, r, metric~).0
}

///|
/// Runs `within_radius` and also returns `SearchStats` for the traversal.
///
/// Subtrees whose bounding boxes lie wholly inside `r` are collected in full
/// without computing individual point distances.
///
/// Parameters:
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `r`: Search radius; must be non-negative and not `NaN`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0]])
///   let (ids, stats) = @kdtree.KdTree::new(pts).within_radius_with_stats(
///     [0.0],
///     10.0,
///   )
///   assert_eq(ids, [0, 1])
///   assert_eq(stats.distance_evals, 0)
/// }
/// ```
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
/// Counts points within distance `r` of `q` (inclusive) without collecting indices.
///
/// Parameters:
/// - `q`: Query coordinates of length `self.points.dim`.
/// - `r`: Search radius; must be non-negative and not `NaN`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::DimensionMismatch` if `q.length() != self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `q` is `NaN` or infinite.
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [3.0, 4.0]])
///   assert_eq(@kdtree.KdTree::new(pts).count_within([0.0, 0.0], 5.0), 2)
/// }
/// ```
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
/// Runs `within_radius` for every query row in `queries`, returning results in input order.
///
/// Parameters:
/// - `queries`: `Array[FixedArray[Double]]`, with each vector of length `self.points.dim`.
/// - `r`: Search radius; validated even when `queries` is empty.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
/// - `KdError::DimensionMismatch` if any row in `queries` has length `!= self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `queries` is `NaN` or infinite.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [2.0], [5.0]])
///   let queries : Array[FixedArray[Double]] = [[0.0], [5.0]]
///   let res = @kdtree.KdTree::new(pts).radius_many(queries, 0.5)
///   assert_eq(res, [[0], [2]])
/// }
/// ```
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
/// Returns the ascending indices of all points inside the closed box `[lo, hi]`.
///
/// In Cartesian geometry, every dimension requires `lo[j] <= x[j] <= hi[j]`.
/// On a periodic axis with period `L`, corners satisfy `0 <= lo[j] < L` and
/// `0 <= hi[j] <= L`, and `lo[j] > hi[j]` selects the wrapped union
/// `[lo[j], L) ∪ [0, hi[j]]`.
///
/// Parameters:
/// - `lo`: Lower corner coordinates of length `self.points.dim`.
/// - `hi`: Upper corner coordinates of length `self.points.dim`.
///
/// Errors:
/// - `KdError::DimensionMismatch` if `lo` or `hi` does not have length `self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `lo` or `hi` is `NaN` or infinite.
/// - `KdError::BadArgument` if `lo[j] > hi[j]` (Cartesian) or a periodic corner is out of range.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0], [2.0, 2.0]])
///   assert_eq(@kdtree.KdTree::new(pts).within_box([0.0, 0.0], [1.0, 1.0]), [0, 1])
/// }
/// ```
pub fn KdTree::within_box(
  self : KdTree,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Array[Int32] raise KdError {
  self.within_box_with_stats(lo, hi).0
}

///|
/// Runs `within_box` and also returns `SearchStats` (`distance_evals` is always `0`).
///
/// Parameters:
/// - `lo`: Lower corner coordinates of length `self.points.dim`.
/// - `hi`: Upper corner coordinates of length `self.points.dim`.
///
/// Errors:
/// - `KdError::DimensionMismatch` if `lo` or `hi` does not have length `self.points.dim`.
/// - `KdError::NotFinite` if any coordinate in `lo` or `hi` is `NaN` or infinite.
/// - `KdError::BadArgument` if `lo[j] > hi[j]` (Cartesian) or a periodic corner is out of range.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0]])
///   let (ids, stats) = @kdtree.KdTree::new(pts).within_box_with_stats(
///     [0.0, 0.0],
///     [1.0, 1.0],
///   )
///   assert_eq(ids, [0, 1])
///   assert_eq(stats.distance_evals, 0)
/// }
/// ```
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
