///|
/// 領域 13 (不變量 G61-G65) 與 領域 14 (Lipschitz 連續性 G66-G70)

///|
/// G61: inv — 在樣本狀態集上驗證正不變量契約：P(x) => P(f(x))
/// 若找到反例，回傳 Err(反例索引)
pub fn inv_check_step(
  rf : RegFile16,
  samples : Array[Array[Double]],
  pred : (Array[Double]) -> Bool,
  step_fn : (Array[Double]) -> Array[Double],
) -> Result[Int32, Int32] {
  let mut checked = 0
  for i = 0; i < samples.length(); i = i + 1 {
    if pred(samples[i]) {
      checked = checked + 1
      let nx = step_fn(samples[i])
      if !pred(nx) {
        rf.r6_frm = 0UL
        return Err(i)
      }
    }
  }
  rf.r6_frm = checked.to_uint64()
  Ok(checked)
}

///|
/// G62: loop_inv — 驗證迴圈歸納不變量：初始成立 P(s0) 且連續 max_steps 步保持 P(s_k) => P(s_{k+1})
pub fn loop_inv_verify(
  rf : RegFile16,
  s0 : Double,
  max_steps : Int32,
  pred : (Double) -> Bool,
  step_fn : (Double) -> Double,
) -> Result[Double, String] {
  if !pred(s0) {
    return Err("迴圈不變量初始條件 (Base Case) 失敗")
  }
  let mut cur = s0
  for k = 0; k < max_steps; k = k + 1 {
    let nxt = step_fn(cur)
    if !pred(nxt) {
      return Err(
        "迴圈不變量於第 " +
        (k + 1).to_string() +
        " 步保持性 (Preservation) 失敗",
      )
    }
    cur = nxt
  }
  rf.r6_frm = max_steps.to_uint64()
  rf.r2_cnt = max_steps
  Ok(cur)
}

///|
/// G63: induct — 有限狀態機上的 k-歸納法 (k-Induction) 證明檢驗：
/// 1) Base Case: 從 init_mask 出發的前 k-1 步可達狀態皆滿足 safe_mask
/// 2) Inductive Step: 任意長度為 k 的合法轉移路徑若皆落於 safe_mask，其下一步必仍在 safe_mask
pub fn k_induction_verify(
  rf : RegFile16,
  g : BitGraph,
  init_mask : UInt64,
  safe_mask : UInt64,
  k : Int32,
) -> Result[Bool, String] {
  if k <= 0 {
    return Err("k-歸納步數 k 必須 >= 1")
  }
  let unsafe_mask = safe_mask.lnot() & ((1UL << g.num_nodes) - 1UL)
  // Step 1: Base case (檢查 0..k-1 步可達集是否都安全)
  let mut reach = init_mask
  for _step = 0; _step < k; _step = _step + 1 {
    if (reach & unsafe_mask) != 0UL {
      return Ok(false)
    }
    reach = graph_post(rf, g, reach)
  }
  // Step 2: Inductive step
  // 計算所有「存在長度為 k-1 的全安全前驅路徑到達節點 u」的集合 valid_end
  let mut valid_end = safe_mask
  for _step = 1; _step < k; _step = _step + 1 {
    valid_end = graph_post(rf, g, valid_end) & safe_mask
  }
  // 從 valid_end 再走一步，若全部落在 safe_mask 內則 k-歸納成立！
  let after_k = graph_post(rf, g, valid_end)
  let holds = (after_k & unsafe_mask) == 0UL
  rf.r6_frm = if holds { safe_mask } else { 0UL }
  rf.r2_cnt = k
  Ok(holds)
}

///|
/// G64: pos_inv — 多面體邊界點之 Nagumo 切錐條件認證：
/// 對每條活躍約束 (|a_i^T x - b_i| <= tol)，必須滿足 a_i^T f(x) <= tol
pub fn nagumo_pos_inv(
  rf : RegFile16,
  poly : Polytope,
  x : Array[Double],
  fx : Array[Double],
  tol : Double,
) -> Result[Unit, Int32] {
  let ax = match mat_vec_mul(poly.a, x) {
    Ok(v) => v
    Err(_) => return Err(-1)
  }
  let afx = match mat_vec_mul(poly.a, fx) {
    Ok(v) => v
    Err(_) => return Err(-1)
  }
  let mut active_mask : UInt64 = 0UL
  for i = 0; i < poly.a.rows; i = i + 1 {
    if ax[i] > poly.b[i] + tol {
      return Err(i) // 點本身已不在多面體內
    }
    if (ax[i] - poly.b[i]).abs() <= tol {
      active_mask = active_mask | (1UL << i)
      if afx[i] > tol {
        rf.r9_opt = active_mask
        return Err(i) // 向量場於第 i 邊界朝外，違反 Nagumo 正向不變條件
      }
    }
  }
  rf.r9_opt = active_mask
  Ok(())
}

///|
/// G66: lip_bound — 雙點 Lipschitz 連續性驗證 ||f(x) - f(y)||_2 <= L * ||x - y||_2
pub fn lip_verify_pair(
  rf : RegFile16,
  x : Array[Double],
  y : Array[Double],
  fx : Array[Double],
  fy : Array[Double],
  lip_l : Double,
) -> Result[(Double, Bool), String] {
  if lip_l < 0.0 {
    return Err("Lipschitz 常數 L 不可為負數")
  }
  let dx = match vec_sub(x, y) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let df = match vec_sub(fx, fy) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ndx = vec_norm2(dx)
  let ndf = vec_norm2(df)
  if ndx <= 1.0e-15 {
    let ok = ndf <= 1.0e-12
    rf.r12_gain = if ok { 0.0 } else { 1.0e30 }
    return Ok((rf.r12_gain, ok))
  }
  let emp_l = ndf / ndx
  rf.r12_gain = emp_l
  Ok((emp_l, emp_l <= lip_l + 1.0e-9))
}

///|
/// G67: spec_norm — 矩陣譜範數 ||W||_2 = sqrt(lambda_max(W^T W)) 冪迭代求解
pub fn spectral_norm(
  rf : RegFile16,
  w : Mat,
  iters : Int32,
) -> Result[Double, String] {
  if iters <= 0 {
    return Err("冪迭代步數必須大於 0")
  }
  let wt = mat_transpose(w)
  let gram = match mat_mul(wt, w) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let n = w.cols
  // 非均勻初始化避免與對稱特徵向量正交
  let v = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    v[i] = 1.0 + 0.13 * (i + 1).to_double()
  }
  let init_nrm = vec_norm2(v)
  for i = 0; i < n; i = i + 1 {
    v[i] = v[i] / init_nrm
  }
  let mut eig = 0.0
  for _k = 0; _k < iters; _k = _k + 1 {
    let u = match mat_vec_mul(gram, v) {
      Ok(vec) => vec
      Err(e) => return Err(e)
    }
    let nrm = vec_norm2(u)
    if nrm <= 1.0e-15 {
      rf.r12_gain = 0.0
      return Ok(0.0)
    }
    eig = nrm
    for i = 0; i < n; i = i + 1 {
      v[i] = u[i] / nrm
    }
  }
  let sn = eig.sqrt()
  rf.r12_gain = sn
  Ok(sn)
}

///|
/// G68: lip_comp — 函數合成 Lipschitz 鏈式上界 L_{f o g} <= L_f * L_g
pub fn lip_compose(
  rf : RegFile16,
  lf : Double,
  lg : Double,
) -> Result[Double, String] {
  if lf < 0.0 || lg < 0.0 {
    return Err("Lipschitz 常數不可為負數")
  }
  let prod = lf * lg
  rf.r0_acc = prod
  rf.r12_gain = prod
  Ok(prod)
}

///|
/// G69: lip_local — 區域 Jacobian 無窮範數界限 ||J||_inf = max_i sum_j |J_ij|
pub fn lip_local_inf_norm(rf : RegFile16, jacobian : Mat) -> Double {
  let mut max_row = 0.0
  for i = 0; i < jacobian.rows; i = i + 1 {
    let mut row_sum = 0.0
    for j = 0; j < jacobian.cols; j = j + 1 {
      row_sum = row_sum + jacobian.at(i, j).abs()
    }
    if row_sum > max_row {
      max_row = row_sum
    }
  }
  rf.r4_src = max_row
  max_row
}

///|
/// G70: contract — Banach 壓縮映射認證 (0 <= L < 1) 與第 k 步先驗誤差上界 L^k / (1 - L) * ||x1 - x0||
pub fn banach_contract(
  rf : RegFile16,
  lip_l : Double,
  step_dist : Double,
  k_steps : Int32,
) -> Result[Double, String] {
  if lip_l < 0.0 || lip_l >= 1.0 {
    return Err(
      "非壓縮映射: Banach 定理要求 0 <= L < 1，實際 L=" +
      lip_l.to_string(),
    )
  }
  if step_dist < 0.0 || k_steps < 0 {
    return Err("步距與步數不可為負數")
  }
  let err_bound = @math.pow(lip_l, k_steps.to_double()) /
    (1.0 - lip_l) *
    step_dist
  rf.r5_dst = err_bound
  rf.r12_gain = lip_l
  Ok(err_bound)
}
