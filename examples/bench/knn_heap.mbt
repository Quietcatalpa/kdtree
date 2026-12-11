///|
fn check_knn_heap_case(
  scenario : String,
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  k : Int32,
  stats_only : Bool,
) -> Unit raise @kdtree.KdError {
  for i, q in queries {
    let (found, stats) = tree.knn_with_stats(q, k)
    guard found == @kdtree.brute_knn(points, q, k) else {
      abort("k-NN mismatch for \{scenario}, k=\{k}, query=\{i}")
    }
    if stats_only {
      println(
        "\{scenario},\{k},\{i},\{stats.nodes_visited},\{stats.distance_evals}",
      )
    }
  }
}

///|
fn time_knn_heap_case(
  scenario : String,
  tree : @kdtree.KdTree,
  queries : Array[FixedArray[Double]],
  k : Int32,
  passes : Int32,
) -> Unit raise @kdtree.KdError {
  let search = (q : FixedArray[Double]) => tree.knn(q, k)
  let warmup_batches = 5
  let timed_batches = 9
  for _ in 0..<warmup_batches {
    ignore(mean_query_us(queries, passes, search))
  }
  let samples = []
  for _ in 0..<timed_batches {
    samples.push(mean_query_us(queries, passes, search))
  }
  let ordered = samples.copy()
  ordered.sort()
  let median = ordered[timed_batches / 2]
  let raw = samples.map(us => us.to_string()).join(",")
  println("\{scenario},\{k},\{queries.length() * passes},\{median},\{raw}")
}

///|
fn run_knn_heap(stats_only : Bool) -> Unit raise @kdtree.KdError {
  let n = 10000
  let (queries, points) = seeded_knn_inputs(n, 2)
  let tree = @kdtree.KdTree::new(points, leaf_size=16)
  let reverse_points = @kdtree.Points::from_rows(
    Array::makei(n, i => [(n - i).to_double()]),
  )
  let single_leaf = @kdtree.KdTree::new(reverse_points, leaf_size=n)
  let origin : Array[FixedArray[Double]] = [[0.0]]
  let cases = [(1, 2048), (5, 2048), (1024, 32)]
  if stats_only {
    println("scenario,k,query,nodes_visited,distance_evals")
  }
  for (k, _) in cases {
    check_knn_heap_case("seeded", tree, points, queries, k, stats_only)
  }
  check_knn_heap_case(
    "reverse_leaf", single_leaf, reverse_points, origin, n, stats_only,
  )
  if stats_only {
    return
  }
  println("scenario,k,queries_per_batch,median_us,sample_us...")
  for (k, passes) in cases {
    time_knn_heap_case("seeded", tree, queries, k, passes)
  }
  time_knn_heap_case("reverse_leaf", single_leaf, origin, n, 16)
}
