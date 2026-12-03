///|
/// 領域 03 (條件熵 G11-G15) 與 領域 06 (互資訊 G26-G30)
#derive(Eq, Debug)
pub(all) struct Dist {
  probs : Array[Double]
}

///|
#derive(Eq, Debug)
pub(all) struct JointDist {
  nx : Int32
  ny : Int32
  // row-major: p(x, y) = probs[x * ny + y]
  probs : Array[Double]
}

///|
#derive(Eq, Debug)
pub(all) struct JointDist3D {
  nx : Int32
  ny : Int32
  nz : Int32
  // p(x, y, z) = probs[(z * nx + x) * ny + y]
  probs : Array[Double]
}

///|
/// G11: dist — 驗證非負並正規化為離散機率單純形
pub fn dist_new(
  rf : RegFile16,
  weights : Array[Double],
) -> Result[Dist, String] {
  if weights.length() == 0 {
    return Err("機率分佈不可為空")
  }
  let mut sum = 0.0
  for w in weights {
    if w < 0.0 {
      return Err("機率權重不可為負數")
    }
    sum = sum + w
  }
  if sum <= 0.0 {
    return Err("機率分佈總和必須大於 0")
  }
  let probs = Array::make(weights.length(), 0.0)
  for i = 0; i < weights.length(); i = i + 1 {
    probs[i] = weights[i] / sum
  }
  rf.r4_src = sum
  Ok({ probs, })
}

///|
pub fn shannon_entropy(d : Dist) -> Double {
  let mut h = 0.0
  for p in d.probs {
    if p > 0.0 {
      h = h - p * @math.log2(p)
    }
  }
  h
}

///|
/// G13: jdist — 構造並正規化二維聯合機率分佈 P(X, Y)
pub fn joint_dist_new(
  rf : RegFile16,
  nx : Int32,
  ny : Int32,
  weights : Array[Double],
) -> Result[JointDist, String] {
  if nx <= 0 || ny <= 0 || weights.length() != nx * ny {
    return Err("聯合分佈維度與元素數量不符")
  }
  let mut sum = 0.0
  for w in weights {
    if w < 0.0 {
      return Err("聯合分佈權重不可為負數")
    }
    sum = sum + w
  }
  if sum <= 0.0 {
    return Err("聯合分佈總和必須大於 0")
  }
  let probs = Array::make(nx * ny, 0.0)
  for i = 0; i < weights.length(); i = i + 1 {
    probs[i] = weights[i] / sum
  }
  rf.r3_ent = sum
  Ok({ nx, ny, probs, })
}

///|
pub fn joint_marginal_x(j : JointDist) -> Dist {
  let px = Array::make(j.nx, 0.0)
  for x = 0; x < j.nx; x = x + 1 {
    let mut s = 0.0
    for y = 0; y < j.ny; y = y + 1 {
      s = s + j.probs[x * j.ny + y]
    }
    px[x] = s
  }
  { probs: px, }
}

///|
pub fn joint_marginal_y(j : JointDist) -> Dist {
  let py = Array::make(j.ny, 0.0)
  for y = 0; y < j.ny; y = y + 1 {
    let mut s = 0.0
    for x = 0; x < j.nx; x = x + 1 {
      s = s + j.probs[x * j.ny + y]
    }
    py[y] = s
  }
  { probs: py, }
}

///|
pub fn joint_entropy(j : JointDist) -> Double {
  let mut h = 0.0
  for p in j.probs {
    if p > 0.0 {
      h = h - p * @math.log2(p)
    }
  }
  h
}

///|
/// G12: cent — 精確計算條件熵 H(Y|X) = -sum_{x,y} p(x,y) log2(p(x,y) / p(x))
pub fn cond_entropy(rf : RegFile16, j : JointDist) -> Double {
  let px = joint_marginal_x(j).probs
  let mut h = 0.0
  for x = 0; x < j.nx; x = x + 1 {
    if px[x] > 0.0 {
      for y = 0; y < j.ny; y = y + 1 {
        let pxy = j.probs[x * j.ny + y]
        if pxy > 0.0 {
          h = h - pxy * @math.log2(pxy / px[x])
        }
      }
    }
  }
  rf.r3_ent = h
  h
}

///|
/// G14: kl_div — 精確計算 KL 散度 D_KL(P || Q)，若 P 有正支撐處 Q=0 則回傳無窮大錯誤
pub fn kl_divergence(
  rf : RegFile16,
  p : Dist,
  q : Dist,
) -> Result[Double, String] {
  if p.probs.length() != q.probs.length() {
    return Err("KL 散度兩個分佈維度不匹配")
  }
  let mut acc = 0.0
  for i = 0; i < p.probs.length(); i = i + 1 {
    let pi = p.probs[i]
    let qi = q.probs[i]
    if pi > 0.0 {
      if qi <= 0.0 {
        return Err(
          "KL 散度支撐集違規: 存在 p_i > 0 但 q_i = 0 (D_KL = +inf)",
        )
      }
      acc = acc + pi * @math.log2(pi / qi)
    }
  }
  rf.r3_ent = acc
  Ok(acc)
}

///|
/// G15: chain_h — 驗證熵鏈式法則 H(X,Y) = H(X) + H(Y|X)，回傳 (H_XY, H_X, H_Y_given_X, residual)
pub fn entropy_chain_verify(
  rf : RegFile16,
  j : JointDist,
) -> (Double, Double, Double, Double) {
  let h_xy = joint_entropy(j)
  let h_x = shannon_entropy(joint_marginal_x(j))
  let h_y_x = cond_entropy(rf, j)
  let residual = (h_xy - (h_x + h_y_x)).abs()
  rf.r0_acc = residual
  (h_xy, h_x, h_y_x, residual)
}

///|
/// G26: mi — 精確計算互資訊 I(X; Y) = sum p(x,y) log2(p(x,y) / (p(x)p(y)))
pub fn mutual_info(rf : RegFile16, j : JointDist) -> Double {
  let px = joint_marginal_x(j).probs
  let py = joint_marginal_y(j).probs
  let mut mi = 0.0
  for x = 0; x < j.nx; x = x + 1 {
    for y = 0; y < j.ny; y = y + 1 {
      let pxy = j.probs[x * j.ny + y]
      if pxy > 0.0 && px[x] > 0.0 && py[y] > 0.0 {
        mi = mi + pxy * @math.log2(pxy / (px[x] * py[y]))
      }
    }
  }
  let clamped = if mi < 0.0 && mi > -1.0e-12 { 0.0 } else { mi }
  rf.r3_ent = clamped
  clamped
}

///|
pub fn joint_dist_3d_new(
  nx : Int32,
  ny : Int32,
  nz : Int32,
  weights : Array[Double],
) -> Result[JointDist3D, String] {
  if nx <= 0 || ny <= 0 || nz <= 0 || weights.length() != nx * ny * nz {
    return Err("3D 聯合分佈維度與元素數量不符")
  }
  let mut sum = 0.0
  for w in weights {
    if w < 0.0 {
      return Err("3D 聯合分佈權重不可為負數")
    }
    sum = sum + w
  }
  if sum <= 0.0 {
    return Err("3D 聯合分佈總和必須大於 0")
  }
  let probs = Array::make(weights.length(), 0.0)
  for i = 0; i < weights.length(); i = i + 1 {
    probs[i] = weights[i] / sum
  }
  Ok({ nx, ny, nz, probs, })
}

///|
/// G27: cmi — 精確計算條件互資訊 I(X; Y | Z) = sum_z p(z) I(X; Y | Z = z)
pub fn cond_mutual_info(rf : RegFile16, j3 : JointDist3D) -> Double {
  let mut cmi = 0.0
  for z = 0; z < j3.nz; z = z + 1 {
    let slice = Array::make(j3.nx * j3.ny, 0.0)
    let mut pz = 0.0
    for x = 0; x < j3.nx; x = x + 1 {
      for y = 0; y < j3.ny; y = y + 1 {
        let p = j3.probs[(z * j3.nx + x) * j3.ny + y]
        slice[x * j3.ny + y] = p
        pz = pz + p
      }
    }
    if pz > 0.0 {
      for i = 0; i < slice.length(); i = i + 1 {
        slice[i] = slice[i] / pz
      }
      let j_cond : JointDist = { nx: j3.nx, ny: j3.ny, probs: slice, }
      cmi = cmi + pz * mutual_info(rf, j_cond)
    }
  }
  rf.r3_ent = cmi
  cmi
}

///|
/// G28: dpi — 資料處理不等式認證 I(X; Z) <= I(X; Y) + tol
pub fn dpi_verify(
  rf : RegFile16,
  i_xy : Double,
  i_xz : Double,
  tol : Double,
) -> Result[Double, String] {
  let margin = i_xy - i_xz
  rf.r0_acc = margin
  if i_xz <= i_xy + tol {
    Ok(margin)
  } else {
    Err(
      "違反資料處理不等式 (DPI): I(X;Z)=" +
      i_xz.to_string() +
      " > I(X;Y)=" +
      i_xy.to_string(),
    )
  }
}

///|
/// G29: ib_opt — 資訊瓶頸拉格朗日泛函 L_IB = I(X; T) - beta * I(T; Y)
pub fn ib_lagrangian(
  rf : RegFile16,
  j_xt : JointDist,
  j_ty : JointDist,
  beta : Double,
) -> Result[Double, String] {
  if beta < 0.0 {
    return Err("資訊瓶頸權重 beta 不可為負數")
  }
  let i_xt = mutual_info(rf, j_xt)
  let i_ty = mutual_info(rf, j_ty)
  let obj = i_xt - beta * i_ty
  rf.r0_acc = obj
  Ok(obj)
}

///|
/// G30: mine_est — 透過 2D 等寬分箱直方圖從連續樣本估計經驗互資訊 I_hat(X; Y)
pub fn mi_hist_estimate(
  rf : RegFile16,
  xs : Array[Double],
  ys : Array[Double],
  bins : Int32,
) -> Result[Double, String] {
  if xs.length() == 0 || xs.length() != ys.length() {
    return Err("樣本序列不可為空且長度必須相等")
  }
  if bins < 2 {
    return Err("直方圖分箱數至少需 >= 2")
  }
  let mut xmin = xs[0]
  let mut xmax = xs[0]
  let mut ymin = ys[0]
  let mut ymax = ys[0]
  for i = 1; i < xs.length(); i = i + 1 {
    if xs[i] < xmin {
      xmin = xs[i]
    }
    if xs[i] > xmax {
      xmax = xs[i]
    }
    if ys[i] < ymin {
      ymin = ys[i]
    }
    if ys[i] > ymax {
      ymax = ys[i]
    }
  }
  let xspan = if xmax == xmin { 1.0 } else { xmax - xmin }
  let yspan = if ymax == ymin { 1.0 } else { ymax - ymin }
  let counts = Array::make(bins * bins, 0.0)
  for i = 0; i < xs.length(); i = i + 1 {
    let mut bx = ((xs[i] - xmin) / xspan * bins.to_double()).to_int()
    let mut by = ((ys[i] - ymin) / yspan * bins.to_double()).to_int()
    if bx >= bins {
      bx = bins - 1
    }
    if bx < 0 {
      bx = 0
    }
    if by >= bins {
      by = bins - 1
    }
    if by < 0 {
      by = 0
    }
    counts[bx * bins + by] = counts[bx * bins + by] + 1.0
  }
  match joint_dist_new(rf, bins, bins, counts) {
    Ok(jd) => {
      let est = mutual_info(rf, jd)
      rf.r4_src = est
      Ok(est)
    }
    Err(e) => Err(e)
  }
}
