///|
/// 領域 11 (可達性分析 G51-G55) 與 領域 12 (可達性 G56-G60)

///|
/// 嚴格區間 [lo, hi]（lo <= hi）
#derive(Eq, Debug)
pub(all) struct Interval {
  lo : Double
  hi : Double
}

///|
/// 1-ULP 保守外擴量，保證浮點捨入不會縮窄真實數學區間
fn outward_eps(v : Double) -> Double {
  let a = v.abs()
  if a < 1.0 {
    1.0e-15
  } else {
    a * 1.0e-15
  }
}

///|
/// G52: interval — 構造嚴格區間 [lo, hi]
pub fn interval_new(
  rf : RegFile16,
  lo : Double,
  hi : Double,
) -> Result[Interval, String] {
  if lo > hi {
    return Err("無效區間: lo > hi")
  }
  rf.r13_reach = hi - lo
  Ok({ lo, hi, })
}

///|
pub fn interval_add(a : Interval, b : Interval) -> Interval {
  let lo = a.lo + b.lo
  let hi = a.hi + b.hi
  { lo: lo - outward_eps(lo), hi: hi + outward_eps(hi), }
}

///|
pub fn interval_mul(a : Interval, b : Interval) -> Interval {
  let p1 = a.lo * b.lo
  let p2 = a.lo * b.hi
  let p3 = a.hi * b.lo
  let p4 = a.hi * b.hi
  let mut lo = p1
  let mut hi = p1
  for v in [p2, p3, p4] {
    if v < lo {
      lo = v
    }
    if v > hi {
      hi = v
    }
  }
  { lo: lo - outward_eps(lo), hi: hi + outward_eps(hi), }
}

///|
pub fn interval_div(a : Interval, b : Interval) -> Result[Interval, String] {
  if b.lo <= 0.0 && b.hi >= 0.0 {
    return Err("區間除法錯誤: 除數區間包含 0")
  }
  let inv_b : Interval = { lo: 1.0 / b.hi, hi: 1.0 / b.lo, }
  Ok(interval_mul(a, inv_b))
}

///|
/// Zonotope Z = { c + G * beta | beta in [-1, 1]^p }
#derive(Eq, Debug)
pub(all) struct Zonotope {
  center : Array[Double]
  // generators 為 dim x num_gens 矩陣
  generators : Mat
}

///|
/// G51: zono — 構造 Zonotope <c, G>
pub fn zono_new(
  rf : RegFile16,
  center : Array[Double],
  generators : Mat,
) -> Result[Zonotope, String] {
  if center.length() == 0 || generators.rows != center.length() {
    return Err("Zonotope 中心向量維度與生成矩陣列數不匹配")
  }
  let mut rad = 0.0
  for i = 0; i < generators.rows; i = i + 1 {
    let mut row_l1 = 0.0
    for j = 0; j < generators.cols; j = j + 1 {
      row_l1 = row_l1 + generators.at(i, j).abs()
    }
    if row_l1 > rad {
      rad = row_l1
    }
  }
  rf.r13_reach = rad
  Ok({ center: center.copy(), generators, })
}

///|
/// 計算 Zonotope 之緊緻軸對齊包絡盒（精確投影至各座標軸 [c_i - sum_j |G_ij|, c_i + sum_j |G_ij|]）
pub fn zono_interval_hull(z : Zonotope) -> Array[Interval] {
  let dim = z.center.length()
  let boxes : Array[Interval] = []
  for i = 0; i < dim; i = i + 1 {
    let mut r = 0.0
    for j = 0; j < z.generators.cols; j = j + 1 {
      r = r + z.generators.at(i, j).abs()
    }
    boxes.push({ lo: z.center[i] - r, hi: z.center[i] + r, })
  }
  boxes
}

///|
pub fn zono_linear_map(a : Mat, z : Zonotope) -> Result[Zonotope, String] {
  let nc = match mat_vec_mul(a, z.center) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ng = match mat_mul(a, z.generators) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  Ok({ center: nc, generators: ng, })
}

///|
/// G53: minkowski — Zonotope 精確閔可夫斯基和 Z1 (+) Z2 = <c1+c2, [G1, G2]>
pub fn zono_minkowski(
  rf : RegFile16,
  z1 : Zonotope,
  z2 : Zonotope,
) -> Result[Zonotope, String] {
  let dim = z1.center.length()
  if dim != z2.center.length() {
    return Err("閔可夫斯基和維度不匹配")
  }
  let nc = match vec_add(z1.center, z2.center) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let p1 = z1.generators.cols
  let p2 = z2.generators.cols
  let ng = Mat::zeros(dim, p1 + p2)
  for i = 0; i < dim; i = i + 1 {
    for j = 0; j < p1; j = j + 1 {
      ng.set(i, j, z1.generators.at(i, j))
    }
    for j = 0; j < p2; j = j + 1 {
      ng.set(i, p1 + j, z2.generators.at(i, j))
    }
  }
  zono_new(rf, nc, ng)
}

///|
/// G54: flowpipe — 離散線性系統流管推進 Z_{k+1} = A * Z_k (+) W_bloat，共 steps 步
pub fn zono_flowpipe(
  rf : RegFile16,
  a : Mat,
  z0 : Zonotope,
  w_bloat : Zonotope,
  steps : Int32,
) -> Result[Array[Zonotope], String] {
  if steps < 0 {
    return Err("流管推進步數不可為負數")
  }
  let pipe : Array[Zonotope] = [z0]
  let mut cur = z0
  for _s = 0; _s < steps; _s = _s + 1 {
    let mapped = match zono_linear_map(a, cur) {
      Ok(z) => z
      Err(e) => return Err(e)
    }
    cur = match zono_minkowski(rf, mapped, w_bloat) {
      Ok(z) => z
      Err(e) => return Err(e)
    }
    pipe.push(cur)
  }
  rf.r2_cnt = steps
  Ok(pipe)
}

///|
/// G55: overapprox — Girard L1 盒狀降階過度逼近（將任意多生成元安全包絡為 dim 個對角生成元）
pub fn zono_reduce_box(
  rf : RegFile16,
  z : Zonotope,
) -> Result[Zonotope, String] {
  let dim = z.center.length()
  let diag = Mat::zeros(dim, dim)
  for i = 0; i < dim; i = i + 1 {
    let mut l1 = 0.0
    for j = 0; j < z.generators.cols; j = j + 1 {
      l1 = l1 + z.generators.at(i, j).abs()
    }
    diag.set(i, i, l1)
  }
  zono_new(rf, z.center, diag)
}

///|
/// 64-節點位元圖（用於領域 12：可達性）
#derive(Eq, Debug)
pub(all) struct BitGraph {
  num_nodes : Int32 // 1..64
  adj : Array[UInt64] // adj[u] 的第 v 位為 1 表示有邊 u -> v
}

///|
pub fn BitGraph::new(
  num_nodes : Int32,
  adj : Array[UInt64],
) -> Result[BitGraph, String] {
  if num_nodes <= 0 || num_nodes > 64 || adj.length() != num_nodes {
    return Err("位元圖節點數必須在 1..64 且鄰接表長度相等")
  }
  Ok({ num_nodes, adj, })
}

///|
/// G56: reach_fwd — 位元圖單步前向可達 Post(S)
pub fn graph_post(rf : RegFile16, g : BitGraph, s_mask : UInt64) -> UInt64 {
  let mut next_mask : UInt64 = 0UL
  for u = 0; u < g.num_nodes; u = u + 1 {
    if ((s_mask >> u) & 1UL) != 0UL {
      next_mask = next_mask | g.adj[u]
    }
  }
  rf.r6_frm = next_mask
  next_mask
}

///|
/// G57: reach_bwd — 位元圖單步後向可達 Pre(T) = { u | Post({u}) & T != 0 }
pub fn graph_pre(rf : RegFile16, g : BitGraph, target_mask : UInt64) -> UInt64 {
  let mut pre_mask : UInt64 = 0UL
  for u = 0; u < g.num_nodes; u = u + 1 {
    if (g.adj[u] & target_mask) != 0UL {
      pre_mask = pre_mask | (1UL << u)
    }
  }
  rf.r6_frm = pre_mask
  pre_mask
}

///|
/// G58: fixpoint — 帶 FuelBox 保護的單調最小不動點可達集 lfp X. (S0 | Post(X))
pub fn graph_fixpoint_reach(
  rf : RegFile16,
  g : BitGraph,
  init_mask : UInt64,
  fuel : FuelBox,
) -> Result[(UInt64, Int32), String] {
  let mut cur = init_mask
  let mut steps = 0
  while fuel_consume(rf, fuel, 1) {
    let next = cur | graph_post(rf, g, cur)
    steps = steps + 1
    if next == cur {
      rf.r6_frm = cur
      return Ok((cur, steps))
    }
    cur = next
  }
  Err("不動點疊代燃料耗盡，尚未收斂")
}

///|
/// G59: avoid_set — 不安全集空交檢驗；若交集非空，回傳第一個違規節點編號作為反例見證
pub fn bitset_avoid_check(
  rf : RegFile16,
  reach_mask : UInt64,
  unsafe_mask : UInt64,
) -> Result[Unit, Int32] {
  let hit = reach_mask & unsafe_mask
  if hit == 0UL {
    rf.r11_cbf = 1.0
    Ok(())
  } else {
    rf.r11_cbf = -1.0
    for i = 0; i < 64; i = i + 1 {
      if ((hit >> i) & 1UL) != 0UL {
        return Err(i)
      }
    }
    Err(0)
  }
}

///|
/// G60: ctrl_reach — 受控前驅吸引子 CPre(T)
/// actions[u] 為狀態 u 可選擇的控制動作清單，每個動作 a 為該動作所有可能非確定性後繼之位元遮罩
/// 狀態 u 屬於 CPre(T) 當且僅當 存在動作 a 滿足 succ(u,a) != 0 且 succ(u,a) ⊆ T
pub fn graph_cpre(
  rf : RegFile16,
  actions : Array[Array[UInt64]],
  target_mask : UInt64,
) -> Result[UInt64, String] {
  if actions.length() > 64 {
    return Err("受控可達圖最多支援 64 個狀態")
  }
  let mut cpre : UInt64 = 0UL
  let outside = target_mask.lnot()
  for u = 0; u < actions.length(); u = u + 1 {
    let mut controllable = false
    for succ in actions[u] {
      if succ != 0UL && (succ & outside) == 0UL {
        controllable = true
        break
      }
    }
    if controllable {
      cpre = cpre | (1UL << u)
    }
  }
  rf.r6_frm = cpre
  Ok(cpre)
}
