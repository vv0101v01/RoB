///|
/// 領域 09：H_inf 控制與小增益定理 (G41-G45)

///|
/// 計算給定頻率 omega 上複數傳遞矩陣 G(jw) = C (jw I - A)^{-1} B + D 之最大奇異值
/// 透過 2n x 2n 實數同構矩陣求解 (jw I - A)^{-1}，再對 G^* G 做冪迭代求最大奇異值
fn eval_freq_sigma_max(
  a : Mat,
  b : Mat,
  c : Mat,
  d : Mat,
  omega : Double,
) -> Result[Double, String] {
  let n = a.rows
  let m = b.cols
  let p = c.rows
  if a.cols != n || b.rows != n || c.cols != n || d.rows != p || d.cols != m {
    return Err("狀態空間矩陣 (A, B, C, D) 維度不一致")
  }
  // 實數同構 [ -A, -wI ; wI, -A ] 對應 (-A + j w I)
  let block = Mat::zeros(2 * n, 2 * n)
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      let neg_a = -a.at(i, j)
      block.set(i, j, neg_a)
      block.set(n + i, n + j, neg_a)
    }
    block.set(i, n + i, -omega)
    block.set(n + i, i, omega)
  }
  let inv = match mat_inv(block) {
    Ok(inv_m) => inv_m
    Err(_) =>
      return Err(
        "系統在頻率 omega=" + omega.to_string() + " 存在虛軸極點",
      )
  }
  // 拆出實部 Re_inv (左上) 與虛部 Im_inv (左下)
  let re_inv = Mat::zeros(n, n)
  let im_inv = Mat::zeros(n, n)
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      re_inv.set(i, j, inv.at(i, j))
      im_inv.set(i, j, inv.at(n + i, j))
    }
  }
  let g_re_part = match mat_mul(c, re_inv) {
    Ok(tmp) =>
      match mat_mul(tmp, b) {
        Ok(cb) =>
          match mat_add(cb, d) {
            Ok(res) => res
            Err(e) => return Err(e)
          }
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let g_im_part = match mat_mul(c, im_inv) {
    Ok(tmp) =>
      match mat_mul(tmp, b) {
        Ok(cb) => cb
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  // 建構 2p x 2m 實數同構矩陣 G_real = [G_re, -G_im; G_im, G_re]，其最大奇異值與複數 G(jw) 完全相同！
  let g_iso = Mat::zeros(2 * p, 2 * m)
  for i = 0; i < p; i = i + 1 {
    for j = 0; j < m; j = j + 1 {
      let r = g_re_part.at(i, j)
      let im = g_im_part.at(i, j)
      g_iso.set(i, j, r)
      g_iso.set(i, m + j, -im)
      g_iso.set(p + i, j, im)
      g_iso.set(p + i, m + j, r)
    }
  }
  let gt = mat_transpose(g_iso)
  let gram = match mat_mul(gt, g_iso) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  // 對稱半正定 Gram 矩陣冪迭代求最大特徵值
  let dim = 2 * m
  let v = Array::make(dim, 1.0 / dim.to_double().sqrt())
  let mut eig = 0.0
  for _iter = 0; _iter < 40; _iter = _iter + 1 {
    let w = match mat_vec_mul(gram, v) {
      Ok(vec) => vec
      Err(e) => return Err(e)
    }
    let nrm = vec_norm2(w)
    if nrm <= 1.0e-15 {
      return Ok(0.0)
    }
    eig = nrm
    for i = 0; i < dim; i = i + 1 {
      v[i] = w[i] / nrm
    }
  }
  Ok(eig.sqrt())
}

///|
/// G41: hinf_norm — 在頻率網格 omegas 上精確掃描 ||G||_inf = sup_w sigma_max(G(jw))
pub fn hinf_norm_sweep(
  rf : RegFile16,
  a : Mat,
  b : Mat,
  c : Mat,
  d : Mat,
  omegas : Array[Double],
) -> Result[(Double, Double), String] {
  if omegas.length() == 0 {
    return Err("頻率掃描網格不可為空")
  }
  let mut best_norm = -1.0
  let mut peak_omega = omegas[0]
  for w in omegas {
    match eval_freq_sigma_max(a, b, c, d, w) {
      Ok(sig) =>
        if sig > best_norm {
          best_norm = sig
          peak_omega = w
        }
      Err(e) => return Err(e)
    }
  }
  rf.r12_gain = best_norm
  Ok((best_norm, peak_omega))
}

///|
/// G42: l2_gain — 時域 L2 能量增益認證 ||z||_2 <= gamma * ||w||_2
pub fn l2_gain_verify(
  rf : RegFile16,
  z_sig : Array[Double],
  w_sig : Array[Double],
  gamma : Double,
) -> Result[(Double, Bool), String] {
  if z_sig.length() == 0 || z_sig.length() != w_sig.length() {
    return Err("輸出 z 與擾動 w 訊號長度不匹配或為空")
  }
  if gamma <= 0.0 {
    return Err("L2 增益界限 gamma 必須大於 0")
  }
  let nz = vec_norm2(z_sig)
  let nw = vec_norm2(w_sig)
  if nw <= 1.0e-15 {
    let ok = nz <= 1.0e-12
    rf.r12_gain = if ok { 0.0 } else { 1.0e30 }
    return Ok((rf.r12_gain, ok))
  }
  let ratio = nz / nw
  rf.r12_gain = ratio
  Ok((ratio, ratio <= gamma + 1.0e-9))
}

///|
/// G43: riccati — 離散代數 Riccati 方程 (DARE) 迭代求解：
/// P = Q + A^T P A - A^T P B (R + B^T P B)^{-1} B^T P A
/// 回傳 (P, residual_frob_norm)
pub fn solve_dare(
  rf : RegFile16,
  a : Mat,
  b : Mat,
  q : Mat,
  r : Mat,
  max_iters : Int32,
  tol : Double,
) -> Result[(Mat, Double), String] {
  let n = a.rows
  let m = b.cols
  if a.cols != n ||
    b.rows != n ||
    q.rows != n ||
    q.cols != n ||
    r.rows != m ||
    r.cols != m {
    return Err("DARE 矩陣 (A, B, Q, R) 維度不匹配")
  }
  let at = mat_transpose(a)
  let bt = mat_transpose(b)
  let mut p = q
  let mut last_diff = 1.0e30
  for _iter = 0; _iter < max_iters; _iter = _iter + 1 {
    let pa = match mat_mul(p, a) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let at_p_a = match mat_mul(at, pa) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let pb = match mat_mul(p, b) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let at_p_b = match mat_mul(at, pb) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let bt_p_b = match mat_mul(bt, pb) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let s_mat = match mat_add(r, bt_p_b) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let s_inv = match mat_inv(s_mat) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let bt_p_a = match mat_mul(bt, pa) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let tmp = match mat_mul(at_p_b, s_inv) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let corr = match mat_mul(tmp, bt_p_a) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let q_plus = match mat_add(q, at_p_a) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let p_next = match mat_sub(q_plus, corr) {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let diff = match mat_sub(p_next, p) {
      Ok(d) => mat_frob_norm(d)
      Err(e) => return Err(e)
    }
    p = p_next
    last_diff = diff
    if diff <= tol {
      rf.r12_gain = mat_frob_norm(p)
      rf.r10_lyap = diff
      return Ok((p, diff))
    }
  }
  Err(
    "DARE 迭代未於最大步數內收斂，殘差=" + last_diff.to_string(),
  )
}

///|
/// G44: small_gain — 小增益互連穩定性定理嚴格認證 gamma1 * gamma2 < 1
pub fn small_gain_verify(
  rf : RegFile16,
  gamma1 : Double,
  gamma2 : Double,
) -> Result[Double, String] {
  if gamma1 < 0.0 || gamma2 < 0.0 {
    return Err("系統增益 gamma 不可為負數")
  }
  let prod = gamma1 * gamma2
  rf.r12_gain = prod
  if prod < 1.0 {
    rf.r1_trit = trit_encode(T)
    Ok(1.0 - prod) // 回傳穩定裕度
  } else {
    rf.r1_trit = trit_encode(F)
    Err(
      "小增益定理失敗: gamma1 * gamma2 = " + prod.to_string() + " >= 1.0",
    )
  }
}

///|
/// Direct-Form II Transposed 雙二階 (Biquad) IIR 迴路塑形濾波器
#derive(Eq, Debug)
pub(all) struct Biquad {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
  mut z1 : Double
  mut z2 : Double
}

///|
pub fn Biquad::new(
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> Biquad {
  { b0, b1, b2, a1, a2, z1: 0.0, z2: 0.0, }
}

///|
/// G45: loop_shape — 對離散訊號執行 Biquad IIR 迴路塑形濾波
pub fn biquad_filter(
  rf : RegFile16,
  flt : Biquad,
  input : Array[Double],
) -> Array[Double] {
  let out = Array::make(input.length(), 0.0)
  for i = 0; i < input.length(); i = i + 1 {
    let x = input[i]
    let y = flt.b0 * x + flt.z1
    flt.z1 = flt.b1 * x - flt.a1 * y + flt.z2
    flt.z2 = flt.b2 * x - flt.a2 * y
    out[i] = y
  }
  rf.r5_dst = if out.length() > 0 { out[out.length() - 1] } else { 0.0 }
  out
}
