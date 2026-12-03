///|
/// 領域 15：覆蓋率與選擇性風險 (G71-G75)

///|
fn sort_doubles(arr : Array[Double]) -> Array[Double] {
  let out = arr.copy()
  let n = out.length()
  // 插入排序（對校準序列穩定無額外配置風險）
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && out[j] > key {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
/// G71: conformal — Split Conformal Prediction 有限樣本分位數校準
/// q_hat = sorted_scores[ceil((n + 1) * (1 - alpha)) - 1]
/// 若 ceil((n + 1) * (1 - alpha)) > n，有限樣本覆蓋保證需退化為無窮大區間（回傳 Err）
pub fn conformal_quantile(
  rf : RegFile16,
  cal_scores : Array[Double],
  alpha : Double,
) -> Result[Double, String] {
  let n = cal_scores.length()
  if n == 0 {
    return Err("校準非一致性分數集不可為空")
  }
  if alpha <= 0.0 || alpha >= 1.0 {
    return Err("顯著水準 alpha 必須嚴格位於 (0, 1)")
  }
  let rank = @math.ceil((n + 1).to_double() * (1.0 - alpha)).to_int()
  if rank > n {
    return Err(
      "樣本數過少無法保證 finite-sample 覆蓋率: rank=" +
      rank.to_string() +
      " > n=" +
      n.to_string(),
    )
  }
  let sorted = sort_doubles(cal_scores)
  let q = sorted[rank - 1]
  rf.r14_risk = q
  Ok(q)
}

///|
/// G72: coverage — 計算測試集上滿足 nonconformity_score <= q_hat 之經驗覆蓋率
pub fn empirical_coverage(
  rf : RegFile16,
  test_scores : Array[Double],
  q_hat : Double,
) -> Result[Double, String] {
  if test_scores.length() == 0 {
    return Err("測試分數陣列不可為空")
  }
  let mut covered = 0
  for s in test_scores {
    if s <= q_hat {
      covered = covered + 1
    }
  }
  let cov = covered.to_double() / test_scores.length().to_double()
  rf.r14_risk = cov
  Ok(cov)
}

///|
#derive(Eq, Debug)
pub(all) enum AbstainDecision {
  Accepted(Double)
  Abstained(Double)
}

///|
/// G73: abstain — 選擇性棄權閘門：信心度 conf >= tau 時接受預測，否則棄權
pub fn selective_abstain(
  rf : RegFile16,
  pred : Double,
  conf : Double,
  tau : Double,
) -> AbstainDecision {
  if conf >= tau {
    rf.r14_risk = conf
    rf.r1_trit = trit_encode(T)
    Accepted(pred)
  } else {
    rf.r14_risk = conf - tau
    rf.r1_trit = trit_encode(U)
    Abstained(conf)
  }
}

///|
/// G74: sel_risk — 精確計算選擇性風險 R(f,g) = sum(loss_i * g_i) / sum(g_i) 與覆蓋率 cov = sum(g_i) / n
pub fn selective_risk(
  rf : RegFile16,
  losses : Array[Double],
  accepted_gates : Array[Bool],
) -> Result[(Double, Double), String] {
  let n = losses.length()
  if n == 0 || n != accepted_gates.length() {
    return Err("損失陣列與選擇閘門長度不匹配或為空")
  }
  let mut sum_loss = 0.0
  let mut acc_count = 0
  for i = 0; i < n; i = i + 1 {
    if losses[i] < 0.0 {
      return Err("損失值不可為負數")
    }
    if accepted_gates[i] {
      sum_loss = sum_loss + losses[i]
      acc_count = acc_count + 1
    }
  }
  if acc_count == 0 {
    return Err("覆蓋率為 0（全數棄權），選擇性風險無定義")
  }
  let cov = acc_count.to_double() / n.to_double()
  let risk = sum_loss / acc_count.to_double()
  rf.r14_risk = risk
  rf.r0_acc = cov
  Ok((risk, cov))
}

///|
/// G75: rcps — 風險控制預測集 (RCPS) Hoeffding 上置信界驗證：
/// R_ucb = R_hat + sqrt(ln(1 / delta) / (2n))，驗證 R_ucb <= alpha
pub fn rcps_hoeffding_ucb(
  rf : RegFile16,
  bounded_losses : Array[Double],
  alpha : Double,
  delta : Double,
) -> Result[(Double, Bool), String] {
  let n = bounded_losses.length()
  if n == 0 {
    return Err("RCPS 校準損失陣列不可為空")
  }
  if alpha <= 0.0 || alpha >= 1.0 || delta <= 0.0 || delta >= 1.0 {
    return Err("RCPS 參數 alpha 與 delta 必須嚴格位於 (0, 1)")
  }
  let mut sum = 0.0
  for l in bounded_losses {
    if l < 0.0 || l > 1.0 {
      return Err("Hoeffding 界限要求單樣本損失必須位於 [0, 1]")
    }
    sum = sum + l
  }
  let r_hat = sum / n.to_double()
  let radius = (@math.ln(1.0 / delta) / (2.0 * n.to_double())).sqrt()
  let ucb = r_hat + radius
  rf.r14_risk = ucb
  Ok((ucb, ucb <= alpha))
}
