///|
test "packaged rob_engine library executes all 7 transpiled multi-domain APIs with refutation cases" {
  let rf = @rt.RegFile16::new()

  // 1) CBF-QP 安全投影（正例 + 不可行反例）
  let u_safe = @rob_engine.safe_control_step(
    rf,
    [1.0, 3.0],
    -1.0,
    [-2.0, 0.0],
    0.0,
  ).unwrap()
  assert_true((u_safe[0] - -0.5).abs() < 1.0e-10)
  assert_true((u_safe[1] - 3.0).abs() < 1.0e-10)
  assert_true(
    @rob_engine.safe_control_step(rf, [1.0, 0.0], -1.0, [0.0, 0.0], 0.0)
    is Err(_),
  )

  // 2) Belnap 四值邏輯 + STL G[0,2] 量化魯棒度
  assert_eq(
    @rob_engine.verify_trit_and_stl(rf, @rt.T, @rt.U, [2.0, -0.5, 3.0]),
    @rt.U,
  )
  assert_true((rf.r0_acc - -0.5).abs() < 1.0e-12)

  // 3) 小增益 + Banach 壓縮映射
  let err_b = @rob_engine.check_gain_and_contraction(rf, 0.5, 0.8, 0.5).unwrap()
  assert_true((err_b - 0.25).abs() < 1.0e-12)
  assert_true(
    @rob_engine.check_gain_and_contraction(rf, 0.5, 0.8, 1.0) is Err(_),
  )

  // 4) 互資訊與資料處理不等式 DPI（滿足 vs 違反）
  let j_strong = @rt.joint_dist_new(rf, 2, 2, [0.45, 0.05, 0.05, 0.45]).unwrap()
  let j_weak = @rt.joint_dist_new(rf, 2, 2, [0.3, 0.2, 0.2, 0.3]).unwrap()
  assert_true(@rob_engine.check_info_dpi(rf, j_strong, j_weak) is Ok(_))
  assert_true(@rob_engine.check_info_dpi(rf, j_weak, j_strong) is Err(_))

  // 5) 李雅普諾夫 Cholesky 正定性與吸引域 ROA
  let p_pd = @rt.Mat::new(2, 2, [4.0, 2.0, 2.0, 3.0]).unwrap()
  assert_eq(
    @rob_engine.check_lyap_posdef_and_roa(rf, p_pd, [1.0, 0.5], 10.0),
    Ok(true),
  )
  assert_eq(
    @rob_engine.check_lyap_posdef_and_roa(rf, p_pd, [3.0, 3.0], 10.0),
    Ok(false),
  )

  // 6) Split Conformal 有限樣本分位數（正例 + 樣本不足反例）
  let q = @rob_engine.calibrate_conformal(
    rf,
    [0.9, 0.1, 0.5, 0.3, 0.7, 0.2, 0.8, 0.4, 0.6],
    0.2,
  ).unwrap()
  assert_true((q - 0.8).abs() < 1.0e-12)
  assert_true(@rob_engine.calibrate_conformal(rf, [0.1, 0.2], 0.1) is Err(_))

  // 7) Pearl 三步驟反事實推論
  let w = @rt.Mat::new(3, 3, [0.0, 2.0, -4.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0]).unwrap()
  let scm = @rt.ScmModel::new(3, w, [0.0, 0.0, 0.0]).unwrap()
  let y_cf = @rob_engine.eval_causal_cf(rf, scm, [1.0, 2.5, 5.5], 4.0).unwrap()
  assert_true((y_cf - 10.0).abs() < 1.0e-12)
}
