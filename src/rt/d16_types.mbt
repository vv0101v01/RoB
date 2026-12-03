///|
/// 領域 16：依賴型別與精煉型別 (G76-G80)

///|
#derive(Eq, Debug)
pub(all) struct RefinedDouble {
  value : Double
  predicate_name : String
}

///|
/// G76: refine — 精煉子型別 { x: Double | P(x) } 契約檢查與構造
pub fn refine_check(
  rf : RegFile16,
  value : Double,
  pred_name : String,
  pred : (Double) -> Bool,
) -> Result[RefinedDouble, String] {
  rf.r7_stk = rf.r7_stk + 1
  if pred(value) {
    Ok({ value, predicate_name: pred_name, })
  } else {
    Err(
      "精煉型別違規 (" +
      pred_name +
      "): 值 " +
      value.to_string() +
      " 不滿足型別謂詞",
    )
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PiVec {
  dim : Int32
  elems : Array[Double]
}

///|
/// G77: pi_type — 依賴長度向量構造（強制驗證 declared_dim == elems.length()）
pub fn pi_vec_make(
  rf : RegFile16,
  declared_dim : Int32,
  elems : Array[Double],
) -> Result[PiVec, String] {
  rf.r7_stk = rf.r7_stk + 1
  if declared_dim <= 0 || elems.length() != declared_dim {
    return Err(
      "Pi-Type 維度契約失敗: 宣告維度=" +
      declared_dim.to_string() +
      "，實際長度=" +
      elems.length().to_string(),
    )
  }
  rf.r2_cnt = declared_dim
  Ok({ dim: declared_dim, elems: elems.copy(), })
}

///|
#derive(Eq, Debug)
pub(all) struct SigmaPair {
  value : Double
  witness_tag : String
}

///|
/// G78: sigma_type — 依賴對偶 Sigma(x: Double, P(x)) 打包與見證檢驗
pub fn sigma_pack(
  rf : RegFile16,
  value : Double,
  witness_tag : String,
  proof : (Double) -> Bool,
) -> Result[SigmaPair, String] {
  rf.r7_stk = rf.r7_stk + 1
  if proof(value) {
    Ok({ value, witness_tag, })
  } else {
    Err("Sigma-Type 見證檢驗失敗: " + witness_tag)
  }
}

///|
/// G80: dim_vec — 維度安全矩陣乘法（若左矩陣行數 != 右矩陣列數，明確拒絕）
pub fn dim_matmul(rf : RegFile16, a : Mat, b : Mat) -> Result[Mat, String] {
  rf.r7_stk = rf.r7_stk + 1
  if a.cols != b.rows {
    return Err(
      "維度契約違規 (DimMismatch): (" +
      a.rows.to_string() +
      "x" +
      a.cols.to_string() +
      ") 無法與 (" +
      b.rows.to_string() +
      "x" +
      b.cols.to_string() +
      ") 相乘",
    )
  }
  mat_mul(a, b)
}
