///|
test "k-NN separates the two moons" {
  let (acc1, _) = @moons.evaluate(1)
  let (acc15, cm) = @moons.evaluate(15)
  assert_true(acc1 > 0.8)
  assert_true(acc15 > 0.8)
  inspect(cm[0][0] + cm[0][1] + cm[1][0] + cm[1][1], content="200")
}
