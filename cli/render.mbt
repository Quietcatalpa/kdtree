///|
priv struct TableMetadata {
  labels : Array[String]
  columns : Array[String]
  point_count : Int32
}

///|
const MIN_LABEL_WIDTH = 7

///|
const LABEL_SPACING = 2

///|
const RANK_WIDTH = 6

///|
const DISTANCE_SCALE = 1000000.0

///|
fn fmt(x : Double) -> String {
  let r = (x * DISTANCE_SCALE).round() / DISTANCE_SCALE
  r.to_string()
}

///|
fn pad(s : String, w : Int32) -> String {
  if s.length() >= w {
    s
  } else {
    s + " ".repeat(w - s.length())
  }
}

///|
fn label_width(labels : Array[String]) -> Int32 {
  let mut width = MIN_LABEL_WIDTH
  for label in labels {
    let padded = label.length() + LABEL_SPACING
    if padded > width {
      width = padded
    }
  }
  width
}

///|
fn metric_name(metric : @kdtree.Metric) -> String {
  match metric {
    Manhattan => "L1"
    Euclidean => "L2"
    Chebyshev => "Linf"
  }
}

///|
fn write_query_heading(out : StringBuilder, i : Int32) -> Unit {
  if i > 0 {
    out.write_string("\n")
  }
  out.write_string("query \{i + 1}\n")
}

///|
fn render_point_rows(
  table : TableMetadata,
  rows : Array[PointQueryRow],
  batch~ : Bool,
  ranked~ : Bool,
  heading : (Int32) -> String,
) -> String {
  let out = StringBuilder()
  let width = label_width(table.labels)
  for i, row in rows {
    if batch {
      write_query_heading(out, i)
    }
    out.write_string(heading(row.count))
    if ranked {
      out.write_string(
        "\{pad("rank", RANK_WIDTH)}\{pad("label", width)}distance\n",
      )
    }
    row.matches.eachi((rank, hit) => {
      let (index, distance) = hit
      if ranked {
        out.write_string(pad((rank + 1).to_string(), RANK_WIDTH))
      }
      out.write_string("\{pad(table.labels[index], width)}\{fmt(distance)}\n")
    })
  }
  out.to_string()
}

///|
fn TableMetadata::json_output(
  self : TableMetadata,
  mode : String,
  fields : Map[String, Json],
) -> String {
  let doc : Map[String, Json] = {
    "mode": Json::string(mode),
    "columns": @json.to_json(self.columns),
    "point_count": @json.to_json(self.point_count),
  }
  for key, value in fields {
    doc[key] = value
  }
  Json::object(doc).stringify()
}

///|
fn stats_json(stats : @kdtree.SearchStats) -> Json {
  {
    "nodes_visited": stats.nodes_visited,
    "distance_evals": stats.distance_evals,
  }
}

///|
fn query_json(table : TableMetadata, row : PointQueryRow) -> Json {
  let neighbors = row.matches
    .map(hit => {
      let (index, distance) = hit
      (
        { "index": index, "label": table.labels[index], "distance": distance } :
        Json)
    })
    .collect()
  { "query": row.query, "neighbors": neighbors, "stats": stats_json(row.stats) }
}

///|
fn json_integer(value : Int64) -> Json {
  // Keep the exact decimal digits of the 64-bit total as a JSON number.
  Json::number(value.to_double(), repr=value.to_string())
}

///|
fn render_box(
  table : TableMetadata,
  format : OutputFormat,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
  indices : Array[Int32],
  stats : @kdtree.SearchStats,
) -> String {
  match format {
    PlainText => {
      let out = StringBuilder()
      out.write_string(
        "\{indices.length()} of \{table.point_count} points inside the box\n",
      )
      for index in indices {
        out.write_string("\{table.labels[index]}\n")
      }
      out.to_string()
    }
    JsonOutput => {
      let neighbors = indices.map(index => {
        ({ "index": index, "label": table.labels[index] } : Json)
      })
      table.json_output("box", {
        "lo": @json.to_json(lo),
        "hi": @json.to_json(hi),
        "neighbors": Json::array(neighbors),
        "stats": stats_json(stats),
      })
    }
  }
}

///|
fn render_pairs(
  table : TableMetadata,
  format : OutputFormat,
  result : PairResult,
) -> String {
  let name = metric_name(result.metric)
  match format {
    PlainText => {
      let out = StringBuilder()
      out.write_string(
        "\{result.count} pairs within \{result.raw_radius} (\{name}) among \{table.point_count} points\n",
      )
      for hit in result.matches {
        let (i, j, distance) = hit
        out.write_string(
          "\{table.labels[i]}\t\{table.labels[j]}\t\{fmt(distance)}\n",
        )
      }
      out.to_string()
    }
    JsonOutput => {
      let pairs = result.matches
        .map(hit => {
          let (i, j, distance) = hit
          (
            {
              "indices": [i, j],
              "labels": [table.labels[i], table.labels[j]],
              "distance": distance,
            } : Json)
        })
        .collect()
      let stats : Json = {
        "nodes_visited": json_integer(result.stats.nodes_visited),
        "distance_evals": json_integer(result.stats.distance_evals),
      }
      table.json_output("pairs", {
        "metric": Json::string(name.to_lower()),
        "radius": @json.to_json(result.radius),
        "pairs": Json::array(pairs),
        "stats": stats,
      })
    }
  }
}

///|
fn render(
  table : TableMetadata,
  format : OutputFormat,
  result : SearchResult,
) -> String {
  match result {
    NearestResult(metric, k~, batch~, rows~) => {
      let name = metric_name(metric)
      match format {
        PlainText =>
          render_point_rows(table, rows, batch~, ranked=true, count => {
            "\{count} nearest of \{table.point_count} points (\{name})\n"
          })
        JsonOutput =>
          table.json_output("nearest", {
            "metric": Json::string(name.to_lower()),
            "k": @json.to_json(k),
            "queries": Json::array(rows.map(row => query_json(table, row))),
          })
      }
    }
    RadiusResult(metric, radius~, raw_radius~, batch~, rows~) => {
      let name = metric_name(metric)
      match format {
        PlainText =>
          render_point_rows(table, rows, batch~, ranked=false, count => {
            "\{count} of \{table.point_count} points within \{raw_radius} (\{name})\n"
          })
        JsonOutput =>
          table.json_output("radius", {
            "metric": Json::string(name.to_lower()),
            "radius": @json.to_json(radius),
            "queries": Json::array(rows.map(row => query_json(table, row))),
          })
      }
    }
    BoxResult(lo, hi, indices, stats) =>
      render_box(table, format, lo, hi, indices, stats)
    PairsResult(pairs) => render_pairs(table, format, pairs)
  }
}
