///|
fn metric_label(metric : @kdtree.Metric) -> String {
  match metric {
    Manhattan => "L1"
    Euclidean => "L2"
    Chebyshev => "Linf"
  }
}

///|
fn format_summary(
  result : DbscanResult,
  eps : Double,
  min_samples : Int32,
  metric : @kdtree.Metric,
) -> String {
  let out = StringBuilder()
  let n = result.labels.length()
  let k = result.cluster_sizes.length()
  let m = metric_label(metric)
  out.write_string(
    "DBSCAN(eps=\{eps}, min_samples=\{min_samples}, metric=\{m}): \{n} points, \{k} clusters, \{result.noise_count} noise, \{result.core_count} core\n",
  )
  for id, size in result.cluster_sizes {
    out.write_string("cluster \{id}: \{size} points\n")
  }
  out.write_string("noise: \{result.noise_count} points\n")
  out.to_string()
}

///|
fn format_csv(points : @kdtree.Points, result : DbscanResult) -> String {
  let out = StringBuilder()
  if points.dim == 2 {
    out.write_string("index,x,y,cluster\n")
  } else {
    out.write_string("index")
    for j in 0..<points.dim {
      out.write_string(",x\{j}")
    }
    out.write_string(",cluster\n")
  }
  for i in 0..<points.n {
    out.write_string("\{i}")
    for j in 0..<points.dim {
      out.write_string(",\{points.at(i, j)}")
    }
    out.write_string(",\{result.labels[i]}\n")
  }
  out.to_string()
}

///|
fn format_kd_error(err : @kdtree.KdError) -> String {
  match err {
    DimensionMismatch(expected~, got~) =>
      "dimension mismatch: expected \{expected}, got \{got}"
    NotFinite(point~, dim~) =>
      "non-finite coordinate at point \{point}, dim \{dim}"
    BadArgument(msg) => msg
  }
}

///|
fn format_error(err : DbscanError) -> String {
  match err {
    InvalidParam(msg) => "error: " + msg
    TreeError(kd_err) => "error: " + format_kd_error(kd_err)
  }
}
