///|
fn catch_exec_error(f : () -> SearchResult raise) -> String {
  try {
    ignore(f())
    "ok"
  } catch {
    @kdtree.KdError::DimensionMismatch(expected~, got~) =>
      "DimensionMismatch(\{expected},\{got})"
    @kdtree.KdError::NotFinite(point~, dim~) => "NotFinite(\{point},\{dim})"
    @kdtree.KdError::BadArgument(msg) => "BadArgument(\{msg})"
    Usage(msg) => "Usage(\{msg})"
    _ => "other"
  }
}

///|
test "execute helpers map BadArgument to Usage and propagate other KdErrors" {
  let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0]])
  let tree = @kdtree.KdTree::new(pts)
  let table_1d = read_table("x\n0\n", [], None)
  let table_2d = read_table("x,y\n0,0\n", [], None)

  assert_eq(
    catch_exec_error(() => {
      execute_nearest(tree, [[1.0]], None, @kdtree.Metric::Euclidean, false)
    }),
    "DimensionMismatch(2,1)",
  )
  assert_eq(
    catch_exec_error(() => {
      execute_nearest(
        tree,
        [[0.0, 0.0 / 0.0]],
        None,
        @kdtree.Metric::Euclidean,
        false,
      )
    }),
    "NotFinite(-1,1)",
  )
  assert_eq(
    catch_exec_error(() => {
      execute_nearest(
        tree,
        [[0.0, 0.0]],
        Some("0"),
        @kdtree.Metric::Euclidean,
        false,
      )
    }),
    "Usage(--k must be at least 1)",
  )

  assert_eq(
    catch_exec_error(() => {
      execute_radius(tree, [[1.0]], "1.0", @kdtree.Metric::Euclidean, false)
    }),
    "DimensionMismatch(2,1)",
  )
  assert_eq(
    catch_exec_error(() => {
      execute_radius(
        tree,
        [[0.0, 0.0 / 0.0]],
        "1.0",
        @kdtree.Metric::Euclidean,
        false,
      )
    }),
    "NotFinite(-1,1)",
  )
  assert_eq(
    catch_exec_error(() => {
      execute_radius(tree, [[0.0, 0.0]], "-1", @kdtree.Metric::Euclidean, false)
    }),
    "Usage(--radius needs r >= 0)",
  )

  assert_eq(
    catch_exec_error(() => execute_box(tree, table_1d, "0:1")),
    "DimensionMismatch(2,1)",
  )
  assert_eq(
    catch_exec_error(() => execute_box(tree, table_2d, "2,0:1,1")),
    "Usage(--box needs lo <= hi)",
  )

  assert_eq(
    catch_exec_error(() => execute_pairs(tree, "-1", @kdtree.Metric::Euclidean)),
    "Usage(--pairs needs r >= 0)",
  )
}
