///|
fn run_example() -> Unit raise @kdtree.KdError {
  let sites = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[0.0, 0.0], [3.0, 4.0]]),
  )
  let stops = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[0.0, 0.0], [0.0, 4.0], [3.0, 4.0]]),
  )
  let count = sites.count_neighbors(stops, 4.0)
  let counts = sites.count_neighbors_many(stops, [0.0, 3.0, 4.0, 5.0])
  println("Pairs within 4: \{count}")
  println(
    "Cumulative counts at [0, 3, 4, 5]: [\{counts.map(n => n.to_string()).join(", ")}]",
  )
}

///|
fn main {
  run_example() catch {
    _ => abort("Could not count pairs in the example")
  }
}
