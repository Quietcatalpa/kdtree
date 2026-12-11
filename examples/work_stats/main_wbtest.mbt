///|
test "README workload has reproducible distance and node counts" {
  let expected = [
    (2, 5962, 3399),
    (3, 11275, 5126),
    (5, 34571, 13049),
    (8, 153227, 47869),
  ]
  for (dim, distances, nodes) in expected {
    assert_eq(measure(dim, 200), (distances, nodes), msg="dimension \{dim}")
  }
}
