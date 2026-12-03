///|
/// 領域 02：狀態轉變或換 (G06-G10)
#derive(Eq, Debug)
pub(all) struct StateBuf {
  curr : Array[Double]
  next : Array[Double]
  align_bytes : Int32
  mut mode : Int32
  mut dwell_steps : Int32
}

///|
/// G06: state — 建立快取對齊語義之雙緩衝狀態結構
pub fn state_new(
  rf : RegFile16,
  init : Array[Double],
  align_bytes : Int32,
) -> Result[StateBuf, String] {
  if init.length() == 0 {
    return Err("狀態向量維度不可為 0")
  }
  if align_bytes != 16 && align_bytes != 32 && align_bytes != 64 {
    return Err("對齊位元組數必須為 16、32 或 64")
  }
  let curr = init.copy()
  let next = init.copy()
  rf.r4_src = vec_norm2(curr)
  Ok({ curr, next, align_bytes, mode: 0, dwell_steps: 0, })
}

///|
/// G07: trans — 離散仿射狀態轉移 x_{k+1} = A * x_k + B * u_k
pub fn state_trans_linear(
  rf : RegFile16,
  st : StateBuf,
  a : Mat,
  b : Mat,
  u : Array[Double],
) -> Result[Array[Double], String] {
  let ax = match mat_vec_mul(a, st.curr) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let bu = match mat_vec_mul(b, u) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nx = match vec_add(ax, bu) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i = 0; i < st.next.length(); i = i + 1 {
    st.next[i] = nx[i]
  }
  st.dwell_steps = st.dwell_steps + 1
  rf.r2_cnt = st.dwell_steps
  rf.r5_dst = vec_norm2(nx)
  Ok(nx)
}

///|
/// G08: switch — 最小駐留時間模式切換（不滿足駐留時間時拒絕切換）
pub fn state_switch_dwell(
  rf : RegFile16,
  st : StateBuf,
  target_mode : Int32,
  min_dwell : Int32,
) -> Bool {
  rf.r2_cnt = st.dwell_steps
  if target_mode == st.mode {
    return false
  }
  if st.dwell_steps < min_dwell {
    return false
  }
  st.mode = target_mode
  st.dwell_steps = 0
  rf.r2_cnt = 0
  true
}

///|
#derive(Eq, Debug)
pub(all) enum CrossingKind {
  NoCross
  RisingEdge
  FallingEdge
}

///|
/// G09: guard — 零越守衛面檢測（比較前後兩步之守衛函數值符號翻轉）
pub fn state_guard_zcross(
  rf : RegFile16,
  g_prev : Double,
  g_curr : Double,
) -> CrossingKind {
  if g_prev < 0.0 && g_curr >= 0.0 {
    rf.r1_trit = trit_encode(T)
    RisingEdge
  } else if g_prev > 0.0 && g_curr <= 0.0 {
    rf.r1_trit = trit_encode(F)
    FallingEdge
  } else {
    rf.r1_trit = trit_encode(U)
    NoCross
  }
}

///|
/// G10: reset — 套用重置映射 R * next 並原子同步至 curr 緩衝區
pub fn state_reset_swap(
  rf : RegFile16,
  st : StateBuf,
  reset_mat : Mat?,
) -> Result[Array[Double], String] {
  let updated = match reset_mat {
    Some(rm) =>
      match mat_vec_mul(rm, st.next) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    None => st.next.copy()
  }
  for i = 0; i < st.curr.length(); i = i + 1 {
    st.curr[i] = updated[i]
    st.next[i] = updated[i]
  }
  rf.r4_src = vec_norm2(st.curr)
  rf.r5_dst = rf.r4_src
  Ok(st.curr.copy())
}
