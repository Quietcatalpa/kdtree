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
fn execute_nearest(
  tree : @kdtree.KdTree,
  queries : Array[FixedArray[Double]],
  raw_k : String?,
  metric : @kdtree.Metric,
  batch : Bool,
) -> SearchResult raise {
  let k = match raw_k {
    Some(s) =>
      @string.parse_int(s) catch {
        _ => raise Usage("--k must be an integer")
      }
    None => 1
  }
  let rows = queries.map(query => {
    let (found, stats) = tree.knn_with_stats(query, k, metric~)
    let matches = found
      .iter()
      .map(neighbor => (neighbor.index, neighbor.distance))
    { query, count: found.length(), matches, stats, }
  }) catch {
    @kdtree.KdError::BadArgument(_) => raise Usage("--k must be at least 1")
    err => raise err
  }
  NearestResult(metric, k~, batch~, rows~)
}

///|
fn execute_radius(
  tree : @kdtree.KdTree,
  queries : Array[FixedArray[Double]],
  raw_radius : String,
  metric : @kdtree.Metric,
  batch : Bool,
) -> SearchResult raise {
  let radius = @string.parse_double(raw_radius) catch {
    _ => raise Usage("--radius needs a number")
  }
  let rows = queries.map(query => {
    let (found, stats) = tree.within_radius_with_stats(query, radius, metric~)
    let matches = found
      .iter()
      .map(index => (index, try! tree.distance_to(index, query, metric~)))
    { query, count: found.length(), matches, stats, }
  }) catch {
    @kdtree.KdError::BadArgument(_) => raise Usage("--radius needs r >= 0")
    err => raise err
  }
  RadiusResult(metric, radius~, raw_radius~, batch~, rows~)
}

///|
fn execute_box(
  tree : @kdtree.KdTree,
  table : Table,
  raw_box : String,
) -> SearchResult raise {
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
  let (found, stats) = tree.within_box_with_stats(lo, hi) catch {
    @kdtree.KdError::BadArgument(message) if !message.has_prefix(
        "box has lo > hi",
      ) => raise Usage(message)
    @kdtree.KdError::BadArgument(_) => raise Usage("--box needs lo <= hi")
    err => raise err
  }
  BoxResult(lo, hi, found, stats)
}

///|
fn execute_pairs(
  tree : @kdtree.KdTree,
  raw_radius : String,
  metric : @kdtree.Metric,
) -> SearchResult raise {
  let radius = @string.parse_double(raw_radius) catch {
    _ => raise Usage("--pairs needs a number")
  }
  let (pairs, stats) = tree.pairs_within_with_stats(radius, metric~) catch {
    @kdtree.KdError::BadArgument(_) => raise Usage("--pairs needs r >= 0")
    err => raise err
  }
  let matches = pairs
    .iter()
    .map(pair => {
      let (i, j) = pair
      (i, j, try! tree.distance_to(i, tree.points.point(j), metric~))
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
  try {
    match request {
      Nearest(source, raw_k) => {
        let queries = load_queries(source, table.columns, read_file)
        execute_nearest(tree, queries, raw_k, metric, source is FromFile(_))
      }
      Radius(source, raw_radius) => {
        let queries = load_queries(source, table.columns, read_file)
        execute_radius(tree, queries, raw_radius, metric, source is FromFile(_))
      }
      Box(raw_box) => execute_box(tree, table, raw_box)
      Pairs(raw_radius) => execute_pairs(tree, raw_radius, metric)
    }
  } catch {
    Usage(msg) => raise Usage(msg)
    @kdtree.KdError::DimensionMismatch(expected~, got~) =>
      raise Usage("dimension mismatch: expected \{expected}, got \{got}")
    @kdtree.KdError::NotFinite(point~, dim~) =>
      raise Usage("non-finite coordinate at point \{point}, dimension \{dim}")
    @kdtree.KdError::BadArgument(msg) => raise Usage(msg)
    _ => raise Usage("unexpected query execution error")
  }
}
