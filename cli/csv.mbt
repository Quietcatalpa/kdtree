///|
/// Splits one CSV line, honouring double quotes.
fn split_line(line : String) -> Array[String] {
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
  out.push(cur.to_string().trim().to_owned())
  out
}

///|
/// Points read from a CSV file, with optional labels.
pub struct Table {
  points : @kdtree.Points
  labels : Array[String]
  columns : Array[String]
}

///|
/// Parses the CSV text: `cols` selects coordinate columns (all non-label
/// columns when empty), `label` names a text column used in the output.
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
  let header = split_line(lines[0])
  let find = (name : String) => {
    for i in 0..<header.length() {
      if header[i] == name {
        return Some(i)
      }
    }
    None
  }
  let label_idx = match label {
    Some(name) =>
      match find(name) {
        Some(i) => Some(i)
        None => raise Usage("no column named \{name}")
      }
    None => None
  }
  let coord_idx : Array[Int32] = []
  let coord_names : Array[String] = []
  if cols.length() > 0 {
    for c in cols {
      match find(c) {
        Some(i) => {
          coord_idx.push(i)
          coord_names.push(c)
        }
        None => raise Usage("no column named \{c}")
      }
    }
  } else {
    for i in 0..<header.length() {
      if label_idx != Some(i) {
        coord_idx.push(i)
        coord_names.push(header[i])
      }
    }
  }
  let rows : Array[Array[Double]] = []
  let labels : Array[String] = []
  for r in 1..<lines.length() {
    let cells = split_line(lines[r])
    if cells.length() != header.length() {
      raise Usage(
        "line \{r + 1} has \{cells.length()} fields, expected \{header.length()}",
      )
    }
    rows.push(
      coord_idx.map(i => {
        @string.parse_double(cells[i]) catch {
          _ =>
            raise Usage(
              "line \{r + 1}: \"\{cells[i]}\" in column \{header[i]} is not a number",
            )
        }
      }),
    )
    labels.push(
      match label_idx {
        Some(i) => cells[i]
        None => "\{r - 1}"
      },
    )
  }
  let points = @kdtree.Points::from_rows(rows) catch {
    _ => raise Usage("coordinates must be finite numbers")
  }
  { points, labels, columns: coord_names, }
}

///|
fn parse_vector(s : String, what : String) -> FixedArray[Double] raise CliError {
  let parts = s.split(",").collect()
  FixedArray::makei(parts.length(), i => {
    let x = @string.parse_double(parts[i]) catch {
      _ => raise Usage("\{what}: \"\{parts[i]}\" is not a number")
    }
    if x.is_nan() || x.is_inf() {
      raise Usage("\{what}: coordinates must be finite")
    }
    x
  })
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
    let q = FixedArray::makei(dim, i => {
      let x = @string.parse_double(cells[i]) catch {
        _ =>
          raise Usage(
            "--queries line \{line_no}: \"\{cells[i]}\" is not a number",
          )
      }
      if x.is_nan() || x.is_inf() {
        raise Usage("--queries line \{line_no}: coordinates must be finite")
      }
      x
    })
    queries.push(q)
  }
  if queries.is_empty() {
    raise Usage("the queries file is empty")
  }
  queries
}
