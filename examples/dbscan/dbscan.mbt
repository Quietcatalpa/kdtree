///|
const NOISE_LABEL : Int32 = -1

///|
const DEFAULT_LEAF_SIZE : Int32 = 16

///|
/// Errors returned by the DBSCAN example on invalid inputs or tree failures.
priv suberror DbscanError {
  InvalidParam(String)
  TreeError(@kdtree.KdError)
}

///|
/// Deterministic DBSCAN clustering output.
priv struct DbscanResult {
  labels : Array[Int32]
  cluster_sizes : Array[Int32]
  noise_count : Int32
  core_count : Int32
}

///|
fn validate_params(eps : Double, min_samples : Int32) -> Unit raise DbscanError {
  if eps.is_nan() || eps.is_inf() || eps < 0.0 {
    raise InvalidParam("eps must be a finite non-negative number")
  }
  if min_samples < 1 {
    raise InvalidParam("min_samples must be at least 1, got \{min_samples}")
  }
}

///|
fn expand_core_cluster(
  neighbors : Array[Array[Int32]],
  is_core : Array[Bool],
  labels : Array[Int32],
  seed : Int32,
  cluster_id : Int32,
) -> Unit {
  labels[seed] = cluster_id
  let stack = [seed]
  while stack.pop() is Some(u) {
    for v in neighbors[u] {
      if is_core[v] && labels[v] == NOISE_LABEL {
        labels[v] = cluster_id
        stack.push(v)
      }
    }
  }
}

///|
/// Assign each non-core point to the cluster of its smallest-index core neighbor.
/// `neighbors[i]` is already sorted ascending by `@kdtree.KdTree::radius_many`.
fn assign_border_points(
  neighbors : Array[Array[Int32]],
  is_core : Array[Bool],
  labels : Array[Int32],
) -> Unit {
  for i in 0..<neighbors.length() {
    if !is_core[i] {
      for nb in neighbors[i] {
        if is_core[nb] {
          labels[i] = labels[nb]
          break
        }
      }
    }
  }
}

///|
fn summarize_labels(
  labels : Array[Int32],
  cluster_count : Int32,
) -> (Array[Int32], Int32) {
  let cluster_sizes = Array::make(cluster_count, 0)
  let mut noise_count = 0
  for label in labels {
    if label == NOISE_LABEL {
      noise_count += 1
    } else {
      cluster_sizes[label] += 1
    }
  }
  (cluster_sizes, noise_count)
}

///|
/// Runs deterministic DBSCAN using `@kdtree.KdTree::radius_many`.
///
/// Clusters are numbered 0, 1, ... in order of their smallest-index core point,
/// and border points take the cluster of their smallest-index core neighbor.
fn dbscan(
  points : @kdtree.Points,
  eps : Double,
  min_samples : Int32,
  metric~ : @kdtree.Metric = Euclidean,
  leaf_size~ : Int32 = DEFAULT_LEAF_SIZE,
) -> DbscanResult raise DbscanError {
  validate_params(eps, min_samples)
  let tree = @kdtree.KdTree::new(points, leaf_size~) catch {
    e => raise TreeError(e)
  }
  let queries = Array::makei(points.n, i => points.point(i))
  let neighbors = tree.radius_many(queries, eps, metric~) catch {
    e => raise TreeError(e)
  }
  let is_core = Array::make(points.n, false)
  let mut core_count = 0
  for i in 0..<points.n {
    if neighbors[i].length() >= min_samples {
      is_core[i] = true
      core_count += 1
    }
  }
  let labels = Array::make(points.n, NOISE_LABEL)
  let mut cluster_id = 0
  for seed in 0..<points.n {
    if is_core[seed] && labels[seed] == NOISE_LABEL {
      expand_core_cluster(neighbors, is_core, labels, seed, cluster_id)
      cluster_id += 1
    }
  }
  assign_border_points(neighbors, is_core, labels)
  let (cluster_sizes, noise_count) = summarize_labels(labels, cluster_id)
  { labels, cluster_sizes, noise_count, core_count, }
}
