///|
/// 領域 17：結構方程與因果推論 SCM (G81-G85)
/// 線性/仿射結構因果模型：V_i = bias[i] + sum_{p in Pa(i)} weight(p -> i) * V_p + U_i
#derive(Eq, Debug)
pub(all) struct ScmModel {
  num_nodes : Int32
  // weight_mat[parent * num_nodes + child] = 從 parent 到 child 的因果結構權重（0 表示無邊）
  weights : Mat
  biases : Array[Double]
}

///|
pub fn ScmModel::new(
  num_nodes : Int32,
  weights : Mat,
  biases : Array[Double],
) -> Result[ScmModel, String] {
  if num_nodes <= 0 ||
    weights.rows != num_nodes ||
    weights.cols != num_nodes ||
    biases.length() != num_nodes {
    return Err(
      "SCM 模型節點數、權重矩陣與偏置向量維度不一致",
    )
  }
  Ok({ num_nodes, weights, biases: biases.copy(), })
}

///|
/// G81: scm — Kahn 演算法 DAG 拓撲排序；若因果圖含環 (Cycle)，必須偵測並回傳 Err！
pub fn scm_topo_sort(
  rf : RegFile16,
  m : ScmModel,
) -> Result[Array[Int32], String] {
  let n = m.num_nodes
  let indeg = Array::make(n, 0)
  for u = 0; u < n; u = u + 1 {
    for v = 0; v < n; v = v + 1 {
      if m.weights.at(u, v) != 0.0 {
        indeg[v] = indeg[v] + 1
      }
    }
  }
  let queue : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    if indeg[i] == 0 {
      queue.push(i)
    }
  }
  let order : Array[Int32] = []
  let mut head = 0
  while head < queue.length() {
    let u = queue[head]
    head = head + 1
    order.push(u)
    for v = 0; v < n; v = v + 1 {
      if m.weights.at(u, v) != 0.0 {
        indeg[v] = indeg[v] - 1
        if indeg[v] == 0 {
          queue.push(v)
        }
      }
    }
  }
  if order.length() != n {
    return Err("SCM 非法因果圖: 偵測到有向環 (CycleDetected)")
  }
  rf.r15_scm = n.to_double()
  Ok(order)
}

///|
/// G82: eq_struct — 依拓撲序前向求值結構方程組 V_i := bias_i + sum_p w_{p->i} V_p + U_i
pub fn scm_eval(
  rf : RegFile16,
  m : ScmModel,
  exogenous_u : Array[Double],
) -> Result[Array[Double], String] {
  if exogenous_u.length() != m.num_nodes {
    return Err("外生噪音向量 U 長度與 SCM 節點數不匹配")
  }
  let order = match scm_topo_sort(rf, m) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let vals = Array::make(m.num_nodes, 0.0)
  for node in order {
    let mut acc = m.biases[node] + exogenous_u[node]
    for p = 0; p < m.num_nodes; p = p + 1 {
      let w = m.weights.at(p, node)
      if w != 0.0 {
        acc = acc + w * vals[p]
      }
    }
    vals[node] = acc
  }
  rf.r15_scm = vals[m.num_nodes - 1]
  Ok(vals)
}

///|
/// G83: do_op — Pearl 圖手術干預算子 do(X = x_val)：
/// 切斷 do_node 的所有父節點入邊，將 V[do_node] 強制固定為 do_val，並重新求值下游節點
pub fn scm_do_intervene(
  rf : RegFile16,
  m : ScmModel,
  exogenous_u : Array[Double],
  do_node : Int32,
  do_val : Double,
) -> Result[Array[Double], String] {
  if do_node < 0 || do_node >= m.num_nodes {
    return Err("干預節點索引越界")
  }
  if exogenous_u.length() != m.num_nodes {
    return Err("外生噪音向量 U 長度與 SCM 節點數不匹配")
  }
  let order = match scm_topo_sort(rf, m) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let vals = Array::make(m.num_nodes, 0.0)
  for node in order {
    if node == do_node {
      // Graph Surgery: 切斷所有父邊與噪音，強制設為 do_val
      vals[node] = do_val
    } else {
      let mut acc = m.biases[node] + exogenous_u[node]
      for p = 0; p < m.num_nodes; p = p + 1 {
        let w = m.weights.at(p, node)
        if w != 0.0 {
          acc = acc + w * vals[p]
        }
      }
      vals[node] = acc
    }
  }
  rf.r15_scm = vals[m.num_nodes - 1]
  Ok(vals)
}

///|
/// G84: counterfact — Pearl 反事實推論三步驟 (Abduction -> Action -> Prediction)：
/// 1) Abduction: 由觀測值 observed 反推出個體潛在噪音 U_i = V_i^obs - bias_i - sum_p w_{p->i} V_p^obs
/// 2) Action: 執行圖手術 do(do_node = do_val)
/// 3) Prediction: 沿拓撲序算出反事實世界之 target_node 值
pub fn scm_counterfactual(
  rf : RegFile16,
  m : ScmModel,
  observed : Array[Double],
  do_node : Int32,
  do_val : Double,
  target_node : Int32,
) -> Result[Double, String] {
  if observed.length() != m.num_nodes ||
    target_node < 0 ||
    target_node >= m.num_nodes {
    return Err("反事實推論觀測向量或目標節點索引無效")
  }
  // 驗證 DAG 無環
  let _ = match scm_topo_sort(rf, m) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  // Step 1: Abduction 反推外生噪音 U
  let abducted_u = Array::make(m.num_nodes, 0.0)
  for node = 0; node < m.num_nodes; node = node + 1 {
    let mut parent_sum = 0.0
    for p = 0; p < m.num_nodes; p = p + 1 {
      let w = m.weights.at(p, node)
      if w != 0.0 {
        parent_sum = parent_sum + w * observed[p]
      }
    }
    abducted_u[node] = observed[node] - m.biases[node] - parent_sum
  }
  // Step 2 & 3: Action + Prediction
  match scm_do_intervene(rf, m, abducted_u, do_node, do_val) {
    Ok(cf_vals) => {
      let y_cf = cf_vals[target_node]
      rf.r15_scm = y_cf
      Ok(y_cf)
    }
    Err(e) => Err(e)
  }
}

///|
/// G85: backdoor — 後門調整公式：E[Y | do(X=x)] = sum_z E[Y | X=x, Z=z] * P(Z=z)
/// 消除混淆因子 Z 所造成的辛普森悖論偏誤
pub fn scm_backdoor_adjust(
  rf : RegFile16,
  cond_y_given_x_z : Array[Double],
  p_z : Dist,
) -> Result[Double, String] {
  if cond_y_given_x_z.length() != p_z.probs.length() {
    return Err(
      "後門調整分層條件期望與混淆因子分佈 P(Z) 維度不匹配",
    )
  }
  let mut causal_est = 0.0
  for z = 0; z < p_z.probs.length(); z = z + 1 {
    causal_est = causal_est + cond_y_given_x_z[z] * p_z.probs[z]
  }
  rf.r15_scm = causal_est
  rf.r3_ent = causal_est
  Ok(causal_est)
}
