///|
/// 領域 10：時態邏輯 STL / MTL (G46-G50)
/// 遵循 Donzé & Maler (2010) 訊號時態邏輯量化魯棒度語義：
/// rho > 0 表示滿足，rho < 0 表示違反，|rho| 為距違反邊界之魯棒裕度
#derive(Eq, Debug)
pub(all) enum StlFormula {
  GeThreshold(Double) // x[t] >= threshold => rho = x[t] - threshold
  LeThreshold(Double) // x[t] <= threshold => rho = threshold - x[t]
  Not(StlFormula)
  And(StlFormula, StlFormula)
  Or(StlFormula, StlFormula)
  Always(Int32, Int32, StlFormula)
  Eventually(Int32, Int32, StlFormula)
  Until(Int32, Int32, StlFormula, StlFormula)
  Next(Int32, StlFormula)
}

///|
fn dmin(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn dmax(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// G46: always — 有界全域算子 G[a, b]：min_{k in [t+a, t+b]} sig[k]
pub fn stl_always(
  rf : RegFile16,
  sig : Array[Double],
  t : Int32,
  a : Int32,
  b : Int32,
) -> Result[Double, String] {
  if a < 0 || b < a || t < 0 || t + b >= sig.length() {
    return Err("STL always[a,b] 時間窗口越界或區間無效")
  }
  let mut m = sig[t + a]
  for k = t + a + 1; k <= t + b; k = k + 1 {
    if sig[k] < m {
      m = sig[k]
    }
  }
  rf.r2_cnt = b - a + 1
  rf.r0_acc = m
  Ok(m)
}

///|
/// G47: eventually — 有界最終算子 F[a, b]：max_{k in [t+a, t+b]} sig[k]
pub fn stl_eventually(
  rf : RegFile16,
  sig : Array[Double],
  t : Int32,
  a : Int32,
  b : Int32,
) -> Result[Double, String] {
  if a < 0 || b < a || t < 0 || t + b >= sig.length() {
    return Err("STL eventually[a,b] 時間窗口越界或區間無效")
  }
  let mut m = sig[t + a]
  for k = t + a + 1; k <= t + b; k = k + 1 {
    if sig[k] > m {
      m = sig[k]
    }
  }
  rf.r2_cnt = b - a + 1
  rf.r0_acc = m
  Ok(m)
}

///|
/// G48: until — 有界直到算子 phi1 U[a, b] phi2：
/// max_{t' in [t+a, t+b]} min(phi2[t'], min_{t'' in [t, t']} phi1[t''])
pub fn stl_until(
  rf : RegFile16,
  phi1 : Array[Double],
  phi2 : Array[Double],
  t : Int32,
  a : Int32,
  b : Int32,
) -> Result[Double, String] {
  if phi1.length() != phi2.length() {
    return Err("STL until 兩個訊號軌跡長度不匹配")
  }
  if a < 0 || b < a || t < 0 || t + b >= phi1.length() {
    return Err("STL until[a,b] 時間窗口越界或區間無效")
  }
  let mut best = -1.0e30
  for tp = t + a; tp <= t + b; tp = tp + 1 {
    let mut prefix_min = phi1[t]
    for tpp = t + 1; tpp <= tp; tpp = tpp + 1 {
      prefix_min = dmin(prefix_min, phi1[tpp])
    }
    let cand = dmin(phi2[tp], prefix_min)
    best = dmax(best, cand)
  }
  rf.r2_cnt = b - a + 1
  rf.r0_acc = best
  Ok(best)
}

///|
/// G49: next_t — 步移算子 X^k
pub fn stl_next(
  rf : RegFile16,
  sig : Array[Double],
  t : Int32,
  k : Int32,
) -> Result[Double, String] {
  if k < 0 || t < 0 || t + k >= sig.length() {
    return Err("STL next_t(k) 時間索引越界")
  }
  let v = sig[t + k]
  rf.r2_cnt = t + k
  rf.r0_acc = v
  Ok(v)
}

///|
/// G50: stl_rob — 完整遞迴 STL 公式量化魯棒度求值 rho(formula, sig, t)
pub fn stl_eval_formula(
  rf : RegFile16,
  formula : StlFormula,
  sig : Array[Double],
  t : Int32,
) -> Result[Double, String] {
  if t < 0 || t >= sig.length() {
    return Err("STL 求值時間索引越界")
  }
  let res = match formula {
    GeThreshold(th) => Ok(sig[t] - th)
    LeThreshold(th) => Ok(th - sig[t])
    Not(inner) =>
      match stl_eval_formula(rf, inner, sig, t) {
        Ok(v) => Ok(-v)
        Err(e) => Err(e)
      }
    And(p1, p2) =>
      match
        (stl_eval_formula(rf, p1, sig, t), stl_eval_formula(rf, p2, sig, t)) {
        (Ok(v1), Ok(v2)) => Ok(dmin(v1, v2))
        (Err(e), _) | (_, Err(e)) => Err(e)
      }
    Or(p1, p2) =>
      match
        (stl_eval_formula(rf, p1, sig, t), stl_eval_formula(rf, p2, sig, t)) {
        (Ok(v1), Ok(v2)) => Ok(dmax(v1, v2))
        (Err(e), _) | (_, Err(e)) => Err(e)
      }
    Next(k, inner) =>
      if k < 0 || t + k >= sig.length() {
        Err("STL Next 時間索引越界")
      } else {
        stl_eval_formula(rf, inner, sig, t + k)
      }
    Always(a, b, inner) => {
      if a < 0 || b < a || t + b >= sig.length() {
        return Err("STL Always 窗口越界")
      }
      let mut m = 1.0e30
      for k = t + a; k <= t + b; k = k + 1 {
        match stl_eval_formula(rf, inner, sig, k) {
          Ok(v) => m = dmin(m, v)
          Err(e) => return Err(e)
        }
      }
      Ok(m)
    }
    Eventually(a, b, inner) => {
      if a < 0 || b < a || t + b >= sig.length() {
        return Err("STL Eventually 窗口越界")
      }
      let mut m = -1.0e30
      for k = t + a; k <= t + b; k = k + 1 {
        match stl_eval_formula(rf, inner, sig, k) {
          Ok(v) => m = dmax(m, v)
          Err(e) => return Err(e)
        }
      }
      Ok(m)
    }
    Until(a, b, p1, p2) => {
      if a < 0 || b < a || t + b >= sig.length() {
        return Err("STL Until 窗口越界")
      }
      let mut best = -1.0e30
      for tp = t + a; tp <= t + b; tp = tp + 1 {
        let mut p1_min = 1.0e30
        for tpp = t; tpp <= tp; tpp = tpp + 1 {
          match stl_eval_formula(rf, p1, sig, tpp) {
            Ok(v) => p1_min = dmin(p1_min, v)
            Err(e) => return Err(e)
          }
        }
        match stl_eval_formula(rf, p2, sig, tp) {
          Ok(v2) => best = dmax(best, dmin(v2, p1_min))
          Err(e) => return Err(e)
        }
      }
      Ok(best)
    }
  }
  match res {
    Ok(v) => {
      rf.r0_acc = v
      Ok(v)
    }
    Err(e) => Err(e)
  }
}
