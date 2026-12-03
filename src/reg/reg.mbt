///|
/// 16 種 RoB 儲存器編號，一對一對應 x86-64 GPR (RAX..R15) 與 SIMD (YMM0..YMM15)
#derive(Eq, Debug)
pub(all) enum RegId {
  R0
  R1
  R2
  R3
  R4
  R5
  R6
  R7
  R8
  R9
  R10
  R11
  R12
  R13
  R14
  R15
}

///|
#derive(Eq, Debug)
pub(all) enum AbiKind {
  CallerSaved
  CalleeSaved
  StackPointer
}

///|
#derive(Eq, Debug)
pub(all) struct RegSpec {
  id : RegId
  index : Int32
  alias_name : String
  x86_gpr : String
  x86_simd : String
  abi : AbiKind
  role : String
}

///|
/// 17 大高等數學與形式化領域
#derive(Eq, Debug)
pub(all) enum Domain {
  MultiValuedLogic // 01: 多三值或多值邏輯
  StateTransition // 02: 狀態轉變或換
  ConditionalEntropy // 03: 條件熵
  UndecidableBoundary // 04: 不可判定邊界
  OptimalFeasibleRegion // 05: 最佳可行域
  MutualInformation // 06: 互資訊
  LyapunovFunction // 07: 李雅普諾夫函數
  ControlBarrierFunction // 08: CBF
  HInfSmallGain // 09: H_inf 控制與小增益定理
  TemporalLogic // 10: 時態邏輯
  ReachabilityAnalysis // 11: 可達性分析
  Reachability // 12: 可達性
  Invariants // 13: 不變量
  LipschitzContinuity // 14: Lipschitz 連續性
  CoverageSelectiveRisk // 15: 覆蓋率與選擇性風險
  DependentRefinementTypes // 16: 依賴型別與精煉型別
  StructuralEquations // 17: 結構方程
}

///|
/// 85 種 RoB 語法構造之靜態規格（含精確參數數量界限與專屬 @rt 函式對映）
#derive(Eq, Debug)
pub(all) struct SyntaxSpec {
  id : Int32 // 1..85
  code : String // "G01".."G85"
  keyword : String
  domain : Domain
  primary_reg : RegId
  aux_reg : RegId
  min_args : Int32
  max_args : Int32
  rt_fn : String // 對應 @rt 中的專屬真實數學原語名稱
  x86_hint : String
  math_desc : String
  zero_cost_erased : Bool
}

///|
pub fn reg_index(r : RegId) -> Int32 {
  match r {
    R0 => 0
    R1 => 1
    R2 => 2
    R3 => 3
    R4 => 4
    R5 => 5
    R6 => 6
    R7 => 7
    R8 => 8
    R9 => 9
    R10 => 10
    R11 => 11
    R12 => 12
    R13 => 13
    R14 => 14
    R15 => 15
  }
}

///|
pub fn all_regs() -> Array[RegSpec] {
  [
    {
      id: R0,
      index: 0,
      alias_name: "@acc",
      x86_gpr: "RAX",
      x86_simd: "YMM0",
      abi: CallerSaved,
      role: "主累加器、回傳值、目標極值與魯棒度歸約",
    },
    {
      id: R1,
      index: 1,
      alias_name: "@trit",
      x86_gpr: "RBX",
      x86_simd: "YMM1",
      abi: CalleeSaved,
      role: "多值/三值雙位元平面、無分支邏輯遮罩與守衛旗標",
    },
    {
      id: R2,
      index: 2,
      alias_name: "@cnt",
      x86_gpr: "RCX",
      x86_simd: "YMM2",
      abi: CallerSaved,
      role: "時態步進計數、環形緩衝移位與駐留時間計數",
    },
    {
      id: R3,
      index: 3,
      alias_name: "@ent",
      x86_gpr: "RDX",
      x86_simd: "YMM3",
      abi: CallerSaved,
      role: "熵與資訊論乘加累積（條件熵、互資訊、KL散度）",
    },
    {
      id: R4,
      index: 4,
      alias_name: "@src",
      x86_gpr: "RSI",
      x86_simd: "YMM4",
      abi: CallerSaved,
      role: "來源狀態向量、分佈查表、後向可達前驅與區域Jacobian",
    },
    {
      id: R5,
      index: 5,
      alias_name: "@dst",
      x86_gpr: "RDI",
      x86_simd: "YMM5",
      abi: CallerSaved,
      role: "次態輸出、雙緩衝翻轉、前向可達前沿與壓縮輸出",
    },
    {
      id: R6,
      index: 6,
      alias_name: "@frm",
      x86_gpr: "RBP",
      x86_simd: "YMM6",
      abi: CalleeSaved,
      role: "不變量框架基底、不動點狀態快照與幽靈擦除錨點",
    },
    {
      id: R7,
      index: 7,
      alias_name: "@stk",
      x86_gpr: "RSP",
      x86_simd: "YMM7",
      abi: StackPointer,
      role: "依賴/精煉型別驗證堆疊、證明見證框架與維度契約",
    },
    {
      id: R8,
      index: 8,
      alias_name: "@bnd",
      x86_gpr: "R8",
      x86_simd: "YMM8",
      abi: CallerSaved,
      role: "不可判定邊界燃料、半判定標籤、預言機與週期截斷",
    },
    {
      id: R9,
      index: 9,
      alias_name: "@opt",
      x86_gpr: "R9",
      x86_simd: "YMM9",
      abi: CallerSaved,
      role: "最佳可行域多面體、KKT殘差、活躍集遮罩與Nagumo邊界",
    },
    {
      id: R10,
      index: 10,
      alias_name: "@lyap",
      x86_gpr: "R10",
      x86_simd: "YMM10",
      abi: CallerSaved,
      role: "李雅普諾夫能量V(x)、李導數Vdot(x)、正定性與吸引域ROA",
    },
    {
      id: R11,
      index: 11,
      alias_name: "@cbf",
      x86_gpr: "R11",
      x86_simd: "YMM11",
      abi: CallerSaved,
      role: "控制屏障h(x)、李導數Lf/Lg、Class-K、CBF-QP與避障",
    },
    {
      id: R12,
      index: 12,
      alias_name: "@gain",
      x86_gpr: "R12",
      x86_simd: "YMM12",
      abi: CalleeSaved,
      role: "H_inf範數、L2增益、Riccati、小增益乘積與Lipschitz譜範數",
    },
    {
      id: R13,
      index: 13,
      alias_name: "@reach",
      x86_gpr: "R13",
      x86_simd: "YMM13",
      abi: CalleeSaved,
      role: "Zonotope、區間算術、閔可夫斯基和、流管與受控可達",
    },
    {
      id: R14,
      index: 14,
      alias_name: "@risk",
      x86_gpr: "R14",
      x86_simd: "YMM14",
      abi: CalleeSaved,
      role: "順應校準分位數、覆蓋率、選擇性棄權、選擇性風險與RCPS",
    },
    {
      id: R15,
      index: 15,
      alias_name: "@scm",
      x86_gpr: "R15",
      x86_simd: "YMM15",
      abi: CalleeSaved,
      role: "結構因果模型DAG、結構方程、do干預手術、反事實與後門調整",
    },
  ]
}

///|
pub fn get_reg_spec(r : RegId) -> RegSpec {
  all_regs()[reg_index(r)]
}

///|
pub fn reg_field_name(r : RegId) -> String {
  match r {
    R0 => "r0_acc"
    R1 => "r1_trit"
    R2 => "r2_cnt"
    R3 => "r3_ent"
    R4 => "r4_src"
    R5 => "r5_dst"
    R6 => "r6_frm"
    R7 => "r7_stk"
    R8 => "r8_bnd"
    R9 => "r9_opt"
    R10 => "r10_lyap"
    R11 => "r11_cbf"
    R12 => "r12_gain"
    R13 => "r13_reach"
    R14 => "r14_risk"
    R15 => "r15_scm"
  }
}

///|
pub fn lookup_reg_alias(name : String) -> RegId? {
  match name {
    "@r0" | "@acc" | "@rax" => Some(R0)
    "@r1" | "@trit" | "@rbx" => Some(R1)
    "@r2" | "@cnt" | "@rcx" => Some(R2)
    "@r3" | "@ent" | "@rdx" => Some(R3)
    "@r4" | "@src" | "@rsi" => Some(R4)
    "@r5" | "@dst" | "@rdi" => Some(R5)
    "@r6" | "@frm" | "@rbp" => Some(R6)
    "@r7" | "@stk" | "@rsp" => Some(R7)
    "@r8" | "@bnd" => Some(R8)
    "@r9" | "@opt" => Some(R9)
    "@r10" | "@lyap" => Some(R10)
    "@r11" | "@cbf" => Some(R11)
    "@r12" | "@gain" => Some(R12)
    "@r13" | "@reach" => Some(R13)
    "@r14" | "@risk" => Some(R14)
    "@r15" | "@scm" => Some(R15)
    _ => None
  }
}

///|
fn mk(
  id : Int32,
  code : String,
  keyword : String,
  domain : Domain,
  primary_reg : RegId,
  aux_reg : RegId,
  min_args : Int32,
  max_args : Int32,
  rt_fn : String,
  x86_hint : String,
  math_desc : String,
  zero_cost_erased~ : Bool = false,
) -> SyntaxSpec {
  {
    id,
    code,
    keyword,
    domain,
    primary_reg,
    aux_reg,
    min_args,
    max_args,
    rt_fn,
    x86_hint,
    math_desc,
    zero_cost_erased,
  }
}

///|
/// 全部 17 大領域 × 5 = 85 種 RoB 語法權威定義表（每一種皆對應專屬 @rt 真實原語）
pub fn all_specs() -> Array[SyntaxSpec] {
  [
    // 01: 多三值或多值邏輯 (G01-G05)
    mk(
      1,
      "G01",
      "trit",
      MultiValuedLogic,
      R1,
      R0,
      1,
      1,
      "trit_new",
      "MOV dual-bitplane (pos,neg)",
      "Kleene K3 / Belnap B4 雙位元平面多值字面",
    ),
    mk(
      2,
      "G02",
      "kand",
      MultiValuedLogic,
      R1,
      R4,
      2,
      2,
      "trit_kand",
      "AND/OR branchless dual-plane",
      "Kleene/Belnap 無分支合取/析取",
    ),
    mk(
      3,
      "G03",
      "luka",
      MultiValuedLogic,
      R0,
      R1,
      2,
      2,
      "trit_luka",
      "VSUBSD + VMINSD clamp [0,1]",
      "Łukasiewicz 連續多值蘊涵 min(1, 1-x+y)",
    ),
    mk(
      4,
      "G04",
      "kquant",
      MultiValuedLogic,
      R1,
      R2,
      2,
      2,
      "trit_quant",
      "dual-plane horizontal bit-fold",
      "多值全稱/存在量詞摺疊",
    ),
    mk(
      5,
      "G05",
      "tgate",
      MultiValuedLogic,
      R1,
      R0,
      4,
      4,
      "trit_gate",
      "CMOVZ/CMOVNZ 4-way branchless",
      "多值路由閘門 (T/F/U/B 分流)",
    ),
    // 02: 狀態轉變或換 (G06-G10)
    mk(
      6,
      "G06",
      "state",
      StateTransition,
      R4,
      R6,
      1,
      2,
      "state_new",
      "align(64) state buffer init",
      "對齊狀態向量與雙緩衝結構宣告",
    ),
    mk(
      7,
      "G07",
      "trans",
      StateTransition,
      R5,
      R4,
      3,
      4,
      "state_trans_linear",
      "VFMADD231PD x_{k+1}=Ax+Bu",
      "離散線性/仿射狀態轉移",
    ),
    mk(
      8,
      "G08",
      "switch",
      StateTransition,
      R2,
      R4,
      3,
      3,
      "state_switch_dwell",
      "CMP/CMOVAE dwell-time switch",
      "混合系統駐留時間模式切換",
    ),
    mk(
      9,
      "G09",
      "guard",
      StateTransition,
      R1,
      R4,
      2,
      2,
      "state_guard_zcross",
      "VCOMISD zero-crossing detect",
      "零越守衛面檢測與觸發",
    ),
    mk(
      10,
      "G10",
      "reset",
      StateTransition,
      R5,
      R4,
      2,
      2,
      "state_reset_swap",
      "XCHG double-buffer swap",
      "狀態重置映射與雙緩衝交換",
    ),
    // 03: 條件熵 (G11-G15)
    mk(
      11,
      "G11",
      "dist",
      ConditionalEntropy,
      R4,
      R3,
      1,
      1,
      "dist_new",
      "normalize simplex LUT",
      "離散機率分佈宣告與單純形正規化",
    ),
    mk(
      12,
      "G12",
      "cent",
      ConditionalEntropy,
      R3,
      R4,
      1,
      1,
      "cond_entropy",
      "log2 + FMA H(Y|X)",
      "條件熵 H(Y|X) = -sum p(x,y) log2 p(y|x)",
    ),
    mk(
      13,
      "G13",
      "jdist",
      ConditionalEntropy,
      R3,
      R4,
      3,
      3,
      "joint_dist_new",
      "row-major normalize marginal",
      "聯合機率分佈張量構造",
    ),
    mk(
      14,
      "G14",
      "kl_div",
      ConditionalEntropy,
      R3,
      R0,
      2,
      2,
      "kl_divergence",
      "fused log2(p/q) + support check",
      "KL 散度 D_KL(P || Q)（含支撐集檢查）",
    ),
    mk(
      15,
      "G15",
      "chain_h",
      ConditionalEntropy,
      R0,
      R3,
      1,
      1,
      "entropy_chain_verify",
      "Neumaier sum |H(X,Y)-H(X)-H(Y|X)|",
      "熵鏈式法則驗證與誤差界",
    ),
    // 04: 不可判定邊界 (G16-G20)
    mk(
      16,
      "G16",
      "fuel",
      UndecidableBoundary,
      R8,
      R2,
      1,
      2,
      "fuel_new",
      "DEC R8 + JZ bounded fuel",
      "有界資源燃料計數與強制耗盡",
    ),
    mk(
      17,
      "G17",
      "semi",
      UndecidableBoundary,
      R8,
      R1,
      2,
      2,
      "semi_decide",
      "3-state Proven/Refuted/Unknown",
      "有界半可判定驗證器",
    ),
    mk(
      18,
      "G18",
      "oracle",
      UndecidableBoundary,
      R8,
      R7,
      2,
      2,
      "oracle_query",
      "indirect CALL + budget barrier",
      "預言機查詢邊界與預算扣減",
    ),
    mk(
      19,
      "G19",
      "rice_cut",
      UndecidableBoundary,
      R8,
      R13,
      2,
      2,
      "rice_overapprox",
      "static downgrade to sound approx",
      "Rice 語義切面降級為健全過近似",
    ),
    mk(
      20,
      "G20",
      "timeout_bound",
      UndecidableBoundary,
      R8,
      R2,
      2,
      2,
      "timeout_check",
      "step/cycle cap enforcement",
      "確定性步數/週期上界截斷",
    ),
    // 05: 最佳可行域 (G21-G25)
    mk(
      21,
      "G21",
      "polytope",
      OptimalFeasibleRegion,
      R9,
      R4,
      2,
      2,
      "polytope_new",
      "AVX2 Ax<=b halfspace table",
      "凸多面體可行域 {x | Ax <= b}",
    ),
    mk(
      22,
      "G22",
      "feasible",
      OptimalFeasibleRegion,
      R9,
      R5,
      3,
      3,
      "polytope_project",
      "alternating halfspace projection",
      "可行性驗證與多面體交替投影",
    ),
    mk(
      23,
      "G23",
      "objmin",
      OptimalFeasibleRegion,
      R0,
      R9,
      5,
      5,
      "polytope_pgd_min",
      "projected gradient descent",
      "多面體約束二次目標投影梯度求解",
    ),
    mk(
      24,
      "G24",
      "kkt",
      OptimalFeasibleRegion,
      R9,
      R0,
      5,
      5,
      "kkt_verify",
      "4-condition KKT residual check",
      "KKT 原/對偶可行、互補鬆弛與平穩性認證",
    ),
    mk(
      25,
      "G25",
      "active_set",
      OptimalFeasibleRegion,
      R9,
      R1,
      3,
      3,
      "active_set_mask",
      "UInt64 bitmask POPCNT/TZCNT",
      "64-bit 活躍約束集合位元遮罩",
    ),
    // 06: 互資訊 (G26-G30)
    mk(
      26,
      "G26",
      "mi",
      MutualInformation,
      R3,
      R0,
      1,
      1,
      "mutual_info",
      "fused H(X)+H(Y)-H(X,Y)",
      "互資訊 I(X;Y) 精確計算",
    ),
    mk(
      27,
      "G27",
      "cmi",
      MutualInformation,
      R3,
      R4,
      1,
      1,
      "cond_mutual_info",
      "3D conditioned joint entropy",
      "條件互資訊 I(X;Y|Z)",
    ),
    mk(
      28,
      "G28",
      "dpi",
      MutualInformation,
      R0,
      R3,
      3,
      3,
      "dpi_verify",
      "UCOMISD I(X;Z) <= I(X;Y) + eps",
      "資料處理不等式認證",
    ),
    mk(
      29,
      "G29",
      "ib_opt",
      MutualInformation,
      R9,
      R3,
      3,
      3,
      "ib_lagrangian",
      "I(X;T) - beta * I(T;Y)",
      "資訊瓶頸拉格朗日目標評估",
    ),
    mk(
      30,
      "G30",
      "mine_est",
      MutualInformation,
      R4,
      R3,
      3,
      3,
      "mi_hist_estimate",
      "2D histogram binning + MI",
      "樣本直方圖互資訊估計器",
    ),
    // 07: 李雅普諾夫函數 (G31-G35)
    mk(
      31,
      "G31",
      "lyap",
      LyapunovFunction,
      R10,
      R4,
      2,
      2,
      "lyap_quad",
      "symmetric x^T P x FMA",
      "二次型李雅普諾夫能量 V(x)=x^T P x",
    ),
    mk(
      32,
      "G32",
      "ldot",
      LyapunovFunction,
      R10,
      R5,
      3,
      3,
      "lyap_dot_quad",
      "2*(Px)^T * f(x) dot",
      "沿軌跡李導數 Vdot(x) = grad(V)*f(x)",
    ),
    mk(
      33,
      "G33",
      "posdef",
      LyapunovFunction,
      R10,
      R6,
      1,
      1,
      "lyap_posdef_cholesky",
      "Cholesky L L^T = P check",
      "矩陣正定性 Cholesky 分解認證",
    ),
    mk(
      34,
      "G34",
      "decay",
      LyapunovFunction,
      R10,
      R0,
      4,
      4,
      "lyap_decay_verify",
      "Vdot <= -lambda * V check",
      "指數衰減穩定性認證",
    ),
    mk(
      35,
      "G35",
      "roa",
      LyapunovFunction,
      R10,
      R13,
      3,
      3,
      "lyap_in_roa",
      "V(x) <= c level-set check",
      "吸引域次水平集成員認證",
    ),
    // 08: CBF 控制屏障函數 (G36-G40)
    mk(
      36,
      "G36",
      "cbf",
      ControlBarrierFunction,
      R11,
      R4,
      2,
      2,
      "cbf_eval_ball",
      "R^2 - ||x-c||^2 signed dist",
      "安全屏障函數 h(x) >= 0 評估",
    ),
    mk(
      37,
      "G37",
      "lie_f",
      ControlBarrierFunction,
      R11,
      R4,
      2,
      2,
      "cbf_lie_f",
      "grad(h) * f(x) dot",
      "漂移項李導數 L_f h(x)",
    ),
    mk(
      38,
      "G38",
      "lie_g",
      ControlBarrierFunction,
      R11,
      R5,
      2,
      2,
      "cbf_lie_g",
      "grad(h)^T * G(x) row-vec",
      "控制項李導數向量 L_g h(x)",
    ),
    mk(
      39,
      "G39",
      "class_k",
      ControlBarrierFunction,
      R11,
      R0,
      2,
      3,
      "cbf_class_k",
      "odd monotone k*h + k3*h^3",
      "擴展 Class-K_inf 函數 alpha(h)",
    ),
    mk(
      40,
      "G40",
      "cbf_qp",
      ControlBarrierFunction,
      R11,
      R9,
      4,
      4,
      "cbf_qp_project",
      "multi-dim closed-form QP proj",
      "多維即時 CBF-QP 安全濾波閉式投影",
    ),
    // 09: H_inf 控制與小增益定理 (G41-G45)
    mk(
      41,
      "G41",
      "hinf_norm",
      HInfSmallGain,
      R12,
      R0,
      6,
      6,
      "hinf_norm_sweep",
      "freq-grid max singular value",
      "系統 H_inf 範數頻域奇異值掃描",
    ),
    mk(
      42,
      "G42",
      "l2_gain",
      HInfSmallGain,
      R12,
      R4,
      3,
      3,
      "l2_gain_verify",
      "||z||_2 <= gamma ||w||_2",
      "時域 L2 能量增益認證",
    ),
    mk(
      43,
      "G43",
      "riccati",
      HInfSmallGain,
      R12,
      R10,
      5,
      6,
      "solve_dare",
      "DARE matrix iteration + resid",
      "離散代數 Riccati 方程迭代求解",
    ),
    mk(
      44,
      "G44",
      "small_gain",
      HInfSmallGain,
      R12,
      R1,
      2,
      2,
      "small_gain_verify",
      "VMULSD + COMISD g1*g2 < 1",
      "小增益互連穩定性定理認證",
    ),
    mk(
      45,
      "G45",
      "loop_shape",
      HInfSmallGain,
      R5,
      R12,
      3,
      3,
      "biquad_filter",
      "Direct-Form II biquad IIR",
      "雙二階 IIR 迴路塑形濾波器",
    ),
    // 10: 時態邏輯 (G46-G50)
    mk(
      46,
      "G46",
      "always",
      TemporalLogic,
      R2,
      R0,
      4,
      4,
      "stl_always",
      "windowed min scan G[a,b]",
      "STL 有界全域算子 G[a,b] 魯棒度",
    ),
    mk(
      47,
      "G47",
      "eventually",
      TemporalLogic,
      R2,
      R0,
      4,
      4,
      "stl_eventually",
      "windowed max scan F[a,b]",
      "STL 有界最終算子 F[a,b] 魯棒度",
    ),
    mk(
      48,
      "G48",
      "until",
      TemporalLogic,
      R2,
      R1,
      5,
      5,
      "stl_until",
      "nested min/max U[a,b] scan",
      "STL 有界直到算子 U[a,b] 魯棒度",
    ),
    mk(
      49,
      "G49",
      "next_t",
      TemporalLogic,
      R2,
      R4,
      3,
      3,
      "stl_next",
      "ring-index shift X^k",
      "STL 時序移位算子 X^k",
    ),
    mk(
      50,
      "G50",
      "stl_rob",
      TemporalLogic,
      R0,
      R2,
      3,
      3,
      "stl_eval_formula",
      "recursive STL AST robustness",
      "遞迴訊號時態邏輯量化魯棒度",
    ),
    // 11: 可達性分析 (G51-G55)
    mk(
      51,
      "G51",
      "zono",
      ReachabilityAnalysis,
      R13,
      R4,
      2,
      2,
      "zono_new",
      "center + generator matrix",
      "Zonotope 集合 <c, G> 構造",
    ),
    mk(
      52,
      "G52",
      "interval",
      ReachabilityAnalysis,
      R13,
      R0,
      2,
      2,
      "interval_new",
      "strict outward-rounded [lo,hi]",
      "嚴格區間算術包絡構造",
    ),
    mk(
      53,
      "G53",
      "minkowski",
      ReachabilityAnalysis,
      R13,
      R5,
      2,
      2,
      "zono_minkowski",
      "c1+c2, concat(G1,G2)",
      "Zonotope 閔可夫斯基和 Z1 (+) Z2",
    ),
    mk(
      54,
      "G54",
      "flowpipe",
      ReachabilityAnalysis,
      R13,
      R2,
      5,
      5,
      "zono_flowpipe",
      "A*Z (+) bloat steps propagation",
      "離散/Taylor 線性流管多步推進",
    ),
    mk(
      55,
      "G55",
      "overapprox",
      ReachabilityAnalysis,
      R13,
      R9,
      2,
      2,
      "zono_reduce_box",
      "Girard L1 diagonal box reduce",
      "Zonotope 安全降階盒狀過度逼近",
    ),
    // 12: 可達性 (G56-G60)
    mk(
      56,
      "G56",
      "reach_fwd",
      Reachability,
      R5,
      R13,
      2,
      2,
      "graph_post",
      "UInt64 bitset Post(S)",
      "位元圖前向可達擴展 Post(S)",
    ),
    mk(
      57,
      "G57",
      "reach_bwd",
      Reachability,
      R4,
      R13,
      2,
      2,
      "graph_pre",
      "UInt64 bitset Pre(T)",
      "位元圖後向可達回溯 Pre(T)",
    ),
    mk(
      58,
      "G58",
      "fixpoint",
      Reachability,
      R6,
      R8,
      3,
      3,
      "graph_fixpoint_reach",
      "monotone lfp with fuel cap",
      "帶燃料保護之單調最小不動點可達集",
    ),
    mk(
      59,
      "G59",
      "avoid_set",
      Reachability,
      R11,
      R13,
      2,
      2,
      "bitset_avoid_check",
      "AND + non-zero witness extract",
      "不安全集空交檢驗與反例見證提取",
    ),
    mk(
      60,
      "G60",
      "ctrl_reach",
      Reachability,
      R13,
      R11,
      2,
      2,
      "graph_cpre",
      "exists-u forall-d CPre(T)",
      "受控前驅吸引子 CPre(T)",
    ),
    // 13: 不變量 (G61-G65)
    mk(
      61,
      "G61",
      "inv",
      Invariants,
      R6,
      R7,
      3,
      3,
      "inv_check_step",
      "P(x) => P(f(x)) step verify",
      "系統狀態正不變量單步驗證",
    ),
    mk(
      62,
      "G62",
      "loop_inv",
      Invariants,
      R6,
      R2,
      4,
      4,
      "loop_inv_verify",
      "init & preservation check",
      "迴圈不變量初始性與保持性驗證",
    ),
    mk(
      63,
      "G63",
      "induct",
      Invariants,
      R6,
      R2,
      3,
      3,
      "k_induction_verify",
      "k-step base + inductive step",
      "k-歸納法不變量證明驗證",
    ),
    mk(
      64,
      "G64",
      "pos_inv",
      Invariants,
      R9,
      R6,
      3,
      3,
      "nagumo_pos_inv",
      "boundary normal dot <= 0",
      "多面體正向不變 Nagumo 切錐條件",
    ),
    mk(
      65,
      "G65",
      "ghost",
      Invariants,
      R6,
      R7,
      1,
      1,
      "ghost_erased",
      "ZERO-COST ERASURE (0 instr)",
      "純邏輯證明幽靈變數（零指令擦除）",
      zero_cost_erased=true,
    ),
    // 14: Lipschitz 連續性 (G66-G70)
    mk(
      66,
      "G66",
      "lip_bound",
      LipschitzContinuity,
      R12,
      R0,
      4,
      4,
      "lip_verify_pair",
      "||f(x)-f(y)|| <= L||x-y||",
      "雙點 Lipschitz 契約與比值驗證",
    ),
    mk(
      67,
      "G67",
      "spec_norm",
      LipschitzContinuity,
      R12,
      R4,
      2,
      2,
      "spectral_norm",
      "power-iteration W^T W norm",
      "矩陣譜範數 ||W||_2 冪迭代求解",
    ),
    mk(
      68,
      "G68",
      "lip_comp",
      LipschitzContinuity,
      R0,
      R12,
      2,
      2,
      "lip_compose",
      "L_f * L_g strict non-neg",
      "合成函數 Lipschitz 上界",
    ),
    mk(
      69,
      "G69",
      "lip_local",
      LipschitzContinuity,
      R4,
      R13,
      1,
      1,
      "lip_local_inf_norm",
      "max row absolute sum ||J||_inf",
      "區域 Jacobian 無窮範數界限",
    ),
    mk(
      70,
      "G70",
      "contract",
      LipschitzContinuity,
      R5,
      R12,
      3,
      3,
      "banach_contract",
      "L<1 check + error bound L^k/(1-L)",
      "Banach 壓縮映射認證與誤差界",
    ),
    // 15: 覆蓋率與選擇性風險 (G71-G75)
    mk(
      71,
      "G71",
      "conformal",
      CoverageSelectiveRisk,
      R14,
      R4,
      2,
      2,
      "conformal_quantile",
      "finite-sample ceil((n+1)(1-a))/n",
      "Split Conformal 有限樣本分位數校準",
    ),
    mk(
      72,
      "G72",
      "coverage",
      CoverageSelectiveRisk,
      R14,
      R0,
      2,
      2,
      "empirical_coverage",
      "hit count / n coverage ratio",
      "經驗覆蓋率統計",
    ),
    mk(
      73,
      "G73",
      "abstain",
      CoverageSelectiveRisk,
      R14,
      R1,
      3,
      3,
      "selective_abstain",
      "threshold gate -> Accepted/Abstain",
      "選擇性棄權閘門",
    ),
    mk(
      74,
      "G74",
      "sel_risk",
      CoverageSelectiveRisk,
      R14,
      R0,
      2,
      2,
      "selective_risk",
      "sum(loss*g)/sum(g) + cov",
      "選擇性風險與覆蓋率聯合計算",
    ),
    mk(
      75,
      "G75",
      "rcps",
      CoverageSelectiveRisk,
      R14,
      R8,
      3,
      3,
      "rcps_hoeffding_ucb",
      "empirical risk + sqrt(ln(1/d)/2n)",
      "Hoeffding 上置信界 RCPS 風險校準",
    ),
    // 16: 依賴型別與精煉型別 (G76-G80)
    mk(
      76,
      "G76",
      "refine",
      DependentRefinementTypes,
      R7,
      R6,
      3,
      3,
      "refine_check",
      "predicate check -> Ok/Violation",
      "精煉子型別執行期/契約驗證",
    ),
    mk(
      77,
      "G77",
      "pi_type",
      DependentRefinementTypes,
      R7,
      R2,
      2,
      2,
      "pi_vec_make",
      "dependent length n == data.len",
      "依賴長度向量 Pi-Type 構造與認證",
    ),
    mk(
      78,
      "G78",
      "sigma_type",
      DependentRefinementTypes,
      R7,
      R6,
      3,
      3,
      "sigma_pack",
      "dependent pair (x, proof(x))",
      "依賴對偶 Sigma-Type 打包認證",
    ),
    mk(
      79,
      "G79",
      "witness",
      DependentRefinementTypes,
      R7,
      R6,
      1,
      1,
      "witness_erased",
      "ZERO-COST ERASURE (0 instr)",
      "精煉見證零成本擦除",
      zero_cost_erased=true,
    ),
    mk(
      80,
      "G80",
      "dim_vec",
      DependentRefinementTypes,
      R7,
      R4,
      2,
      2,
      "dim_matmul",
      "compile/run M*K x K*N check",
      "維度安全矩陣乘法（維度不合報錯）",
    ),
    // 17: 結構方程 (G81-G85)
    mk(
      81,
      "G81",
      "scm",
      StructuralEquations,
      R15,
      R4,
      1,
      1,
      "scm_topo_sort",
      "Kahn topo-sort + cycle detect",
      "結構因果模型 DAG 拓撲排序與環偵測",
    ),
    mk(
      82,
      "G82",
      "eq_struct",
      StructuralEquations,
      R15,
      R5,
      2,
      2,
      "scm_eval",
      "topo-ordered linear-SEM eval",
      "結構賦值方程依拓撲序前向求值",
    ),
    mk(
      83,
      "G83",
      "do_op",
      StructuralEquations,
      R15,
      R1,
      4,
      4,
      "scm_do_intervene",
      "graph surgery cut incoming edges",
      "Pearl do(X=x0) 圖手術干預求值",
    ),
    mk(
      84,
      "G84",
      "counterfact",
      StructuralEquations,
      R15,
      R4,
      5,
      5,
      "scm_counterfactual",
      "Abduction -> Action -> Prediction",
      "反事實三步驟完整推論",
    ),
    mk(
      85,
      "G85",
      "backdoor",
      StructuralEquations,
      R15,
      R3,
      3,
      3,
      "scm_backdoor_adjust",
      "sum_z P(Y|X=x,z) * P(z)",
      "後門調整公式消除混淆偏誤",
    ),
  ]
}

///|
pub fn lookup_keyword(kw : String) -> SyntaxSpec? {
  let normalized = if kw == "kor" { "kand" } else { kw }
  for spec in all_specs() {
    if spec.keyword == normalized {
      return Some(spec)
    }
  }
  None
}

///|
pub fn lookup_spec_by_id(id : Int32) -> SyntaxSpec? {
  if id >= 1 && id <= 85 {
    Some(all_specs()[id - 1])
  } else {
    None
  }
}

///|
pub fn reg_allocation_counts() -> Array[(RegId, Int32)] {
  let counts = Array::make(16, 0)
  for spec in all_specs() {
    let idx = reg_index(spec.primary_reg)
    counts[idx] = counts[idx] + 1
  }
  let regs = all_regs()
  let result : Array[(RegId, Int32)] = []
  for i = 0; i < 16; i = i + 1 {
    result.push((regs[i].id, counts[i]))
  }
  result
}
