///|
/// Splits one CSV line, honouring double quotes.
fn split_line(line : String) -> Array[String] raise CliError {
  let out : Array[String] = []
  let cur = StringBuilder()
  let mut quoted = false
  let chars = line.iter().collect()
  let mut k = 0
  while k < chars.length() {
    let c = chars[k]
    if quoted {
      if c == '"' {
        if k + 1 < chars.length() && chars[k + 1] == '"' {
          cur.write_char('"')
          k = k + 1
        } else {
          quoted = false
        }
      } else {
        cur.write_char(c)
      }
    } else if c == '"' {
      quoted = true
    } else if c == ',' {
      out.push(cur.to_string().trim().to_owned())
      cur.reset()
    } else {
      cur.write_char(c)
    }
    k = k + 1
  }
  if quoted {
    raise Usage("unclosed CSV quote")
  }
  out.push(cur.to_string().trim().to_owned())
  out
}

///|
/// Validated points, row labels, and coordinate column names parsed from a CSV table.
///
/// ```mbt check
/// test {
///   let table = @cli.read_table(
///     "city,lon,lat\nBeijing,116.4,39.9\n",
///     [],
///     Some("city"),
///   )
///   assert_eq(table.columns, ["lon", "lat"])
///   assert_eq(table.labels, ["Beijing"])
///   assert_eq(table.points.n, 1)
/// }
/// ```
pub struct Table {
  /// Validated point coordinates in selected column order.
  points : @kdtree.Points
  /// Per-row labels from the `--label` column, or stringified zero-based indices (`"0"`, `"1"`, ...).
  labels : Array[String]
  /// Selected coordinate column names in query order.
  columns : Array[String]
}

///|
priv struct SelectedColumns {
  coordinates : Array[(Int32, String)]
  label_index : Int32?
}

///|
fn find_column(header : Array[String], name : String) -> Int32 raise CliError {
  for i, column in header {
    if column == name {
      return i
    }
  }
  raise Usage("no column named \{name}")
}

///|
fn select_columns(
  header : Array[String],
  cols : Array[String],
  label : String?,
) -> SelectedColumns raise CliError {
  let label_index = match label {
    Some(name) => Some(find_column(header, name))
    None => None
  }
  let coordinates = []
  if cols.is_empty() {
    for i, name in header {
      if label_index != Some(i) {
        coordinates.push((i, name))
      }
    }
  } else {
    for name in cols {
      coordinates.push((find_column(header, name), name))
    }
  }
  { coordinates, label_index, }
}

///|
priv enum CoordinateSource {
  Inline(String)
  QueryLine(Int32)
  PointCell(Int32, String)
}

///|
fn parse_coordinate(
  value : StringView,
  source : CoordinateSource,
) -> Double raise CliError {
  let coordinate = @string.parse_double(value) catch {
    _ =>
      raise Usage(
        match source {
          Inline(what) => "\{what}: \"\{value}\" is not a number"
          QueryLine(line) =>
            "--queries line \{line}: \"\{value}\" is not a number"
          PointCell(line, column) =>
            "line \{line}: \"\{value}\" in column \{column} is not a number"
        },
      )
  }
  if coordinate.is_nan() || coordinate.is_inf() {
    match source {
      Inline(what) => raise Usage("\{what}: coordinates must be finite")
      QueryLine(line) =>
        raise Usage("--queries line \{line}: coordinates must be finite")
      // Points::from_rows checks finiteness after all point rows have been parsed.
      PointCell(_, _) => ()
    }
  }
  coordinate
}

///|
fn read_point_rows(
  lines : Array[String],
  header : Array[String],
  selected : SelectedColumns,
) -> (Array[Array[Double]], Array[String]) raise CliError {
  let rows = []
  let labels = []
  for r in 1..<lines.length() {
    let line_no = r + 1
    let cells = split_line(lines[r])
    if cells.length() != header.length() {
      raise Usage(
        "line \{line_no} has \{cells.length()} fields, expected \{header.length()}",
      )
    }
    rows.push(
      selected.coordinates.map(column => {
        let (i, name) = column
        parse_coordinate(cells[i], PointCell(line_no, name))
      }),
    )
    labels.push(
      match selected.label_index {
        Some(i) => cells[i]
        None => "\{r - 1}"
      },
    )
  }
  (rows, labels)
}

///|
/// Parses a headered CSV string into a `Table`.
///
/// Parameters:
/// - `text`: Raw CSV text containing a header line and zero or more data rows (blank lines are skipped).
/// - `cols`: Coordinate column names to extract in order; when empty, all columns except `label` are used.
/// - `label`: Optional column name for row labels; when `None`, rows are labeled `"0"`, `"1"`, ...
///
/// Errors:
/// - `CliError::Usage` if `text` has no non-empty lines, a named column is missing,
///   a quoted field is not closed on the same line, a row has the wrong field count, or any coordinate cell is non-numeric or non-finite.
///
/// ```mbt check
/// test {
///   let table = @cli.read_table("id,x,y\np0,1,2\n", ["y", "x"], Some("id"))
///   assert_eq(table.columns, ["y", "x"])
///   assert_eq(table.points.at(0, 0), 2.0)
/// }
/// ```
pub fn read_table(
  text : String,
  cols : Array[String],
  label : String?,
) -> Table raise CliError {
  let lines : Array[String] = []
  for l in text.split("\n") {
    let s = l.trim_end(chars="\r").to_owned()
    if s.trim().length() > 0 {
      lines.push(s)
    }
  }
  if lines.length() == 0 {
    raise Usage("the points file is empty")
  }
  let first = lines[0]
  let header = split_line(
    if first.has_prefix("\uFEFF") {
      first[1:].to_owned()
    } else {
      first
    },
  )
  let selected = select_columns(header, cols, label)
  let (rows, labels) = read_point_rows(lines, header, selected)
  let points = @kdtree.Points::from_rows(rows) catch {
    _ => raise Usage("coordinates must be finite numbers")
  }
  let columns = selected.coordinates.map(column => column.1)
  { points, labels, columns, }
}

///|
fn parse_vector(s : String, what : String) -> FixedArray[Double] raise CliError {
  let parts = s.split(",").collect()
  let source = CoordinateSource::Inline(what)
  FixedArray::makei(parts.length(), i => parse_coordinate(parts[i], source))
}

///|
fn read_queries(
  text : String,
  dim : Int32,
) -> Array[FixedArray[Double]] raise CliError {
  let queries = []
  let mut line_no = 0
  for line in text.split("\n") {
    line_no = line_no + 1
    if line.trim().length() == 0 {
      continue
    }
    let cells = split_line(line.to_owned())
    if cells.length() != dim {
      raise Usage(
        "--queries line \{line_no}: expected \{dim} coordinates, got \{cells.length()}",
      )
    }
    let source = QueryLine(line_no)
    queries.push(
      FixedArray::makei(dim, i => parse_coordinate(cells[i], source)),
    )
  }
  if queries.is_empty() {
    raise Usage("the queries file is empty")
  }
  queries
}
