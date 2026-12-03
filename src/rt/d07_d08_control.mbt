///|
/// 領域 07 (李雅普諾夫函數 G31-G35) 與 領域 08 (CBF 控制屏障函數 G36-G40)

///|
/// G31: lyap — 計算二次型李雅普諾夫能量 V(x) = x^T P x
pub fn lyap_quad(
  rf : RegFile16,
  p : Mat,
  x : Array[Double],
) -> Result[Double, String] {
  if p.rows != p.cols || p.cols != x.length() {
    return Err("李雅普諾夫矩陣 P 與狀態 x 維度不匹配")
  }
  let px = match mat_vec_mul(p, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match vec_dot(x, px) {
    Ok(v) => {
      rf.r10_lyap = v
      Ok(v)
    }
    Err(e) => Err(e)
  }
}

///|
/// G32: ldot — 計算沿軌跡李導數 Vdot(x) = grad(V(x)) * f(x) = ((P + P^T) x)^T f(x)
pub fn lyap_dot_quad(
  rf : RegFile16,
  p : Mat,
  x : Array[Double],
  fx : Array[Double],
) -> Result[Double, String] {
  if p.rows != p.cols || p.cols != x.length() || fx.length() != x.length() {
    return Err("李導數計算維度不匹配")
  }
  let pt = mat_transpose(p)
  let p_sym = match mat_add(p, pt) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let grad = match mat_vec_mul(p_sym, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match vec_dot(grad, fx) {
    Ok(vdot) => {
      rf.r10_lyap = vdot
      Ok(vdot)
    }
    Err(e) => Err(e)
  }
}

///|
/// G33: posdef — 真實 Cholesky 分解 P = L L^T 認證矩陣對稱正定性
/// 對稱且正定回傳 Ok(L)；非對稱、半正定或不定矩陣回傳 Err
pub fn lyap_posdef_cholesky(rf : RegFile16, p : Mat) -> Result[Mat, String] {
  if p.rows != p.cols {
    return Err("非方陣不可能為正定矩陣")
  }
  let n = p.rows
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if (p.at(i, j) - p.at(j, i)).abs() > 1.0e-10 {
        return Err("矩陣 P 不對稱，拒絕正定性認證")
      }
    }
  }
  let l = Mat::zeros(n, n)
  let mut min_diag = 1.0e30
  for i = 0; i < n; i = i + 1 {
    for j = 0; j <= i; j = j + 1 {
      let mut sum = 0.0
      for k = 0; k < j; k = k + 1 {
        sum = sum + l.at(i, k) * l.at(j, k)
      }
      if i == j {
        let diag = p.at(i, i) - sum
        if diag <= 1.0e-12 {
          return Err(
            "矩陣非嚴格正定: 第 " +
            i.to_string() +
            " 主元 <= 0 (" +
            diag.to_string() +
            ")",
          )
        }
        let sq = diag.sqrt()
        l.set(i, j, sq)
        if sq < min_diag {
          min_diag = sq
        }
      } else {
        l.set(i, j, (p.at(i, j) - sum) / l.at(j, j))
      }
    }
  }
  rf.r10_lyap = min_diag
  Ok(l)
}

///|
/// G34: decay — 指數衰減認證 Vdot(x) <= -lambda * V(x) + tol
pub fn lyap_decay_verify(
  rf : RegFile16,
  v : Double,
  vdot : Double,
  lambda : Double,
  tol : Double,
) -> Result[Double, String] {
  if lambda <= 0.0 {
    return Err("指數衰減率 lambda 必須嚴格大於 0")
  }
  let margin = -lambda * v - vdot
  rf.r10_lyap = margin
  rf.r0_acc = margin
  if vdot <= -lambda * v + tol {
    Ok(margin)
  } else {
    Err(
      "違反李雅普諾夫指數衰減: Vdot=" +
      vdot.to_string() +
      " > -lambda*V=" +
      (-lambda * v).to_string(),
    )
  }
}

///|
/// G35: roa — 吸引域次水平集認證 { x | V(x) <= c }
pub fn lyap_in_roa(
  rf : RegFile16,
  p : Mat,
  x : Array[Double],
  level_c : Double,
) -> Result[Bool, String] {
  if level_c < 0.0 {
    return Err("吸引域等位面閾值 c 不可為負數")
  }
  match lyap_quad(rf, p, x) {
    Ok(v) => {
      rf.r13_reach = level_c - v
      Ok(v <= level_c)
    }
    Err(e) => Err(e)
  }
}

///|
/// G36: cbf — 球形安全集控制屏障函數 h(x) = R^2 - ||x - center||^2
pub fn cbf_eval_ball(
  rf : RegFile16,
  x : Array[Double],
  center : Array[Double],
  radius : Double,
) -> Result[(Double, Array[Double]), String] {
  if radius <= 0.0 {
    return Err("安全球半徑必須大於 0")
  }
  let diff = match vec_sub(x, center) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let d2 = match vec_dot(diff, diff) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let h = radius * radius - d2
  let grad = Array::make(diff.length(), 0.0)
  for i = 0; i < diff.length(); i = i + 1 {
    grad[i] = -2.0 * diff[i]
  }
  rf.r11_cbf = h
  Ok((h, grad))
}

///|
/// G37: lie_f — 漂移項李導數 L_f h(x) = grad(h)^T * f(x)
pub fn cbf_lie_f(
  rf : RegFile16,
  grad_h : Array[Double],
  fx : Array[Double],
) -> Result[Double, String] {
  match vec_dot(grad_h, fx) {
    Ok(lf) => {
      rf.r11_cbf = lf
      Ok(lf)
    }
    Err(e) => Err(e)
  }
}

///|
/// G38: lie_g — 控制輸入項李導數行向量 L_g h(x) = grad(h)^T * G(x)
pub fn cbf_lie_g(
  rf : RegFile16,
  grad_h : Array[Double],
  gx : Mat,
) -> Result[Array[Double], String] {
  if gx.rows != grad_h.length() {
    return Err("L_g h 維度不匹配: grad(h) 長度必須等於 G(x) 列數")
  }
  let gt = mat_transpose(gx)
  match mat_vec_mul(gt, grad_h) {
    Ok(lg) => {
      rf.r11_cbf = vec_norm2(lg)
      Ok(lg)
    }
    Err(e) => Err(e)
  }
}

///|
/// G39: class_k — 擴展 Class-K_inf 嚴格遞增奇函數 alpha(h) = k1 * h + k3 * h^3 (k1 > 0, k3 >= 0)
pub fn cbf_class_k(
  rf : RegFile16,
  k1 : Double,
  k3 : Double,
  h : Double,
) -> Result[Double, String] {
  if k1 <= 0.0 || k3 < 0.0 {
    return Err("擴展 Class-K 係數必須滿足 k1 > 0 且 k3 >= 0")
  }
  let ah = k1 * h + k3 * h * h * h
  rf.r11_cbf = ah
  Ok(ah)
}

///|
/// G40: cbf_qp — 多維控制輸入即時 CBF-QP 安全濾波閉式投影：
/// min 0.5 ||u - u_nom||^2  s.t.  L_f h + L_g h * u + alpha(h) >= 0
pub fn cbf_qp_project(
  rf : RegFile16,
  u_nom : Array[Double],
  lf_h : Double,
  lg_h : Array[Double],
  alpha_h : Double,
) -> Result[Array[Double], String] {
  if u_nom.length() != lg_h.length() {
    return Err("CBF-QP 控制輸入 u_nom 與 L_g h 維度不匹配")
  }
  let lg_u = match vec_dot(lg_h, u_nom) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let psi = lf_h + lg_u + alpha_h
  rf.r11_cbf = psi
  if psi >= 0.0 {
    rf.r0_acc = vec_norm2(u_nom)
    return Ok(u_nom.copy())
  }
  let lg_norm2 = match vec_dot(lg_h, lg_h) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if lg_norm2 <= 1.0e-12 {
    return Err(
      "CBF-QP 不可行: 控制權威 ||L_g h||^2 == 0 且安全條件已違反 (psi=" +
      psi.to_string() +
      ")",
    )
  }
  let scale = -psi / lg_norm2
  let u_safe = Array::make(u_nom.length(), 0.0)
  for i = 0; i < u_nom.length(); i = i + 1 {
    u_safe[i] = u_nom[i] + scale * lg_h[i]
  }
  rf.r11_cbf = 0.0
  rf.r0_acc = vec_norm2(u_safe)
  Ok(u_safe)
}
