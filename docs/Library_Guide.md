# RoB v0.1.0 函式庫使用指引說明書

本文件說明如何將 **RoB (`vv0101v01/rob`)** 作為 MoonBit 函式庫引用，包含：
1. **編譯器與轉譯器庫 (`vv0101v01/rob`)**：將 `.rob` 原始碼編譯成 `RoB-IR`，再轉譯封裝為目標 MoonBit 函式庫原碼。
2. **85 語法數學執行期庫 (`vv0101v01/rob/src/rt`)**：直接於 MoonBit 專案中呼叫 17 大數學領域之強型別演算法原語。
3. **標準轉譯封裝庫 (`vv0101v01/rob/lib/rob_engine`)**：已由 RoB → IR → MoonBit 轉譯產出之開箱即用多領域引擎封裝。

---

## 一、安裝與套件匯入

在您的 MoonBit 專案 `moon.mod` 中加入依賴後，於對應套件的 `moon.pkg` 選擇需要匯入的子套件：

```moonbit
// 1. 使用編譯器（Lexer -> AST -> Frontend IR -> Midend Transpiler）
import {
  "vv0101v01/rob" @rob,
}

// 2. 直接呼叫 85 種數學演算法執行期庫
import {
  "vv0101v01/rob/src/rt" @rt,
}

// 3. 直接使用已轉譯封裝之標準引擎函式庫
import {
  "vv0101v01/rob/src/rt" @rt,
  "vv0101v01/rob/lib/rob_engine" @rob_engine,
}
```

---

## 二、編譯器與中端轉譯 API (`vv0101v01/rob`)

### 核心函式一覽

| API | 簽名 | 用途 |
|---|---|---|
| `@rob.compile_to_ir` | `(String) -> Result[IrOutput, CompileError]` | 執行 `Lexer -> Parser -> Frontend Analyzer`，產出包含 16 儲存器綁定、`FnRegPlan` 存活/溢寫計畫與診斷之 `IrProgram` |
| `@rob.transpile_ir_to_moonbit` | `(@frontend.IrProgram) -> String` | 將前端 IR 轉譯為強型別、依賴 `@rt` 之完整 MoonBit 原碼（含 `[x86-64 RegPlan]` 與 `ghost`/`witness` 零成本擦除） |
| `@rob.compile_rob` | `(String) -> Result[CompileOutput, CompileError]` | 一站式執行編譯至 IR 並轉譯為 MoonBit 原碼 |
| `@rob.allocation_summary` | `() -> String` | 輸出 16 種儲存器（`R0`–`R15`）與 85 種語法分配統計表 |
| `@rob.format_compile_error` | `(CompileError) -> String` | 將詞法/語法/語義錯誤格式化為可讀訊息 |

### 靜態診斷與錯誤碼

| 診斷碼 | 等級 | 觸發條件與處理方式 |
|---|---|---|
| `E_ARITY` | Error | 呼叫任一 `G01`–`G85` 語法時參數個數超出 `[min_args, max_args]`，編譯器拒絕靜默補零並中止編譯 |
| `E_ABI_RSP` | Error | 嘗試將堆疊指標儲存器 `R7 (@stk / RSP)` 覆寫給非依賴/精煉型別領域或 `let` 變數 |
| `W_REG_SPILL` | Warning | 同函式內兩個存活區間重疊之變數綁定至同一硬體暫存器；前端自動分配 `[rbp - 8*k]` 溢寫槽與 16-byte 對齊幀長 |
| `W_UNBOUNDED` | Warning | `semi (G17)`、`oracle (G18)` 或 `fixpoint (G58)` 未包裹於 `fuel(...)` 或 `timeout_bound(...)` 內 |

### 封裝新函式庫的標準工作流

```bash
# 1. 執行 CLI 或呼叫 @rob.compile_to_ir + @rob.transpile_ir_to_moonbit 產出 .mbt 原碼
moon run cmd/main > lib/my_lib/my_lib.mbt

# 2. 在 lib/my_lib/moon.pkg 宣告依賴 "vv0101v01/rob/src/rt"
# 3. 執行靜態檢查、格式化與測試
moon info && moon fmt && moon check --deny-warn && moon test -v
```

---

## 三、16 儲存器狀態檔 (`@rt.RegFile16`)

所有 `@rt` 演算法原語皆接收 `rf : @rt.RegFile16` 作為首參數，對應 x86-64 16 暫存器語義槽位，呼叫後可讀取各領域即時硬體狀態：

```moonbit
let rf = @rt.RegFile16::new()
// rf.r0_acc   : RAX / YMM0  主累加與魯棒度/誤差界回傳
// rf.r1_trit  : RBX / YMM1  Belnap/Kleene 雙位元平面 (0=U, 1=T, 2=F, 3=B)
// rf.r2_cnt   : RCX / YMM2  駐留步數與時態視窗長度
// rf.r3_ent   : RDX / YMM3  條件熵 / KL / 互資訊累積
// rf.r6_frm   : RBP / YMM6  位元圖可達集 / 不變量快照
// rf.r8_bnd   : R8  / YMM8  不可判定剩餘燃料 / 週期裕度
// rf.r9_opt   : R9  / YMM9  64-bit 活躍約束位元遮罩
// rf.r10_lyap : R10 / YMM10 李雅普諾夫 V(x) / Vdot(x) / 最小 Cholesky 主元
// rf.r11_cbf  : R11 / YMM11 控制屏障 h(x) / CBF-QP 裕度
// rf.r12_gain : R12 / YMM12 H_inf / L2 / Lipschitz 增益
// rf.r13_reach: R13 / YMM13 Zonotope 半徑 / 區間寬度
// rf.r14_risk : R14 / YMM14 Conformal 分位數 / 選擇性風險 / RCPS UCB
// rf.r15_scm  : R15 / YMM15 結構因果干預與反事實結果
```

---

## 四、17 大數學領域核心 API 實戰速查 (`@rt`)

### 01. 多三值與 Belnap 四值邏輯 (`G01–G05`)
- `@rt.trit_new(rf, @rt.T)`、`@rt.trit_kand(rf, a, b)`、`@rt.trit_kor(rf, a, b)`、`@rt.trit_knot(rf, a)`
- `@rt.trit_luka(rf, x, y)`：Łukasiewicz 蘊涵（輸入越出 `[0, 1]` 回傳 `Err`）
- `@rt.trit_quant(rf, @rt.ForAll | @rt.Exists, vals)`
- `@rt.trit_gate(rf, cond, on_t, on_f, on_u)`：遇矛盾態 `B` 回傳 `Err`

### 02. 狀態轉變與模式切換 (`G06–G10`)
- `@rt.state_new(rf, init, 64)`（僅允許 16/32/64 對齊）
- `@rt.state_trans_linear(rf, st, A, B, u)`、 `@rt.state_switch_dwell(rf, st, mode, min_dwell)`
- `@rt.state_guard_zcross(rf, g_prev, g_curr)`、`@rt.state_reset_swap(rf, st, Some(R))`

### 03 & 06. 條件熵與互資訊 (`G11–G15`, `G26–G30`)
- `@rt.dist_new(rf, weights)`、`@rt.joint_dist_new(rf, nx, ny, weights)`、`@rt.joint_dist_3d_new(nx, ny, nz, weights)`
- `@rt.cond_entropy(rf, jd)`、`@rt.kl_divergence(rf, p, q)`（支撐集違規回傳 `Err`）、`@rt.entropy_chain_verify(rf, jd)`
- `@rt.mutual_info(rf, jd)`、`@rt.cond_mutual_info(rf, j3)`、`@rt.dpi_verify(rf, i_xy, i_xz, tol)`、`@rt.ib_lagrangian(rf, j_xt, j_ty, beta)`、`@rt.mi_hist_estimate(rf, xs, ys, bins)`

### 04. 不可判定邊界 (`G16–G20`)
- `@rt.fuel_new(rf, budget)`、`@rt.semi_decide(rf, fb, step_fn)`（耗盡回傳 `UnknownExhausted(k)`）
- `@rt.oracle_query(rf, fb, cost, fn)`、`@rt.rice_overapprox(rf, decidable, approx_holds)`、`@rt.timeout_check(rf, elapsed, limit)`

### 05. 最佳可行域 (`G21–G25`)
- `@rt.polytope_new(rf, A, b)`、`@rt.polytope_project(rf, poly, x0, max_iters, tol)`（空集回傳 `Err`）
- `@rt.polytope_pgd_min(rf, poly, Q, c, x0, lr, iters)`
- `@rt.kkt_verify(rf, poly, grad_f, x, lambda, tol)`、`@rt.active_set_mask(rf, poly, x, tol)`

### 07 & 08. 李雅普諾夫函數與 CBF 安全濾波 (`G31–G40`)
- `@rt.lyap_quad(rf, P, x)`、`@rt.lyap_dot_quad(rf, P, x, fx)`、`@rt.lyap_posdef_cholesky(rf, P)`（非對稱/非正定回傳 `Err`）、`@rt.lyap_decay_verify(rf, v, vdot, lambda, tol)`、`@rt.lyap_in_roa(rf, P, x, c)`
- `@rt.cbf_eval_ball(rf, x, center, radius)`、`@rt.cbf_lie_f(rf, grad_h, fx)`、`@rt.cbf_lie_g(rf, grad_h, Gx)`、`@rt.cbf_class_k(rf, k1, k3, h)`、`@rt.cbf_qp_project(rf, u_nom, lf, lg, alpha_h)`（控制權威為零且不安全時回傳 `Err`）

### 09. $H_\infty$ 控制與小增益定理 (`G41–G45`)
- `@rt.hinf_norm_sweep(rf, A, B, C, D, omegas)`、`@rt.l2_gain_verify(rf, z, w, gamma)`
- `@rt.solve_dare(rf, A, B, Q, R, max_iters, tol)`、`@rt.small_gain_verify(rf, g1, g2)`、`@rt.biquad_filter(rf, flt, input)`

### 10. 時態邏輯 STL / MTL (`G46–G50`)
- `@rt.stl_always(rf, sig, t, a, b)`、`@rt.stl_eventually(rf, sig, t, a, b)`、`@rt.stl_until(rf, p1, p2, t, a, b)`、`@rt.stl_next(rf, sig, t, k)`、`@rt.stl_eval_formula(rf, formula, sig, t)`

### 11 & 12. 可達性分析與位元圖可達性 (`G51–G60`)
- `@rt.interval_new` / `interval_add` / `interval_mul` / `interval_div`（除數含 0 必報 `Err`）
- `@rt.zono_new`、`@rt.zono_minkowski`、`@rt.zono_flowpipe`、`@rt.zono_reduce_box`
- `@rt.BitGraph::new`、`@rt.graph_post`、`@rt.graph_pre`、`@rt.graph_fixpoint_reach`、`@rt.bitset_avoid_check`、`@rt.graph_cpre`

### 13 & 14. 不變量與 Lipschitz 連續性 (`G61–G70`)
- `@rt.inv_check_step`、`@rt.loop_inv_verify`、`@rt.k_induction_verify`、`@rt.nagumo_pos_inv`（`G65 ghost` 於轉譯期零成本擦除）
- `@rt.lip_verify_pair`、`@rt.spectral_norm`、`@rt.lip_compose`、`@rt.lip_local_inf_norm`、`@rt.banach_contract`（$L \ge 1$ 必拒）

### 15 & 16. 覆蓋率、選擇性風險與依賴/精煉型別 (`G71–G80`)
- `@rt.conformal_quantile`、`@rt.empirical_coverage`、`@rt.selective_abstain`、`@rt.selective_risk`、`@rt.rcps_hoeffding_ucb`
- `@rt.refine_check`、`@rt.pi_vec_make`、`@rt.sigma_pack`、`@rt.dim_matmul`（`G79 witness` 於轉譯期零成本擦除）

### 17. 結構方程與因果推論 SCM (`G81–G85`)
- `@rt.ScmModel::new`、`@rt.scm_topo_sort`（含環圖必報 `CycleDetected`）、`@rt.scm_eval`、`@rt.scm_do_intervene`、`@rt.scm_counterfactual`、`@rt.scm_backdoor_adjust`

---

## 五、標準轉譯封裝函式庫 (`@rob_engine`) 範例

`lib/rob_engine/rob_engine.mbt` 為本專案直接透過 `moon run cmd/main` 編譯並轉譯產出的開箱即用函式庫，包含 7 個跨領域公開函式：
- `@rob_engine.safe_control_step(rf, u_nom, lf, lg, h)`
- `@rob_engine.verify_trit_and_stl(rf, a, b, sig)`
- `@rob_engine.check_gain_and_contraction(rf, g1, g2, lip_l)`
- `@rob_engine.check_info_dpi(rf, j_xy, j_xz)`
- `@rob_engine.check_lyap_posdef_and_roa(rf, p, x, level_c)`
- `@rob_engine.calibrate_conformal(rf, scores, alpha)`
- `@rob_engine.eval_causal_cf(rf, model, obs, do_val)`
