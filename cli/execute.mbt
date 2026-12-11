///|
priv struct PointQueryRow {
  query : FixedArray[Double]
  count : Int32
  matches : Iter[(Int32, Double)]
  stats : @kdtree.SearchStats
}

///|
priv struct PairResult {
  metric : @kdtree.Metric
  radius : Double
  raw_radius : String
  count : Int32
  matches : Iter[(Int32, Int32, Double)]
  stats : @kdtree.PairSearchStats
}

///|
priv enum SearchResult {
  NearestResult(
    @kdtree.Metric,
    k~ : Int32,
    batch~ : Bool,
    rows~ : Array[PointQueryRow],
  )
  RadiusResult(
    @kdtree.Metric,
    radius~ : Double,
    raw_radius~ : String,
    batch~ : Bool,
    rows~ : Array[PointQueryRow],
  )
  BoxResult(
    FixedArray[Double],
    FixedArray[Double],
    Array[Int32],
    @kdtree.SearchStats,
  )
  PairsResult(PairResult)
}

///|
fn load_queries(
  source : QuerySource,
  columns : Array[String],
  read_file : (String) -> String raise,
) -> Array[FixedArray[Double]] raise CliError {
  let dim = columns.length()
  match source {
    FromFile(path) => read_queries(read_input(path, read_file), dim)
    Inline(raw_query) => {
      let query = parse_vector(raw_query, "--query")
      if query.length() != dim {
        raise Usage("--query needs \{dim} coordinates (\{columns.join(",")})")
      }
      [query]
    }
  }
}

///|
fn search_vector(
  points : @kdtree.Points,
  query : FixedArray[Double],
) -> FixedArray[Double] {
  // A header-only table has named columns, but the library point set has dimension zero.
  if points.n == 0 {
    []
  } else {
    query
  }
}

///|
fn execute_nearest(
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  raw_k : String?,
  metric : @kdtree.Metric,
  batch : Bool,
) -> SearchResult raise CliError {
  let k = match raw_k {
    Some(s) =>
      @string.parse_int(s) catch {
        _ => raise Usage("--k must be an integer")
      }
    None => 1
  }
  let rows = queries.map(query => {
    let (found, stats) = tree.knn_with_stats(
      search_vector(points, query),
      k,
      metric~,
    )
    let matches = found
      .iter()
      .map(neighbor => (neighbor.index, neighbor.distance))
    { query, count: found.length(), matches, stats, }
  }) catch {
    _ => raise Usage("--k must be at least 1")
  }
  NearestResult(metric, k~, batch~, rows~)
}

///|
fn execute_radius(
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  raw_radius : String,
  metric : @kdtree.Metric,
  batch : Bool,
) -> SearchResult raise CliError {
  let radius = @string.parse_double(raw_radius) catch {
    _ => raise Usage("--radius needs a number")
  }
  let rows = queries.map(query => {
    let (found, stats) = tree.within_radius_with_stats(
      search_vector(points, query),
      radius,
      metric~,
    )
    let matches = found
      .iter()
      .map(index => (index, metric.distance(points.point(index), query)))
    { query, count: found.length(), matches, stats, }
  }) catch {
    _ => raise Usage("--radius needs r >= 0")
  }
  RadiusResult(metric, radius~, raw_radius~, batch~, rows~)
}

///|
fn execute_box(
  tree : @kdtree.KdTree,
  table : Table,
  raw_box : String,
) -> SearchResult raise CliError {
  let corners = raw_box.split(":").map(v => v.to_owned()).collect()
  if corners.length() != 2 {
    raise Usage("--box expects LO,LO:HI,HI")
  }
  let lo = parse_vector(corners[0], "--box")
  let hi = parse_vector(corners[1], "--box")
  let dim = table.columns.length()
  if lo.length() != dim || hi.length() != dim {
    raise Usage("--box needs \{dim} coordinates per corner")
  }
  if table.points.n == 0 {
    for j in 0..<dim {
      if lo[j] > hi[j] {
        raise Usage("--box needs lo <= hi")
      }
    }
  }
  let (found, stats) = tree.within_box_with_stats(
    search_vector(table.points, lo),
    search_vector(table.points, hi),
  ) catch {
    _ => raise Usage("--box needs lo <= hi")
  }
  BoxResult(lo, hi, found, stats)
}

///|
fn execute_pairs(
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  raw_radius : String,
  metric : @kdtree.Metric,
) -> SearchResult raise CliError {
  let radius = @string.parse_double(raw_radius) catch {
    _ => raise Usage("--pairs needs a number")
  }
  let (pairs, stats) = tree.pairs_within_with_stats(radius, metric~) catch {
    _ => raise Usage("--pairs needs r >= 0")
  }
  let matches = pairs
    .iter()
    .map(pair => {
      let (i, j) = pair
      (i, j, metric.distance(points.point(i), points.point(j)))
    })
  PairsResult({
    metric,
    radius,
    raw_radius,
    count: pairs.length(),
    matches,
    stats,
  })
}

///|
fn execute_request(
  request : SearchRequest,
  metric : @kdtree.Metric,
  table : Table,
  tree : @kdtree.KdTree,
  read_file : (String) -> String raise,
) -> SearchResult raise CliError {
  match request {
    Nearest(source, raw_k) => {
      let queries = load_queries(source, table.columns, read_file)
      execute_nearest(
        tree,
        table.points,
        queries,
        raw_k,
        metric,
        source is FromFile(_),
      )
    }
    Radius(source, raw_radius) => {
      let queries = load_queries(source, table.columns, read_file)
      execute_radius(
        tree,
        table.points,
        queries,
        raw_radius,
        metric,
        source is FromFile(_),
      )
    }
    Box(raw_box) => execute_box(tree, table, raw_box)
    Pairs(raw_radius) => execute_pairs(tree, table.points, raw_radius, metric)
  }
}
