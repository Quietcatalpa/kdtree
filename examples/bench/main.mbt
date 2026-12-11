///|
fn[T] mean_query_us(
  queries : Array[FixedArray[Double]],
  passes : Int32,
  query : (FixedArray[Double]) -> T raise @kdtree.KdError,
) -> Double raise @kdtree.KdError {
  let bench = @timing.Bench()
  let start = @timing.monotonic_clock_start()
  for _ in 0..<passes {
    for q in queries {
      bench.keep(query(q))
    }
  }
  @timing.monotonic_clock_end(start) / (passes * queries.length()).to_double()
}

///|
fn mean_build_ms(
  points : @kdtree.Points,
  leaf_size : Int32,
) -> Double raise @kdtree.KdError {
  let builds = 5
  let bench = @timing.Bench()
  let start = @timing.monotonic_clock_start()
  for _ in 0..<builds {
    bench.keep(@kdtree.KdTree::new(points, leaf_size~))
  }
  @timing.monotonic_clock_end(start) / (1000.0 * builds.to_double())
}

///|
fn seeded_knn_inputs(
  n : Int32,
  dim : Int32,
) -> (Array[FixedArray[Double]], @kdtree.Points) raise @kdtree.KdError {
  let rng = @random.Rand::chacha8(seed=b"kdtree-benchmark-seed-20261211-1")
  let queries = Array::makei(64, _ => FixedArray::makei(dim, _ => rng.double()))
  let points = @kdtree.Points::from_rows(
    Array::makei(n, _ => Array::makei(dim, _ => rng.double())),
  )
  (queries, points)
}

///|
fn run_case(n : Int32, dim : Int32) -> Unit raise @kdtree.KdError {
  let (queries, points) = seeded_knn_inputs(n, dim)

  // Warm up construction and keep that tree for the queries.
  let leaf_size = 16
  let tree = @kdtree.KdTree::new(points, leaf_size~)
  let build_ms = mean_build_ms(points, leaf_size)

  for k in [1, 5] {
    // Warm up both methods and compare their full, ordered results.
    for i, q in queries {
      guard tree.knn(q, k) == @kdtree.brute_knn(points, q, k) else {
        abort("k-NN mismatch for n=\{n}, dim=\{dim}, k=\{k}, query=\{i}")
      }
    }
    // Give the faster tree queries more warmup and timed passes.
    let search_tree = (q : FixedArray[Double]) => tree.knn(q, k)
    ignore(mean_query_us(queries, 64, search_tree))
    let tree_us = mean_query_us(queries, 256, search_tree)
    let brute_us = mean_query_us(queries, 3, q => {
      @kdtree.brute_knn(points, q, k)
    })
    println(
      "\{n},\{dim},\{k},\{build_ms},\{tree_us},\{brute_us},\{brute_us / tree_us}",
    )
  }
}

///|
fn main {
  let args = @env.args()
  let stats_only = args.contains("--knn-heap-stats")
  if stats_only || args.contains("--knn-heap") {
    run_knn_heap(stats_only) catch {
      _ => abort("k-NN heap benchmark failed")
    }
    return
  }
  println("points,dimensions,k,build_ms,kdtree_us,brute_us,speedup")
  for n in [10000, 100000] {
    for dim in [2, 3, 5, 8] {
      run_case(n, dim) catch {
        _ => abort("Benchmark failed for n=\{n}, dim=\{dim}")
      }
    }
  }
  run_radius_count() catch {
    _ => abort("Radius count benchmark failed")
  }
}
