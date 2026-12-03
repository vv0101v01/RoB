///|
/// 領域 05：最佳可行域 (G21-G25)
/// 凸多面體可行域 P = { x in R^n | A * x <= b }
#derive(Eq, Debug)
pub(all) struct Polytope {
  a : Mat
  b : Array[Double]
}

///|
/// G21: polytope — 構造多面體可行域並校驗維度一致性
pub fn polytope_new(
  rf : RegFile16,
  a : Mat,
  b : Array[Double],
) -> Result[Polytope, String] {
  if a.rows != b.length() {
    return Err("多面體約束矩陣列數與右側向量 b 長度不匹配")
  }
  rf.r9_opt = 0UL
  Ok({ a, b, })
}

///|
pub fn polytope_max_violation(
  poly : Polytope,
  x : Array[Double],
) -> Result[Double, String] {
  let ax = match mat_vec_mul(poly.a, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut max_v = -1.0e30
  for i = 0; i < ax.length(); i = i + 1 {
    let diff = ax[i] - poly.b[i]
    if diff > max_v {
      max_v = diff
    }
  }
  Ok(max_v)
}

///|
/// G22: feasible — 檢查點 x 是否可行，並透過交替半空間投影拉回多面體內
/// 若多面體為空集（不可行），在 max_iters 後回傳 Err
pub fn polytope_project(
  rf : RegFile16,
  poly : Polytope,
  x_init : Array[Double],
  max_iters : Int32,
  tol : Double,
) -> Result[Array[Double], String] {
  if poly.a.cols != x_init.length() {
    return Err("投影點維度與多面體空間維度不匹配")
  }
  let x = x_init.copy()
  let m = poly.a.rows
  let n = poly.a.cols
  for _iter = 0; _iter < max_iters; _iter = _iter + 1 {
    let mut worst = 0.0
    for i = 0; i < m; i = i + 1 {
      let mut dot = 0.0
      let mut norm2 = 0.0
      for j = 0; j < n; j = j + 1 {
        let aij = poly.a.at(i, j)
        dot = dot + aij * x[j]
        norm2 = norm2 + aij * aij
      }
      let viol = dot - poly.b[i]
      if viol > worst {
        worst = viol
      }
      if viol > 0.0 && norm2 > 1.0e-15 {
        let scale = viol / norm2
        for j = 0; j < n; j = j + 1 {
          x[j] = x[j] - scale * poly.a.at(i, j)
        }
      }
    }
    if worst <= tol {
      let _ = active_set_mask(rf, poly, x, tol * 10.0 + 1.0e-6)
      rf.r5_dst = vec_norm2(x)
      return Ok(x)
    }
  }
  Err("多面體投影未收斂或可行域為空集 (Infeasible)")
}

///|
/// G23: objmin — 投影梯度下降 (PGD) 求解 min_{Ax <= b} 0.5 x^T Q x + c^T x
pub fn polytope_pgd_min(
  rf : RegFile16,
  poly : Polytope,
  q : Mat,
  c : Array[Double],
  x0 : Array[Double],
  step_size : Double,
  iters : Int32,
) -> Result[(Array[Double], Double), String] {
  if q.rows != q.cols || q.cols != c.length() || x0.length() != c.length() {
    return Err("二次目標維度不匹配")
  }
  let mut x = match polytope_project(rf, poly, x0, 200, 1.0e-9) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  for _k = 0; _k < iters; _k = _k + 1 {
    let qx = match mat_vec_mul(q, x) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let cand = Array::make(x.length(), 0.0)
    for i = 0; i < x.length(); i = i + 1 {
      let grad_i = qx[i] + c[i]
      cand[i] = x[i] - step_size * grad_i
    }
    x = match polytope_project(rf, poly, cand, 200, 1.0e-9) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
  }
  let qx = match mat_vec_mul(q, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let xqx = match vec_dot(x, qx) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cx = match vec_dot(c, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let obj = 0.5 * xqx + cx
  rf.r0_acc = obj
  Ok((x, obj))
}

///|
#derive(Eq, Debug)
pub(all) struct KktReport {
  primal_ok : Bool
  dual_ok : Bool
  comp_slack_ok : Bool
  stationarity_ok : Bool
  stationarity_norm : Double
  all_satisfied : Bool
}

///|
/// G24: kkt — 完整檢驗 KKT 四大一階最優性條件：
/// (1) Ax <= b, (2) lambda >= 0, (3) lambda_i * (a_i^T x - b_i) == 0, (4) grad_f + A^T lambda == 0
pub fn kkt_verify(
  rf : RegFile16,
  poly : Polytope,
  grad_f : Array[Double],
  x : Array[Double],
  lambda : Array[Double],
  tol : Double,
) -> Result[KktReport, String] {
  if lambda.length() != poly.a.rows || grad_f.length() != poly.a.cols {
    return Err("KKT 檢驗維度不匹配")
  }
  let ax = match mat_vec_mul(poly.a, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut primal_ok = true
  let mut dual_ok = true
  let mut comp_slack_ok = true
  for i = 0; i < poly.a.rows; i = i + 1 {
    let g_i = ax[i] - poly.b[i]
    if g_i > tol {
      primal_ok = false
    }
    if lambda[i] < -tol {
      dual_ok = false
    }
    if (lambda[i] * g_i).abs() > tol {
      comp_slack_ok = false
    }
  }
  let at = mat_transpose(poly.a)
  let at_lam = match mat_vec_mul(at, lambda) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let resid = match vec_add(grad_f, at_lam) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let stat_norm = vec_norm2(resid)
  let stationarity_ok = stat_norm <= tol
  let all_satisfied = primal_ok && dual_ok && comp_slack_ok && stationarity_ok
  rf.r0_acc = stat_norm
  Ok({
    primal_ok,
    dual_ok,
    comp_slack_ok,
    stationarity_ok,
    stationarity_norm: stat_norm,
    all_satisfied,
  })
}

///|
/// G25: active_set — 計算 64-bit 活躍約束位元遮罩 (|a_i^T x - b_i| <= tol)
pub fn active_set_mask(
  rf : RegFile16,
  poly : Polytope,
  x : Array[Double],
  tol : Double,
) -> Result[UInt64, String] {
  if poly.a.rows > 64 {
    return Err("64-bit 活躍集遮罩最多支援 64 條線性約束")
  }
  let ax = match mat_vec_mul(poly.a, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut mask : UInt64 = 0UL
  for i = 0; i < poly.a.rows; i = i + 1 {
    if (ax[i] - poly.b[i]).abs() <= tol {
      mask = mask | (1UL << i)
    }
  }
  rf.r9_opt = mask
  Ok(mask)
}
