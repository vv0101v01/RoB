///|
/// 領域 01：多三值與 Belnap 四值邏輯 (G01-G05)
/// 雙位元平面編碼: bit0 = pos (為真證據), bit1 = neg (為假證據)
/// U = 0b00 (0), T = 0b01 (1), F = 0b10 (2), B = 0b11 (3)
#derive(Eq, Debug)
pub(all) enum Trit {
  U // Unknown (0b00)
  T // True    (0b01)
  F // False   (0b10)
  B // Both / Contradiction (0b11)
}

///|
pub fn trit_encode(t : Trit) -> Int32 {
  match t {
    U => 0
    T => 1
    F => 2
    B => 3
  }
}

///|
pub fn trit_decode(bits : Int32) -> Trit {
  match bits & 3 {
    1 => T
    2 => F
    3 => B
    _ => U
  }
}

///|
/// G01: trit — 雙位元平面構造並載入 R1 (@trit / RBX)
pub fn trit_new(rf : RegFile16, t : Trit) -> Trit {
  rf.r1_trit = trit_encode(t)
  t
}

///|
/// G02a: kand — Belnap B4 / Kleene K3 無分支合取
/// pos = a.pos & b.pos, neg = a.neg | b.neg
pub fn trit_kand(rf : RegFile16, a : Trit, b : Trit) -> Trit {
  let ea = trit_encode(a)
  let eb = trit_encode(b)
  let pos = ea & 1 & (eb & 1)
  let neg = ((ea >> 1) & 1) | ((eb >> 1) & 1)
  let res_bits = pos | (neg << 1)
  rf.r1_trit = res_bits
  trit_decode(res_bits)
}

///|
/// G02b: kor — Belnap B4 / Kleene K3 無分支析取
/// pos = a.pos | b.pos, neg = a.neg & b.neg
pub fn trit_kor(rf : RegFile16, a : Trit, b : Trit) -> Trit {
  let ea = trit_encode(a)
  let eb = trit_encode(b)
  let pos = (ea & 1) | (eb & 1)
  let neg = (ea >> 1) & 1 & ((eb >> 1) & 1)
  let res_bits = pos | (neg << 1)
  rf.r1_trit = res_bits
  trit_decode(res_bits)
}

///|
/// Kleene/Belnap 否定：交換 pos 與 neg 位元平面
pub fn trit_knot(rf : RegFile16, a : Trit) -> Trit {
  let ea = trit_encode(a)
  let pos = (ea >> 1) & 1
  let neg = ea & 1
  let res_bits = pos | (neg << 1)
  rf.r1_trit = res_bits
  trit_decode(res_bits)
}

///|
/// G03: luka — Łukasiewicz 連續多值蘊涵 x ->_L y = min(1, 1 - x + y)
/// 嚴格校驗輸入必須位於 [0, 1] 區間
pub fn trit_luka(
  rf : RegFile16,
  x : Double,
  y : Double,
) -> Result[Double, String] {
  if x < 0.0 || x > 1.0 || y < 0.0 || y > 1.0 {
    return Err("Łukasiewicz 真值必須位於 [0.0, 1.0] 區間")
  }
  let v = 1.0 - x + y
  let res = if v > 1.0 { 1.0 } else { v }
  rf.r0_acc = res
  Ok(res)
}

///|
/// Łukasiewicz 強合取 (t-norm) x (*) y = max(0, x + y - 1)
pub fn trit_luka_tnorm(x : Double, y : Double) -> Result[Double, String] {
  if x < 0.0 || x > 1.0 || y < 0.0 || y > 1.0 {
    return Err("Łukasiewicz 真值必須位於 [0.0, 1.0] 區間")
  }
  let v = x + y - 1.0
  Ok(if v < 0.0 { 0.0 } else { v })
}

///|
#derive(Eq, Debug)
pub(all) enum QuantKind {
  ForAll
  Exists
}

///|
/// G04: kquant — 多值向量全稱/存在量詞水平摺疊
pub fn trit_quant(rf : RegFile16, kind : QuantKind, vals : Array[Trit]) -> Trit {
  let mut acc = match kind {
    ForAll => T
    Exists => F
  }
  for v in vals {
    acc = match kind {
      ForAll => trit_kand(rf, acc, v)
      Exists => trit_kor(rf, acc, v)
    }
  }
  rf.r1_trit = trit_encode(acc)
  acc
}

///|
/// G05: tgate — 四值路由閘門（T/F/U 路由至對應值，B 矛盾態回傳 Err）
pub fn trit_gate(
  rf : RegFile16,
  cond : Trit,
  on_t : Double,
  on_f : Double,
  on_u : Double,
) -> Result[Double, String] {
  rf.r1_trit = trit_encode(cond)
  match cond {
    T => {
      rf.r0_acc = on_t
      Ok(on_t)
    }
    F => {
      rf.r0_acc = on_f
      Ok(on_f)
    }
    U => {
      rf.r0_acc = on_u
      Ok(on_u)
    }
    B =>
      Err(
        "tgate 偵測到 Belnap 矛盾態 B (Contradiction)，拒絕靜默路由",
      )
  }
}
