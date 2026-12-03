///|
fn approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// 領域 01 (G01-G05): 多三值/Belnap四值完整真值表 + Łukasiewicz 殘差律 + 矛盾態拒絕
test "D01 multi-valued logic: Belnap B4 dual-bitplane truth table & Lukasiewicz residuation" {
  let rf = @rt.RegFile16::new()
  // G01 & G02: 驗證 Belnap B4 無分支雙位元真值表
  assert_eq(@rt.trit_new(rf, @rt.T), @rt.T)
  assert_eq(rf.r1_trit, 1)
  assert_eq(@rt.trit_kand(rf, @rt.T, @rt.U), @rt.U)
  assert_eq(@rt.trit_kand(rf, @rt.F, @rt.U), @rt.F)
  assert_eq(@rt.trit_kand(rf, @rt.T, @rt.B), @rt.B)
  assert_eq(@rt.trit_kand(rf, @rt.F, @rt.B), @rt.F)
  assert_eq(@rt.trit_kor(rf, @rt.T, @rt.U), @rt.T)
  assert_eq(@rt.trit_kor(rf, @rt.F, @rt.U), @rt.U)
  assert_eq(@rt.trit_kor(rf, @rt.F, @rt.B), @rt.B)
  assert_eq(@rt.trit_knot(rf, @rt.U), @rt.U)
  assert_eq(@rt.trit_knot(rf, @rt.B), @rt.B)

  // G03: Łukasiewicz 蘊涵與殘差律 x (*) (x ->_L y) <= y，且越界必拒
  let imp = @rt.trit_luka(rf, 0.8, 0.3).unwrap()
  assert_true(approx_eq(imp, 0.5, 1.0e-12))
  let tnorm = @rt.trit_luka_tnorm(0.8, imp).unwrap()
  assert_true(tnorm <= 0.3 + 1.0e-12)
  assert_true(@rt.trit_luka(rf, 1.2, 0.5) is Err(_)) // 反例：超界必拒

  // G04: 量詞摺疊
  assert_eq(@rt.trit_quant(rf, @rt.ForAll, [@rt.T, @rt.U, @rt.T]), @rt.U)
  assert_eq(@rt.trit_quant(rf, @rt.ForAll, [@rt.T, @rt.U, @rt.F]), @rt.F)
  assert_eq(@rt.trit_quant(rf, @rt.Exists, [@rt.F, @rt.U, @rt.T]), @rt.T)

  // G05: tgate 路由；遇矛盾態 B 必須回報 Err
  assert_eq(@rt.trit_gate(rf, @rt.U, 10.0, -10.0, 0.5), Ok(0.5))
  assert_true(@rt.trit_gate(rf, @rt.B, 10.0, -10.0, 0.5) is Err(_))
}

///|
/// 領域 02 (G06-G10): 狀態轉移、駐留時間拒絕、零越檢測與重置
test "D02 state transition: linear affine dynamics, dwell-time rejection, zero-crossing & reset" {
  let rf = @rt.RegFile16::new()
  // 反例：非法對齊位元組必拒
  assert_true(@rt.state_new(rf, [1.0, 0.0], 24) is Err(_))

  let st = @rt.state_new(rf, [1.0, 0.0], 64).unwrap()
  let a = @rt.Mat::new(2, 2, [0.5, 0.1, 0.0, 0.8]).unwrap()
  let b = @rt.Mat::new(2, 1, [0.0, 1.0]).unwrap()
  let nx = @rt.state_trans_linear(rf, st, a, b, [2.0]).unwrap()
  assert_true(approx_eq(nx[0], 0.5, 1.0e-12))
  assert_true(approx_eq(nx[1], 2.0, 1.0e-12))

  // G08: 駐留時間未達 min_dwell=3 時必須拒絕切換！
  assert_eq(@rt.state_switch_dwell(rf, st, 1, 3), false)
  assert_eq(st.mode, 0)
  // 再推進兩步達到 dwell_steps = 3 後才允許切換
  let _ = @rt.state_trans_linear(rf, st, a, b, [0.0]).unwrap()
  let _ = @rt.state_trans_linear(rf, st, a, b, [0.0]).unwrap()
  assert_eq(@rt.state_switch_dwell(rf, st, 1, 3), true)
  assert_eq(st.mode, 1)

  // G09: 零越檢測（正反方向與無跨越）
  assert_eq(@rt.state_guard_zcross(rf, -0.2, 0.1), @rt.RisingEdge)
  assert_eq(@rt.state_guard_zcross(rf, 0.5, -0.01), @rt.FallingEdge)
  assert_eq(@rt.state_guard_zcross(rf, 0.5, 0.2), @rt.NoCross)

  // G10: 重置縮放映射
  let reset_m = @rt.Mat::new(2, 2, [0.5, 0.0, 0.0, 0.5]).unwrap()
  let after = @rt.state_reset_swap(rf, st, Some(reset_m)).unwrap()
  assert_true(approx_eq(after[0], 0.25, 1.0e-12))
}

///|
/// 領域 03 (G11-G15) & 領域 06 (G26-G30): 熵鏈式法則、KL支撐集違規、互資訊、CMI與DPI反證
test "D03 & D06 information theory: conditional entropy, chain rule, KL support violation, MI, CMI, DPI" {
  let rf = @rt.RegFile16::new()
  // 負權重必須被拒
  assert_true(@rt.dist_new(rf, [-0.1, 1.1]) is Err(_))

  // 構造非獨立 2x2 聯合分佈 P(X, Y) = [[0.4, 0.1], [0.1, 0.4]]
  let jd = @rt.joint_dist_new(rf, 2, 2, [0.4, 0.1, 0.1, 0.4]).unwrap()
  let (h_xy, h_x, h_y_x, resid) = @rt.entropy_chain_verify(rf, jd)
  // H(X) = 1.0 bit, H(Y|X) = -0.8*log2(0.8) - 0.2*log2(0.2) ~= 0.721928094887
  assert_true(approx_eq(h_x, 1.0, 1.0e-12))
  assert_true(approx_eq(h_y_x, 0.7219280948873623, 1.0e-10))
  assert_true(resid < 1.0e-12)
  assert_true(approx_eq(h_xy, h_x + h_y_x, 1.0e-12))

  // G14: KL 散度非負性、零點、以及支撐集違規（Q=0 而 P>0 必報錯）
  let p = @rt.dist_new(rf, [0.5, 0.5]).unwrap()
  let q = @rt.dist_new(rf, [0.25, 0.75]).unwrap()
  let q_bad = @rt.dist_new(rf, [1.0, 0.0]).unwrap()
  assert_true(approx_eq(@rt.kl_divergence(rf, p, p).unwrap(), 0.0, 1.0e-12))
  assert_true(@rt.kl_divergence(rf, p, q).unwrap() > 0.2)
  assert_true(@rt.kl_divergence(rf, p, q_bad) is Err(_))

  // G26: 獨立分佈 I(X;Y) == 0；相關分佈 I(X;Y) == H(Y) - H(Y|X)
  let jd_indep = @rt.joint_dist_new(rf, 2, 2, [0.25, 0.25, 0.25, 0.25]).unwrap()
  assert_true(approx_eq(@rt.mutual_info(rf, jd_indep), 0.0, 1.0e-12))
  let mi_dep = @rt.mutual_info(rf, jd)
  assert_true(approx_eq(mi_dep, 1.0 - h_y_x, 1.0e-10))

  // G27: 條件互資訊 I(X; Y | Z)：當 Z=X=Y 時給定 Z 後 X,Y 條件獨立 => CMI == 0
  let j3_cond_indep = @rt.joint_dist_3d_new(
    2,
    2,
    2,
    // z=0: (0,0)=0.5; z=1: (1,1)=0.5
    [0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5],
  ).unwrap()
  assert_true(approx_eq(@rt.cond_mutual_info(rf, j3_cond_indep), 0.0, 1.0e-12))

  // G28: DPI 正反例（違反 I(X;Z) > I(X;Y) 必拒）
  assert_true(@rt.dpi_verify(rf, 0.8, 0.5, 1.0e-9) is Ok(_))
  assert_true(@rt.dpi_verify(rf, 0.4, 0.7, 1.0e-9) is Err(_))

  // G29 & G30: IB 目標與樣本直方圖估計（完全線性相關樣本 MI 應接近 log2(bins)）
  let ib = @rt.ib_lagrangian(rf, jd, jd, 2.0).unwrap()
  assert_true(approx_eq(ib, -mi_dep, 1.0e-10))
  let xs = [0.0, 0.25, 0.5, 0.75, 1.0, 0.1, 0.4, 0.6, 0.9, 0.99]
  let est = @rt.mi_hist_estimate(rf, xs, xs, 4).unwrap()
  assert_true(est > 1.5)
}

///|
/// 領域 04 (G16-G20): 不可判定邊界 — 燃料耗盡必中止、預言機預算拒答、Rice 降級、超時截斷
test "D04 undecidable boundary: fuel exhaustion, semi-decider, oracle cap, rice cut & timeout" {
  let rf = @rt.RegFile16::new()
  // G16 & G17: 永遠回傳 U 的半判定器在燃料=5 後必須誠實回傳 UnknownExhausted(5)
  let fb1 = @rt.fuel_new(rf, 5).unwrap()
  let out1 = @rt.semi_decide(rf, fb1, fn(_k) { @rt.U })
  assert_eq(out1, @rt.UnknownExhausted(5))
  assert_eq(fb1.remaining, 0)

  // 在第 3 步證實時提前終止，保留剩餘燃料
  let fb2 = @rt.fuel_new(rf, 10).unwrap()
  let out2 = @rt.semi_decide(rf, fb2, fn(k) {
    if k == 3 {
      @rt.T
    } else {
      @rt.U
    }
  })
  assert_eq(out2, @rt.ProvenTrue(3))
  assert_eq(fb2.remaining, 6)

  // G18: 預言機預算耗盡時必拒
  let fb3 = @rt.fuel_new(rf, 2).unwrap()
  assert_eq(@rt.oracle_query(rf, fb3, 2, fn() { @rt.T }), Ok(@rt.T))
  assert_true(@rt.oracle_query(rf, fb3, 1, fn() { @rt.T }) is Err(_))

  // G19 & G20: Rice 降級標記與超限截斷
  let r_res = @rt.rice_overapprox(rf, false, true)
  assert_eq(r_res.downgraded_from_undecidable, true)
  assert_true(@rt.timeout_check(rf, 120, 100) is Err(_))
  assert_eq(@rt.timeout_check(rf, 40, 100), Ok(60))
}

///|
/// 領域 05 (G21-G25): 多面體投影、不可行集拒絕、PGD最佳化、KKT四條件正反例、64-bit活躍集
test "D05 optimal feasible region: polytope projection, infeasible rejection, PGD, KKT & active set" {
  let rf = @rt.RegFile16::new()
  // 盒狀多面體 [0, 2] x [0, 2]：x0 <= 2, x1 <= 2, -x0 <= 0, -x1 <= 0
  let a = @rt.Mat::new(4, 2, [1.0, 0.0, 0.0, 1.0, -1.0, 0.0, 0.0, -1.0]).unwrap()
  let poly = @rt.polytope_new(rf, a, [2.0, 2.0, 0.0, 0.0]).unwrap()

  // G22: 把外部點 (5.0, -3.0) 投影至 (2.0, 0.0)
  let proj = @rt.polytope_project(rf, poly, [5.0, -3.0], 50, 1.0e-9).unwrap()
  assert_true(approx_eq(proj[0], 2.0, 1.0e-7))
  assert_true(approx_eq(proj[1], 0.0, 1.0e-7))

  // 反例：矛盾空多面體 x <= 0 且 -x <= -1 (即 x >= 1) 必須回報不可行 Err！
  let a_empty = @rt.Mat::new(2, 1, [1.0, -1.0]).unwrap()
  let empty_poly = @rt.polytope_new(rf, a_empty, [0.0, -1.0]).unwrap()
  assert_true(@rt.polytope_project(rf, empty_poly, [0.5], 50, 1.0e-9) is Err(_))

  // G23: min 0.5*(x0^2 + x1^2) - 3*x0 - 1*x1 s.t. x in [0,2]^2
  // 無約束極小值為 (3, 1)，投影到 [0,2]^2 之唯一最優解為 x* = (2, 1)，目標值 = 0.5*(4+1) - 6 - 1 = -4.5
  let q = @rt.Mat::identity(2)
  let (x_opt, obj) = @rt.polytope_pgd_min(
    rf,
    poly,
    q,
    [-3.0, -1.0],
    [0.0, 0.0],
    0.2,
    100,
  ).unwrap()
  assert_true(approx_eq(x_opt[0], 2.0, 1.0e-6))
  assert_true(approx_eq(x_opt[1], 1.0, 1.0e-6))
  assert_true(approx_eq(obj, -4.5, 1.0e-6))

  // G24: KKT 正例：在 x*=(2,1) 處 grad_f = (-1, 0)，活躍約束為約束 0 (x0 <= 2)，對偶乘子 lambda = [1, 0, 0, 0]
  let rep_ok = @rt.kkt_verify(
    rf,
    poly,
    [-1.0, 0.0],
    x_opt,
    [1.0, 0.0, 0.0, 0.0],
    1.0e-5,
  ).unwrap()
  assert_eq(rep_ok.all_satisfied, true)
  // 反例：錯誤對偶乘子 lambda = [0, 0, 0, 0] 必違反 stationarity
  let rep_bad = @rt.kkt_verify(
    rf,
    poly,
    [-1.0, 0.0],
    x_opt,
    [0.0, 0.0, 0.0, 0.0],
    1.0e-5,
  ).unwrap()
  assert_eq(rep_bad.all_satisfied, false)
  assert_eq(rep_bad.stationarity_ok, false)

  // G25: 活躍集位元遮罩（僅第 0 條約束 x0=2 活躍 => bit0 = 1UL）
  let mask = @rt.active_set_mask(rf, poly, x_opt, 1.0e-5).unwrap()
  assert_eq(mask, 1UL)
}

///|
/// 領域 07 (G31-G35) & 領域 08 (G36-G40): Cholesky正定性(含非正定反例)、李雅普諾夫衰減與多維CBF-QP(含不可行反例)
test "D07 & D08 Lyapunov & CBF: Cholesky posdef, decay refutation & multi-dim CBF-QP" {
  let rf = @rt.RegFile16::new()
  // G33: 正定矩陣 [[4, 2], [2, 3]] 的 Cholesky 分解 L 滿足 L L^T == P
  let p_pd = @rt.Mat::new(2, 2, [4.0, 2.0, 2.0, 3.0]).unwrap()
  let l = @rt.lyap_posdef_cholesky(rf, p_pd).unwrap()
  let recon = @rt.mat_mul(l, @rt.mat_transpose(l)).unwrap()
  let err = @rt.mat_frob_norm(@rt.mat_sub(recon, p_pd).unwrap())
  assert_true(err < 1.0e-12)

  // 反例：不定矩陣 [[1, 2], [2, 1]]（行列式 = -3）與非對稱矩陣必須被拒！
  let p_indef = @rt.Mat::new(2, 2, [1.0, 2.0, 2.0, 1.0]).unwrap()
  assert_true(@rt.lyap_posdef_cholesky(rf, p_indef) is Err(_))
  let p_asym = @rt.Mat::new(2, 2, [2.0, 1.0, 0.0, 2.0]).unwrap()
  assert_true(@rt.lyap_posdef_cholesky(rf, p_asym) is Err(_))

  // G31, G32, G34, G35: 穩定系統 f(x) = -x => Vdot = -2*V 滿足 decay(lambda=1.5)，不穩定系統 f(x)=+x 必被拒
  let x = [1.0, 0.5]
  let v = @rt.lyap_quad(rf, p_pd, x).unwrap()
  let vdot_stable = @rt.lyap_dot_quad(rf, p_pd, x, [-1.0, -0.5]).unwrap()
  let vdot_unstable = @rt.lyap_dot_quad(rf, p_pd, x, [1.0, 0.5]).unwrap()
  assert_true(@rt.lyap_decay_verify(rf, v, vdot_stable, 1.5, 1.0e-9) is Ok(_))
  assert_true(
    @rt.lyap_decay_verify(rf, v, vdot_unstable, 1.5, 1.0e-9) is Err(_),
  )
  assert_eq(@rt.lyap_in_roa(rf, p_pd, x, 10.0), Ok(true))
  assert_eq(@rt.lyap_in_roa(rf, p_pd, [3.0, 3.0], 10.0), Ok(false))

  // G36-G40: 2D 安全球 h(x) = 1 - ||x||^2，狀態在邊界 x=(1, 0)，grad(h)=(-2, 0)
  let (h, grad_h) = @rt.cbf_eval_ball(rf, [1.0, 0.0], [0.0, 0.0], 1.0).unwrap()
  assert_true(approx_eq(h, 0.0, 1.0e-12))
  let lf = @rt.cbf_lie_f(rf, grad_h, [0.5, 0.0]).unwrap() // L_f h = -1.0 (往外漂移!)
  let lg = @rt.cbf_lie_g(rf, grad_h, @rt.Mat::identity(2)).unwrap() // L_g h = [-2.0, 0.0]
  let ah = @rt.cbf_class_k(rf, 2.0, 0.5, h).unwrap()
  // 標稱控制 u_nom = [1.0, 3.0] 違反安全約束 (psi = -1 + (-2)*1 + 0 = -3 < 0)
  // 最優投影 u_safe 必須不改動 y 軸 (u_y=3.0)，並將 u_x 拉回 -0.5 滿足 -1 + (-2)*(-0.5) = 0
  let u_safe = @rt.cbf_qp_project(rf, [1.0, 3.0], lf, lg, ah).unwrap()
  assert_true(approx_eq(u_safe[0], -0.5, 1.0e-10))
  assert_true(approx_eq(u_safe[1], 3.0, 1.0e-10))
  // 反例：當控制權威 L_g h == [0, 0] 且 psi < 0 時必須回報不可行 Err！
  assert_true(
    @rt.cbf_qp_project(rf, [1.0, 0.0], -1.0, [0.0, 0.0], 0.0) is Err(_),
  )
}

///|
/// 領域 09 (G41-G45): H_inf 頻掃與解析值比對、L2增益、DARE Riccati 殘差驗算、小增益反例與 Biquad
test "D09 H_inf & small-gain: analytical H_inf norm, DARE residual, small-gain refutation & biquad" {
  let rf = @rt.RegFile16::new()
  // G41: 一階低通系統 G(s) = 2 / (s + 4) => A=[-4], B=[1], C=[2], D=[0]
  // 解析 H_inf 範數為 |G(0)| = 2 / 4 = 0.5！
  let a1 = @rt.Mat::new(1, 1, [-4.0]).unwrap()
  let b1 = @rt.Mat::new(1, 1, [1.0]).unwrap()
  let c1 = @rt.Mat::new(1, 1, [2.0]).unwrap()
  let d1 = @rt.Mat::new(1, 1, [0.0]).unwrap()
  let (hinf, peak_w) = @rt.hinf_norm_sweep(rf, a1, b1, c1, d1, [
    0.0, 1.0, 4.0, 10.0,
  ]).unwrap()
  assert_true(approx_eq(hinf, 0.5, 1.0e-9))
  assert_true(approx_eq(peak_w, 0.0, 1.0e-12))

  // G42: L2 增益正反例
  let (ratio, ok_hi) = @rt.l2_gain_verify(rf, [1.0, 1.0], [2.0, 2.0], 0.6).unwrap()
  assert_true(approx_eq(ratio, 0.5, 1.0e-12))
  assert_eq(ok_hi, true)
  let (_, ok_lo) = @rt.l2_gain_verify(rf, [1.0, 1.0], [2.0, 2.0], 0.4).unwrap()
  assert_eq(ok_lo, false)

  // G43: 標量 DARE 解析驗證：A=1, B=1, Q=1, R=1 => P = (1 + sqrt(5))/2 (黃金比例 ~= 1.61803398875)
  let one = @rt.Mat::new(1, 1, [1.0]).unwrap()
  let (p_sol, resid) = @rt.solve_dare(rf, one, one, one, one, 200, 1.0e-12).unwrap()
  let golden = (1.0 + 5.0.sqrt()) / 2.0
  assert_true(approx_eq(p_sol.at(0, 0), golden, 1.0e-9))
  assert_true(resid < 1.0e-11)

  // G44: 小增益定理正反例
  assert_true(@rt.small_gain_verify(rf, 0.5, 1.8) is Ok(_))
  assert_true(@rt.small_gain_verify(rf, 0.5, 2.0) is Err(_)) // 乘積 == 1.0 必拒

  // G45: 一階低通 Biquad y[k] = 0.5 x[k] + 0.5 y[k-1] 對單位階躍輸入收斂至 1.0
  let flt = @rt.Biquad::new(0.5, 0.0, 0.0, -0.5, 0.0)
  let step_out = @rt.biquad_filter(rf, flt, [1.0, 1.0, 1.0, 1.0, 1.0])
  assert_true(approx_eq(step_out[0], 0.5, 1.0e-12))
  assert_true(approx_eq(step_out[1], 0.75, 1.0e-12))
  assert_true(approx_eq(step_out[4], 0.96875, 1.0e-12))
}

///|
/// 領域 10 (G46-G50): STL 時態邏輯量化魯棒度正反例與遞迴 AST 評估
test "D10 temporal logic: STL always, eventually, until, next & recursive robustness" {
  let rf = @rt.RegFile16::new()
  let sig = [2.0, 1.5, -0.5, 3.0, 4.0]
  assert_true(
    approx_eq(@rt.stl_always(rf, sig, 0, 0, 2).unwrap(), -0.5, 1.0e-12),
  )
  assert_true(
    approx_eq(@rt.stl_eventually(rf, sig, 0, 1, 3).unwrap(), 3.0, 1.0e-12),
  )
  assert_true(approx_eq(@rt.stl_next(rf, sig, 1, 2).unwrap(), 3.0, 1.0e-12))
  // 越界窗口必報錯
  assert_true(@rt.stl_always(rf, sig, 3, 0, 5) is Err(_))

  // G48: phi1 U[1, 3] phi2
  let p1 = [1.0, 0.8, -0.2, 1.0, 1.0]
  let p2 = [-1.0, 0.5, 2.0, 2.0, 2.0]
  // tp=1: min(p2[1]=0.5, min(p1[0..1])=0.8) = 0.5
  // tp=2: min(p2[2]=2.0, min(p1[0..2])=-0.2) = -0.2
  // tp=3: min(p2[3]=2.0, min(p1[0..3])=-0.2) = -0.2 => max = 0.5
  assert_true(
    approx_eq(@rt.stl_until(rf, p1, p2, 0, 1, 3).unwrap(), 0.5, 1.0e-12),
  )

  // G50: 複合公式 G[0,1](x >= 1.0) && F[2,4](x >= 3.5)
  let phi = @rt.And(
    @rt.Always(0, 1, @rt.GeThreshold(1.0)),
    @rt.Eventually(2, 4, @rt.GeThreshold(3.5)),
  )
  // G[0,1](x>=1.0) = min(1.0, 0.5) = 0.5; F[2,4](x>=3.5) = max(-4.0, -0.5, 0.5) = 0.5 => min = 0.5 > 0 (滿足)
  assert_true(
    approx_eq(@rt.stl_eval_formula(rf, phi, sig, 0).unwrap(), 0.5, 1.0e-12),
  )
  // 提高門檻至 4.5 則必為負魯棒度（違反）
  let phi_fail = @rt.Eventually(2, 4, @rt.GeThreshold(4.5))
  assert_true(@rt.stl_eval_formula(rf, phi_fail, sig, 0).unwrap() < 0.0)
}

///|
/// 領域 11 (G51-G55) & 領域 12 (G56-G60): 嚴格區間除零拒、Zonotope流管與降階包絡、位元圖不動點與CPre
test "D11 & D12 reachability: strict interval div0, zonotope flowpipe/reduction, bitgraph fixpoint & CPre" {
  let rf = @rt.RegFile16::new()
  // G52: 區間算術與除零拒絕
  let i1 = @rt.interval_new(rf, 2.0, 4.0).unwrap()
  let i_zero = @rt.interval_new(rf, -1.0, 1.0).unwrap()
  let i_pos = @rt.interval_new(rf, 2.0, 4.0).unwrap()
  assert_true(@rt.interval_div(i1, i_zero) is Err(_))
  let q_iv = @rt.interval_div(i1, i_pos).unwrap()
  assert_true(q_iv.lo <= 0.5 && q_iv.hi >= 2.0)

  // G51, G53, G54, G55: Zonotope 流管與 Girard 盒狀降階嚴格包含檢驗
  let g0 = @rt.Mat::new(2, 2, [0.5, 0.2, 0.0, 0.3]).unwrap()
  let z0 = @rt.zono_new(rf, [1.0, 0.0], g0).unwrap()
  let w_bloat = @rt.zono_new(
    rf,
    [0.0, 0.0],
    @rt.Mat::new(2, 1, [0.1, 0.1]).unwrap(),
  ).unwrap()
  let dyn_a = @rt.Mat::new(2, 2, [0.5, 0.0, 0.0, 0.5]).unwrap()
  let pipe = @rt.zono_flowpipe(rf, dyn_a, z0, w_bloat, 3).unwrap()
  assert_eq(pipe.length(), 4)
  // 第 3 步有 2 + 3 = 5 個生成元，降階為 2x2 對角盒狀生成元後包絡盒應完全一致
  let z3 = pipe[3]
  assert_eq(z3.generators.cols, 5)
  let hull_orig = @rt.zono_interval_hull(z3)
  let z3_red = @rt.zono_reduce_box(rf, z3).unwrap()
  assert_eq(z3_red.generators.cols, 2)
  let hull_red = @rt.zono_interval_hull(z3_red)
  assert_true(approx_eq(hull_orig[0].hi, hull_red[0].hi, 1.0e-12))
  assert_true(approx_eq(hull_orig[1].lo, hull_red[1].lo, 1.0e-12))

  // G56-G60: 4 節點位元圖 0 -> 1 -> 2, 2 -> 2; 3 -> 0
  let bg = @rt.BitGraph::new(4, [1UL << 1, 1UL << 2, 1UL << 2, 1UL << 0]).unwrap()
  assert_eq(@rt.graph_post(rf, bg, 1UL << 0), 1UL << 1)
  assert_eq(@rt.graph_pre(rf, bg, 1UL << 0), 1UL << 3)
  let fb = @rt.fuel_new(rf, 10).unwrap()
  let (reach, _steps) = @rt.graph_fixpoint_reach(rf, bg, 1UL << 0, fb).unwrap()
  assert_eq(reach, (1UL << 0) | (1UL << 1) | (1UL << 2))
  // 避障：節點 3 不可達 => 安全 Ok；節點 2 可達 => 回傳反例節點 Err(2)
  assert_eq(@rt.bitset_avoid_check(rf, reach, 1UL << 3), Ok(()))
  assert_eq(@rt.bitset_avoid_check(rf, reach, 1UL << 2), Err(2))

  // G60: CPre(T={2})：節點 0 有動作 a0->{1,2}(不安全) 與 a1->{2}(安全) => 0 可控；節點 1 只有 {0,2} => 不可控
  let actions : Array[Array[UInt64]] = [
    [(1UL << 1) | (1UL << 2), 1UL << 2],
    [(1UL << 0) | (1UL << 2)],
    [1UL << 2],
  ]
  let cpre = @rt.graph_cpre(rf, actions, 1UL << 2).unwrap()
  assert_eq(cpre, (1UL << 0) | (1UL << 2))
}

///|
/// 領域 13 (G61-G65) & 領域 14 (G66-G70): k=1失敗但k=2成功之k-歸納、Nagumo反例、譜範數與Banach壓縮
test "D13 & D14 invariants & Lipschitz: k-induction separation, Nagumo refutation, spectral norm & Banach" {
  let rf = @rt.RegFile16::new()
  // G61 & G62: 正不變量反例檢出與迴圈不變量
  let inv_bad = @rt.inv_check_step(rf, [[0.5], [1.5]], fn(x) { x[0] <= 2.0 }, fn(
    x,
  ) {
    [x[0] * 2.0]
  })
  assert_eq(inv_bad, Err(1)) // x=1.5 -> 3.0 破壞不變量，精準回報索引 1！
  assert_true(
    @rt.loop_inv_verify(rf, 1.0, 5, fn(s) { s >= 0.0 }, fn(s) { s * 0.5 })
    is Ok(_),
  )
  assert_true(
    @rt.loop_inv_verify(rf, 1.0, 5, fn(s) { s >= 0.0 }, fn(s) { s - 0.5 })
    is Err(_),
  )

  // G63: 構造經典 k-歸納分離案例（4 狀態：init={0}, safe={0,1,2}, unsafe={3}）
  // 邊：0->1, 1->0 (安全環)，且不可達垃圾狀態 2->3（無任何前驅進入 2！）
  // k=1 時：從任意 safe={0,1,2} 走一步會從 2 走到 unsafe 3 => k=1 歸納失敗 (false)！
  // k=2 時：任意長度 2 的安全路徑必以 {0,1} 結尾（2 無安全前驅），下一步落於 {0,1} => k=2 歸納成功 (true)！
  let g_kind = @rt.BitGraph::new(4, [1UL << 1, 1UL << 0, 1UL << 3, 1UL << 3]).unwrap()
  let safe_mask = (1UL << 0) | (1UL << 1) | (1UL << 2)
  assert_eq(
    @rt.k_induction_verify(rf, g_kind, 1UL << 0, safe_mask, 1),
    Ok(false),
  )
  assert_eq(
    @rt.k_induction_verify(rf, g_kind, 1UL << 0, safe_mask, 2),
    Ok(true),
  )

  // G64: Nagumo 邊界條件：多面體 x0 <= 1，點 (1, 0) 上流場向內 (-0.5, 0) 通過，向外 (+0.5, 0) 必拒
  let p_box = @rt.polytope_new(rf, @rt.Mat::new(1, 2, [1.0, 0.0]).unwrap(), [
    1.0,
  ]).unwrap()
  assert_eq(
    @rt.nagumo_pos_inv(rf, p_box, [1.0, 0.0], [-0.5, 0.0], 1.0e-9),
    Ok(()),
  )
  assert_eq(
    @rt.nagumo_pos_inv(rf, p_box, [1.0, 0.0], [0.5, 0.0], 1.0e-9),
    Err(0),
  )

  // G66-G70: 譜範數與解析奇異值比對（對角矩陣 diag(3, -5) 譜範數精確為 5.0）
  let w = @rt.Mat::new(2, 2, [3.0, 0.0, 0.0, -5.0]).unwrap()
  let sn = @rt.spectral_norm(rf, w, 40).unwrap()
  assert_true(approx_eq(sn, 5.0, 1.0e-8))
  assert_true(approx_eq(@rt.lip_local_inf_norm(rf, w), 5.0, 1.0e-12))
  let (emp, ok_l) = @rt.lip_verify_pair(rf, [0.0], [1.0], [0.0], [3.0], 2.0).unwrap()
  assert_true(approx_eq(emp, 3.0, 1.0e-12))
  assert_eq(ok_l, false) // 實測斜率 3 > 契約 2 必判 false
  let comp = @rt.lip_compose(rf, 0.4, 0.5).unwrap()
  assert_true(approx_eq(comp, 0.2, 1.0e-12))
  // Banach 壓縮映射：L=0.5 誤差界 0.5^3 / (1 - 0.5) * 1.0 = 0.25；L=1.0 必拒
  assert_true(
    approx_eq(@rt.banach_contract(rf, 0.5, 1.0, 3).unwrap(), 0.25, 1.0e-12),
  )
  assert_true(@rt.banach_contract(rf, 1.0, 1.0, 3) is Err(_))
}

///|
/// 領域 15 (G71-G75) & 領域 16 (G76-G80): Conformal、選擇性風險、RCPS、精煉違規與維度不合拒絕
test "D15 & D16 conformal risk & dependent/refinement types" {
  let rf = @rt.RegFile16::new()
  // G71: Split Conformal n=9, alpha=0.2 => ceil(10 * 0.8) = 8 => 第 8 大分數 = 0.8
  let scores = [0.9, 0.1, 0.5, 0.3, 0.7, 0.2, 0.8, 0.4, 0.6]
  let q = @rt.conformal_quantile(rf, scores, 0.2).unwrap()
  assert_true(approx_eq(q, 0.8, 1.0e-12))
  // 反例：n=5, alpha=0.1 => ceil(6 * 0.9) = 6 > 5，無法給出有限樣本保證必拒
  assert_true(
    @rt.conformal_quantile(rf, [0.1, 0.2, 0.3, 0.4, 0.5], 0.1) is Err(_),
  )

  // G72, G73, G74, G75: 覆蓋率、棄權、選擇性風險與 Hoeffding RCPS
  assert_true(
    approx_eq(
      @rt.empirical_coverage(rf, [0.2, 0.9, 0.5, 0.8], 0.8).unwrap(),
      0.75,
      1.0e-12,
    ),
  )
  assert_eq(@rt.selective_abstain(rf, 42.0, 0.6, 0.8), @rt.Abstained(0.6))
  assert_eq(@rt.selective_abstain(rf, 42.0, 0.9, 0.8), @rt.Accepted(42.0))
  let (sr, cov) = @rt.selective_risk(rf, [0.1, 0.9, 0.2, 0.8], [
    true, false, true, false,
  ]).unwrap()
  assert_true(approx_eq(sr, 0.15, 1.0e-12))
  assert_true(approx_eq(cov, 0.5, 1.0e-12))
  assert_true(@rt.selective_risk(rf, [0.1, 0.2], [false, false]) is Err(_)) // 0 覆蓋率必拒

  let losses_100 = Array::make(100, 0.05)
  let (ucb, ctrl_ok) = @rt.rcps_hoeffding_ucb(rf, losses_100, 0.25, 0.05).unwrap()
  assert_true(ucb > 0.15 && ucb < 0.20)
  assert_eq(ctrl_ok, true)
  let (_, ctrl_tight) = @rt.rcps_hoeffding_ucb(rf, losses_100, 0.10, 0.05).unwrap()
  assert_eq(ctrl_tight, false) // 目標 alpha=0.10 低於 UCB 必判不安全

  // G76, G77, G78, G80: 精煉型別、Pi-Vec、Sigma-Pair 與維度矩陣乘法（全附違規反例）
  assert_true(@rt.refine_check(rf, 5.0, "positive", fn(x) { x > 0.0 }) is Ok(_))
  assert_true(
    @rt.refine_check(rf, -1.0, "positive", fn(x) { x > 0.0 }) is Err(_),
  )
  assert_true(@rt.pi_vec_make(rf, 3, [1.0, 2.0, 3.0]) is Ok(_))
  assert_true(@rt.pi_vec_make(rf, 3, [1.0, 2.0]) is Err(_))
  assert_true(@rt.sigma_pack(rf, 4.0, "even_ge_2", fn(x) { x >= 2.0 }) is Ok(_))
  assert_true(
    @rt.sigma_pack(rf, 1.0, "even_ge_2", fn(x) { x >= 2.0 }) is Err(_),
  )
  let m23 = @rt.Mat::zeros(2, 3)
  let m42 = @rt.Mat::zeros(4, 2)
  assert_true(@rt.dim_matmul(rf, m23, m42) is Err(_)) // 2x3 * 4x2 必拒
}

///|
/// 領域 17 (G81-G85): SCM 環偵測、do圖手術與條件差、Pearl三步驟反事實、Simpson's Paradox後門調整
test "D17 structural equations (SCM): cycle detection, Pearl do-surgery, 3-step counterfactual & backdoor" {
  let rf = @rt.RegFile16::new()
  // G81 反例：含環因果圖 0 -> 1 -> 0 必須被 Kahn 演算法偵測拒絕！
  let cyc_w = @rt.Mat::new(2, 2, [0.0, 1.0, 1.0, 0.0]).unwrap()
  let cyc_scm = @rt.ScmModel::new(2, cyc_w, [0.0, 0.0]).unwrap()
  assert_true(@rt.scm_topo_sort(rf, cyc_scm) is Err(_))

  // 構造真實三節點混淆因果圖：
  // 0: Z (混淆因子), 1: X (處理), 2: Y (結果)
  // Z = U_z
  // X = 2*Z + U_x
  // Y = 3*X - 4*Z + U_y
  let w = @rt.Mat::new(3, 3, [
    0.0, 2.0, -4.0, // Z -> X (2), Z -> Y (-4)
     0.0, 0.0, 3.0, // X -> Y (3)
     0.0, 0.0, 0.0,
  ]).unwrap()
  let scm = @rt.ScmModel::new(3, w, [0.0, 0.0, 0.0]).unwrap()
  assert_eq(@rt.scm_topo_sort(rf, scm), Ok([0, 1, 2]))

  // G82: 觀測世界 U = [1, 0.5, 2] => Z=1, X=2.5, Y=3*2.5 - 4*1 + 2 = 5.5
  let obs = @rt.scm_eval(rf, scm, [1.0, 0.5, 2.0]).unwrap()
  assert_true(approx_eq(obs[0], 1.0, 1.0e-12))
  assert_true(approx_eq(obs[1], 2.5, 1.0e-12))
  assert_true(approx_eq(obs[2], 5.5, 1.0e-12))

  // G83: 圖手術 do(X = 0) 切斷 Z->X 邊，Z 保持 1.0，X 固定 0.0，Y = 3*0 - 4*1 + 2 = -2.0
  let intervened = @rt.scm_do_intervene(rf, scm, [1.0, 0.5, 2.0], 1, 0.0).unwrap()
  assert_true(approx_eq(intervened[0], 1.0, 1.0e-12))
  assert_true(approx_eq(intervened[1], 0.0, 1.0e-12))
  assert_true(approx_eq(intervened[2], -2.0, 1.0e-12))

  // G84: Pearl 反事實三步驟：僅知觀測值 obs=[1.0, 2.5, 5.5]（不知道 U！），
  // 問「若該同一個體當初改採 do(X = 4.0)，其 Y 會是多少？」
  // Abduction 反推 U=[1.0, 0.5, 2.0] -> Action do(X=4) -> Prediction Y = 3*4 - 4*1 + 2 = 10.0！
  let y_cf = @rt.scm_counterfactual(rf, scm, obs, 1, 4.0, 2).unwrap()
  assert_true(approx_eq(y_cf, 10.0, 1.0e-12))

  // G85: Simpson's Paradox 後門調整：
  // 輕症 (P=0.5) 治癒率 0.9，重症 (P=0.5) 治癒率 0.5 => E[Y|do(X=1)] = 0.70
  let pz = @rt.dist_new(rf, [0.5, 0.5]).unwrap()
  let ate_treated = @rt.scm_backdoor_adjust(rf, [0.9, 0.5], pz).unwrap()
  assert_true(approx_eq(ate_treated, 0.7, 1.0e-12))
}
