///|
/// 領域 04：不可判定邊界 (G16-G20)
#derive(Eq, Debug)
pub(all) struct FuelBox {
  mut remaining : Int32
  max_budget : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum SemiOutcome {
  ProvenTrue(Int32) // 在第 k 步證實
  RefutedFalse(Int32) // 在第 k 步反證
  UnknownExhausted(Int32) // 燃料耗盡仍未判定
}

///|
/// G16: fuel — 初始化有界燃料計數器（同步寫入 R8 @bnd）
pub fn fuel_new(rf : RegFile16, budget : Int32) -> Result[FuelBox, String] {
  if budget < 0 {
    return Err("燃料預算不可為負數")
  }
  rf.r8_bnd = budget
  Ok({ remaining: budget, max_budget: budget, })
}

///|
pub fn fuel_consume(rf : RegFile16, box : FuelBox, cost : Int32) -> Bool {
  if cost < 0 || box.remaining < cost {
    box.remaining = 0
    rf.r8_bnd = 0
    false
  } else {
    box.remaining = box.remaining - cost
    rf.r8_bnd = box.remaining
    true
  }
}

///|
/// G17: semi — 在有界燃料內反覆呼叫單步半判定器 step(k) -> Trit
/// T 立即證實，F 立即反證，燃料耗盡則誠實回傳 UnknownExhausted
pub fn semi_decide(
  rf : RegFile16,
  box : FuelBox,
  step : (Int32) -> Trit,
) -> SemiOutcome {
  let mut k = 0
  while fuel_consume(rf, box, 1) {
    let verdict = step(k)
    rf.r1_trit = trit_encode(verdict)
    match verdict {
      T => return ProvenTrue(k)
      F => return RefutedFalse(k)
      U | B => k = k + 1
    }
  }
  rf.r1_trit = trit_encode(U)
  UnknownExhausted(k)
}

///|
/// G18: oracle — 受預算約束之預言機查詢邊界（預算不足時拒絕呼叫）
pub fn oracle_query(
  rf : RegFile16,
  box : FuelBox,
  query_cost : Int32,
  oracle_fn : () -> Trit,
) -> Result[Trit, String] {
  if !fuel_consume(rf, box, query_cost) {
    return Err("預言機查詢被不可判定邊界拒絕: 燃料耗盡")
  }
  let res = oracle_fn()
  rf.r1_trit = trit_encode(res)
  Ok(res)
}

///|
#derive(Eq, Debug)
pub(all) struct RiceApproxResult {
  sound_overapprox : Bool // 過近似是否斷言安全（真則必安全，假則可能誤報但絕不漏報）
  downgraded_from_undecidable : Bool
  note : String
}

///|
/// G19: rice_cut — 將不可判定語義屬性顯式降級為健全過近似判定器
pub fn rice_overapprox(
  rf : RegFile16,
  exact_decidable : Bool,
  sound_approx_holds : Bool,
) -> RiceApproxResult {
  if exact_decidable {
    rf.r8_bnd = if sound_approx_holds { 1 } else { 0 }
    {
      sound_overapprox: sound_approx_holds,
      downgraded_from_undecidable: false,
      note: "exact_decidable",
    }
  } else {
    // 不可判定語義屬性強制降級為健全過近似：僅當過近似成立時保證安全
    rf.r8_bnd = if sound_approx_holds { 1 } else { -1 }
    {
      sound_overapprox: sound_approx_holds,
      downgraded_from_undecidable: true,
      note: "rice_cut: downgraded to sound over-approximation",
    }
  }
}

///|
/// G20: timeout_bound — 確定性步數/週期上界截斷檢查
pub fn timeout_check(
  rf : RegFile16,
  elapsed_steps : Int32,
  max_steps : Int32,
) -> Result[Int32, String] {
  if max_steps <= 0 {
    return Err("最大步數上界必須大於 0")
  }
  let left = max_steps - elapsed_steps
  rf.r8_bnd = left
  if elapsed_steps > max_steps {
    Err(
      "觸發確定性時間/步數邊界截斷: elapsed=" +
      elapsed_steps.to_string() +
      " > limit=" +
      max_steps.to_string(),
    )
  } else {
    Ok(left)
  }
}
