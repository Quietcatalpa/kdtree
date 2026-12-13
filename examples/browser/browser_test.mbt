///|
test "query uses supplied coordinates and rejects a second input file" {
  let csv = "x,y\n1,1\n4,2"
  let out = @browser.run_demo(
    "--points\npoints.csv\n--query\n4,2\n--k\n1\n--json", csv,
  )
  assert_true(out.contains("\"index\":1"))
  assert_true(
    @browser.run_demo("--points\np\n--queries\nq", csv).contains("one file"),
  )
}

///|
test "help and invalid arguments use the same interface as the command line" {
  assert_true(@browser.run_demo("--help", "").has_prefix("usage:"))
  assert_true(@browser.run_demo("--bad-input", "").has_prefix("error:"))
}
