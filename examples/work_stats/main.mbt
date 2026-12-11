///|
fn measure(
  dim : Int32,
  queries : Int32,
) -> (Int32, Int32) raise @kdtree.KdError {
  let rng = @random.Rand::chacha8(seed=b"kdtree-query-work-stats-20261211")
  let coordinate = () => rng.double() * 10.0 - 5.0
  let points = @kdtree.Points::from_rows(
    Array::makei(20000, _ => Array::makei(dim, _ => coordinate())),
  )
  let tree = @kdtree.KdTree::new(points)
  let mut distances = 0
  let mut nodes = 0
  for _ in 0..<queries {
    let q = FixedArray::makei(dim, _ => coordinate())
    let (neighbors, stats) = tree.knn_with_stats(q, 5)
    guard neighbors.length() == 5 else { abort("Expected five neighbors") }
    distances += stats.distance_evals
    nodes += stats.nodes_visited
  }
  (distances, nodes)
}

///|
fn main {
  let queries = 200
  println("| dimension | distances computed | nodes visited |")
  println("|---|---|---|")
  for dim in [2, 3, 5, 8] {
    let (distances, nodes) = measure(dim, queries) catch {
      _ => abort("Work measurement failed for dimension \{dim}")
    }
    let mean_distances = distances.to_double() / queries.to_double()
    let mean_nodes = nodes.to_double() / queries.to_double()
    println("| \{dim} | \{mean_distances} | \{mean_nodes} |")
  }
}
