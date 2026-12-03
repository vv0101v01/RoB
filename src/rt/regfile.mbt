///|
/// RoB 16 儲存器硬體狀態檔（對應 x86-64 RAX..R15 / YMM0..YMM15）
/// 支援純量數值槽、64-bit 位元遮罩槽（供活躍集/位元圖/三值平面）以及操作計數器
#derive(Eq, Debug)
pub(all) struct RegFile16 {
  mut r0_acc : Double // RAX / YMM0
  mut r1_trit : Int32 // RBX / YMM1 (雙位元平面編碼: bit0=pos, bit1=neg)
  mut r2_cnt : Int32 // RCX / YMM2 (時態/駐留計數)
  mut r3_ent : Double // RDX / YMM3 (熵/互資訊累積)
  mut r4_src : Double // RSI / YMM4 (來源特徵/範數)
  mut r5_dst : Double // RDI / YMM5 (目標次態/輸出指標)
  mut r6_frm : UInt64 // RBP / YMM6 (不變量/不動點集合位元)
  mut r7_stk : Int32 // RSP / YMM7 (精煉驗證堆疊深度)
  mut r8_bnd : Int32 // R8  / YMM8 (剩餘燃料 / 週期計數)
  mut r9_opt : UInt64 // R9  / YMM9 (活躍約束 64-bit 位元遮罩)
  mut r10_lyap : Double // R10 / YMM10 (V(x) 或 Vdot(x))
  mut r11_cbf : Double // R11 / YMM11 (h(x) 或 CBF-QP 裕度)
  mut r12_gain : Double // R12 / YMM12 (H_inf / L2 / Lipschitz 增益)
  mut r13_reach : Double // R13 / YMM13 (可達集半徑 / 體積包絡)
  mut r14_risk : Double // R14 / YMM14 (分位數 / 覆蓋率 / 風險界)
  mut r15_scm : Double // R15 / YMM15 (因果估計 / 干預結果)
}

///|
pub fn RegFile16::new() -> RegFile16 {
  {
    r0_acc: 0.0,
    r1_trit: 0,
    r2_cnt: 0,
    r3_ent: 0.0,
    r4_src: 0.0,
    r5_dst: 0.0,
    r6_frm: 0UL,
    r7_stk: 0,
    r8_bnd: 0,
    r9_opt: 0UL,
    r10_lyap: 0.0,
    r11_cbf: 0.0,
    r12_gain: 0.0,
    r13_reach: 0.0,
    r14_risk: 0.0,
    r15_scm: 0.0,
  }
}

///|
/// 強型別稠密矩陣（行優先儲存，附維度不變量）
#derive(Eq, Debug)
pub(all) struct Mat {
  rows : Int32
  cols : Int32
  data : Array[Double]
}

///|
pub fn Mat::new(
  rows : Int32,
  cols : Int32,
  data : Array[Double],
) -> Result[Mat, String] {
  if rows <= 0 || cols <= 0 {
    return Err("矩陣維度必須為正整數")
  }
  if data.length() != rows * cols {
    return Err(
      "矩陣元素數量不符: 預期 " +
      (rows * cols).to_string() +
      "，實際 " +
      data.length().to_string(),
    )
  }
  Ok({ rows, cols, data, })
}

///|
pub fn Mat::zeros(rows : Int32, cols : Int32) -> Mat {
  { rows, cols, data: Array::make(rows * cols, 0.0), }
}

///|
pub fn Mat::identity(n : Int32) -> Mat {
  let m = Mat::zeros(n, n)
  for i = 0; i < n; i = i + 1 {
    m.data[i * n + i] = 1.0
  }
  m
}

///|
pub fn Mat::at(self : Mat, r : Int32, c : Int32) -> Double {
  self.data[r * self.cols + c]
}

///|
pub fn Mat::set(self : Mat, r : Int32, c : Int32, v : Double) -> Unit {
  self.data[r * self.cols + c] = v
}

///|
pub fn vec_dot(a : Array[Double], b : Array[Double]) -> Result[Double, String] {
  if a.length() != b.length() {
    return Err("向量內積維度不匹配")
  }
  let mut acc = 0.0
  for i = 0; i < a.length(); i = i + 1 {
    acc = acc + a[i] * b[i]
  }
  Ok(acc)
}

///|
pub fn vec_norm2(a : Array[Double]) -> Double {
  let mut s = 0.0
  for v in a {
    s = s + v * v
  }
  s.sqrt()
}

///|
pub fn vec_sub(
  a : Array[Double],
  b : Array[Double],
) -> Result[Array[Double], String] {
  if a.length() != b.length() {
    return Err("向量減法維度不匹配")
  }
  let out = Array::make(a.length(), 0.0)
  for i = 0; i < a.length(); i = i + 1 {
    out[i] = a[i] - b[i]
  }
  Ok(out)
}

///|
pub fn vec_add(
  a : Array[Double],
  b : Array[Double],
) -> Result[Array[Double], String] {
  if a.length() != b.length() {
    return Err("向量加法維度不匹配")
  }
  let out = Array::make(a.length(), 0.0)
  for i = 0; i < a.length(); i = i + 1 {
    out[i] = a[i] + b[i]
  }
  Ok(out)
}

///|
pub fn mat_vec_mul(m : Mat, x : Array[Double]) -> Result[Array[Double], String] {
  if m.cols != x.length() {
    return Err(
      "矩陣-向量乘法維度不匹配: " +
      m.rows.to_string() +
      "x" +
      m.cols.to_string() +
      " * " +
      x.length().to_string(),
    )
  }
  let out = Array::make(m.rows, 0.0)
  for r = 0; r < m.rows; r = r + 1 {
    let mut sum = 0.0
    for c = 0; c < m.cols; c = c + 1 {
      sum = sum + m.at(r, c) * x[c]
    }
    out[r] = sum
  }
  Ok(out)
}

///|
pub fn mat_mul(a : Mat, b : Mat) -> Result[Mat, String] {
  if a.cols != b.rows {
    return Err(
      "矩陣乘法維度不匹配: " +
      a.rows.to_string() +
      "x" +
      a.cols.to_string() +
      " * " +
      b.rows.to_string() +
      "x" +
      b.cols.to_string(),
    )
  }
  let out = Mat::zeros(a.rows, b.cols)
  for i = 0; i < a.rows; i = i + 1 {
    for k = 0; k < a.cols; k = k + 1 {
      let aik = a.at(i, k)
      for j = 0; j < b.cols; j = j + 1 {
        out.set(i, j, out.at(i, j) + aik * b.at(k, j))
      }
    }
  }
  Ok(out)
}

///|
pub fn mat_transpose(a : Mat) -> Mat {
  let out = Mat::zeros(a.cols, a.rows)
  for i = 0; i < a.rows; i = i + 1 {
    for j = 0; j < a.cols; j = j + 1 {
      out.set(j, i, a.at(i, j))
    }
  }
  out
}

///|
pub fn mat_add(a : Mat, b : Mat) -> Result[Mat, String] {
  if a.rows != b.rows || a.cols != b.cols {
    return Err("矩陣加法維度不匹配")
  }
  let out = Mat::zeros(a.rows, a.cols)
  for i = 0; i < a.data.length(); i = i + 1 {
    out.data[i] = a.data[i] + b.data[i]
  }
  Ok(out)
}

///|
pub fn mat_sub(a : Mat, b : Mat) -> Result[Mat, String] {
  if a.rows != b.rows || a.cols != b.cols {
    return Err("矩陣減法維度不匹配")
  }
  let out = Mat::zeros(a.rows, a.cols)
  for i = 0; i < a.data.length(); i = i + 1 {
    out.data[i] = a.data[i] - b.data[i]
  }
  Ok(out)
}

///|
pub fn mat_frob_norm(a : Mat) -> Double {
  let mut s = 0.0
  for v in a.data {
    s = s + v * v
  }
  s.sqrt()
}

///|
/// 列主元高斯-約當求逆（奇異矩陣回傳 Err）
pub fn mat_inv(a : Mat) -> Result[Mat, String] {
  if a.rows != a.cols {
    return Err("非方陣無法求逆")
  }
  let n = a.rows
  let aug = Mat::zeros(n, 2 * n)
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      aug.set(i, j, a.at(i, j))
    }
    aug.set(i, n + i, 1.0)
  }
  for col = 0; col < n; col = col + 1 {
    // 找列主元
    let mut pivot_row = col
    let mut max_val = aug.at(col, col).abs()
    for r = col + 1; r < n; r = r + 1 {
      let v = aug.at(r, col).abs()
      if v > max_val {
        max_val = v
        pivot_row = r
      }
    }
    if max_val < 1.0e-12 {
      return Err("矩陣奇異或近奇異，無法求逆")
    }
    if pivot_row != col {
      for j = 0; j < 2 * n; j = j + 1 {
        let tmp = aug.at(col, j)
        aug.set(col, j, aug.at(pivot_row, j))
        aug.set(pivot_row, j, tmp)
      }
    }
    let piv = aug.at(col, col)
    for j = 0; j < 2 * n; j = j + 1 {
      aug.set(col, j, aug.at(col, j) / piv)
    }
    for r = 0; r < n; r = r + 1 {
      if r != col {
        let factor = aug.at(r, col)
        for j = 0; j < 2 * n; j = j + 1 {
          aug.set(r, j, aug.at(r, j) - factor * aug.at(col, j))
        }
      }
    }
  }
  let inv = Mat::zeros(n, n)
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < n; j = j + 1 {
      inv.set(i, j, aug.at(i, n + j))
    }
  }
  Ok(inv)
}
