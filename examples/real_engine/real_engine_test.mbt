///|
test "transpiled real_engine executes CBF-QP, Belnap Trit, STL, Banach contraction & Pearl counterfactual (with refutations)" {
  let rf = @rt.RegFile16::new()

  // 1) 多維 CBF-QP 安全濾波：正例投影 + 反例不可行拒絕
  let u_safe = @real_engine.safe_control_step(
    rf,
    [1.0, 3.0],
    -1.0,
    [-2.0, 0.0],
    0.0,
  ).unwrap()
  assert_true((u_safe[0] - -0.5).abs() < 1.0e-10)
  assert_true((u_safe[1] - 3.0).abs() < 1.0e-10)
  // 反例：L_g h = [0, 0] 且漂移不安全，轉譯函式必回傳 Err
  assert_true(
    @real_engine.safe_control_step(rf, [1.0, 0.0], -1.0, [0.0, 0.0], 0.0)
    is Err(_),
  )

  // 2) Belnap 四值雙位元邏輯 + STL G[0,2] 量化魯棒度同步寫入 R0 (@acc)
  assert_eq(
    @real_engine.verify_trit_and_stl(rf, @rt.T, @rt.B, [2.0, -0.5, 3.0]),
    @rt.B,
  )
  assert_true((rf.r0_acc - -0.5).abs() < 1.0e-12) // G[0,2] 抓出最低點 -0.5

  // 3) 小增益定理 + Banach 壓縮映射：正例計算精確誤差界，反例 L>=1 必拒
  let err_b = @real_engine.check_gain_and_contraction(rf, 0.5, 0.8, 0.5).unwrap()
  assert_true((err_b - 0.25).abs() < 1.0e-12)
  assert_true(
    @real_engine.check_gain_and_contraction(rf, 0.5, 0.8, 1.0) is Err(_),
  )

  // 4) Pearl 三步驟反事實推論：Z -> X (2), Z -> Y (-4), X -> Y (3)
  let w = @rt.Mat::new(3, 3, [0.0, 2.0, -4.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0]).unwrap()
  let scm = @rt.ScmModel::new(3, w, [0.0, 0.0, 0.0]).unwrap()
  let cf_y = @real_engine.eval_causal_cf(rf, scm, [1.0, 2.5, 5.5], 4.0).unwrap()
  assert_true((cf_y - 10.0).abs() < 1.0e-12)
}
