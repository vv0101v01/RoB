# RoB eDSL 語言事前規劃與編譯器架構規格書

> **語言名稱**：**RoB**（Register-oriented & Formal-Bound eDSL）  
> **目標宿主與轉譯目標**：MoonBit（v1.0.0-rc1+ 最新穩定工具鏈）  
> **底層硬體最佳化目標**：x86-64 Assembly（System V AMD64 ABI、AVX2/FMA、BMI2/POPCNT 無分支管線）  
> **設計宗旨**：讓開發者在建構高等數學定理庫、形式化驗證算法庫與即時控制/因果演算法引擎時，以簡潔直覺的高階數學語法描述複雜邏輯，並由編譯器自動綁定 16 種硬體儲存器與 x86-64 最佳化指令模式，經中端轉譯器輸出高效能、強型別之 MoonBit 原碼。

---

## 一、系統總覽與編譯管線架構

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         RoB Source (.rob)                               │
│    17 大數學領域 × 5 = 85 種語法構造 + 顯式/自動 16 儲存器綁定 (@r0..@r15)  │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  [1] Lexer (src/lexer)                                                  │
│      • 詞法掃描器：識別 85 語法關鍵字、數學符號、16 儲存器標籤 (@acc..@scm)  │
│      • 精確行列號追蹤 (Span: line, col, start, end)                      │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  [2] AST Tree (src/ast)                                                 │
│      • 強型別語法樹：Program / Decl / Stmt / Expr / TypeExpr             │
│      • 85 種語法專屬構件節點 (ConstructKind + Domain + SpecId G01..G85)  │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  [3] Frontend Compiler (src/frontend)                                   │
│      • Recursive-Descent Parser + Pratt Expression Parser               │
│      • Register Allocator & ABI Checker (16 儲存器綁定與生命週期衝突檢測)  │
│      • Refinement/Invariant/Fuel 靜態檢查器 + 零成本幽靈擦除標記           │
│      • 降階產生 RoB-IR (附帶 x86-64 指令提示與暫存器配置表)               │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  [4] Midend Transpiler (src/midend)                                     │
│      • 目標：可編譯執行之 MoonBit 原碼 (.mbt)                             │
│      • 自動生成 16 儲存器組結構 (RegFile16)、x86-64 降階註記與數學原語     │
│      • 保留精煉不變量斷言、無分支三值算術與 SIMD 區塊對齊結構              │
└───────────────────────────────────┬─────────────────────────────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  [5] MoonBit Toolchain (moonc v1.0.0-rc1+) / 未來 x86-64 後端對接        │
│      • moon check / moon test / moon build                              │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 二、16 種儲存器架構設計（對應 x86-64 硬體）

RoB 將 x86-64 的 16 個 64-bit 通用暫存器（GPR）與 16 個 SIMD 向量暫存器（XMM/YMM0–15）統一抽象為 **16 種語義化儲存器（`R0`–`R15`）**。每一個儲存器同時對應一個純量暫存器與一個配對向量通道，並遵循 System V AMD64 ABI 的 Caller-saved / Callee-saved 規範以最小化函數呼叫溢寫（register spilling）。

| ID | RoB 符號 | x86-64 GPR | SIMD 配對 | ABI 屬性 | 語義角色與硬體最佳化定位 | 分配語法數 |
|---|---|---|---|---|---|---|
| `R0` | `@acc` | `RAX` | `YMM0` | Caller-saved | 主累加器、主回傳值、目標極值與魯棒度歸約 | **6** |
| `R1` | `@trit` | `RBX` | `YMM1` | Callee-saved | 多值/三值位元平面（正/負雙位元組）、無分支邏輯遮罩與守衛旗標 | **5** |
| `R2` | `@cnt` | `RCX` | `YMM2` | Caller-saved | 時態步進計數、環形緩衝移位、駐留時間 (Dwell-Time) 計數 | **5** |
| `R3` | `@ent` | `RDX` | `YMM3` | Caller-saved | 熵與資訊論乘加高位、$H(Y\|X)$、$I(X;Y)$、KL 散度累積 | **5** |
| `R4` | `@src` | `RSI` | `YMM4` | Caller-saved | 來源狀態向量 $x_k$、分佈查表來源、反向可達前驅、區域 Jacobian | **5** |
| `R5` | `@dst` | `RDI` | `YMM5` | Caller-saved | 目標次態 $x_{k+1}$、雙緩衝翻轉輸出、前向可達前沿、壓縮迭代輸出 | **5** |
| `R6` | `@frm` | `RBP` | `YMM6` | Callee-saved | 不變量框架基底、不動點狀態快照、幽靈擦除錨點 | **5** |
| `R7` | `@stk` | `RSP` | `YMM7` | Stack Ptr | 依賴/精煉型別驗證堆疊、證明見證框架、編譯期維度契約 | **5** |
| `R8` | `@bnd` | `R8` | `YMM8` | Caller-saved | 不可判定邊界燃料 (Fuel)、半判定旗標、預言機屏障、`RDTSC` 截斷 | **5** |
| `R9` | `@opt` | `R9` | `YMM9` | Caller-saved | 最佳可行域多面體、KKT 殘差、活躍集位元遮罩、Nagumo 邊界 | **6** |
| `R10` | `@lyap` | `R10` | `YMM10` | Caller-saved | 李雅普諾夫能量 $V(x)$、李導數 $\dot{V}(x)$、正定性與吸引域 ROA | **5** |
| `R11` | `@cbf` | `R11` | `YMM11` | Caller-saved | 控制屏障 $h(x)$、$L_f h$、$L_g h$、Class-$\mathcal{K}$、QP 安全濾波、避障 | **6** |
| `R12` | `@gain` | `R12` | `YMM12` | Callee-saved | $H_\infty$ 範數、$L_2$ 增益、ARE、小增益乘積、Lipschitz 與譜範數 | **6** |
| `R13` | `@reach` | `R13` | `YMM13` | Callee-saved | Zonotope、區間包絡、閔可夫斯基和、流管、過度逼近、受控可達 | **6** |
| `R14` | `@risk` | `R14` | `YMM14` | Callee-saved | 順應校準分位數、經驗覆蓋率、選擇性棄權閘門、選擇性風險與 RCPS | **5** |
| `R15` | `@scm` | `R15` | `YMM15` | Callee-saved | 結構因果模型 DAG、結構方程、$\text{do}$ 干預手術、反事實與後門調整 | **5** |

> **負載均衡校驗**：5 個儲存器各配置 6 種語法（30）＋ 11 個儲存器各配置 5 種語法（55）＝ **85 種語法**（標準差 $< 0.48$），確保無暫存器熱點且 Caller/Callee 保護成本最小化。

---

## 三、17 大數學領域 × 5 = 85 種完整語法規格與儲存器分配

### 領域 01：多三值或多值邏輯（Multi-Valued / Ternary Logic）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G01` | `trit` | `trit x = T \| F \| U \| B;` | `R1 (@trit)` | `R0 (@acc)` | 雙位元正負平面編碼 `(hi, lo)` 存入單一 GPR | Kleene $K_3$ / Belnap $B_4$ 多值字面 |
| `G02` | `kand` | `kand(a, b)` / `kor(a, b)` | `R1 (@trit)` | `R4 (@src)` | `PAND`/`POR`/`VPAND` 無分支位元邏輯 | Kleene/Belnap 強三值合取與析取 |
| `G03` | `luka` | `luka(x, y)` | `R0 (@acc)` | `R1 (@trit)` | `VSUBSD` + `VMINSD` 單管線無分支 | Łukasiewicz 連續蘊涵 $\min(1, 1-x+y)$ |
| `G04` | `kquant` | `kquant(all\|any, vec)` | `R1 (@trit)` | `R2 (@cnt)` | `VPMINUB`/`VPMAXUB` SIMD 水平規約 | 多值全稱/存在量詞摺疊 |
| `G05` | `tgate` | `tgate(cond, t_v, f_v, u_v)` | `R1 (@trit)` | `R0 (@acc)` | `CMOVZ`/`CMOVNZ` 消除分支錯預測 | 三值多工閘門（含不確定態路由） |

### 領域 02：狀態轉變或換（State Transition / Switching Systems）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G06` | `state` | `state S[n] align 64 { ... }` | `R4 (@src)` | `R6 (@frm)` | 64B 快取行對齊、`VMOVAPD` 向量載入 | 連續/離散狀態向量定義 |
| `G07` | `trans` | `trans x' = f(x, u);` | `R5 (@dst)` | `R4 (@src)` | `VFMADD231PD` 融合乘加更新次態 | 離散映射或微分流狀態轉移 |
| `G08` | `switch` | `switch mode dwell >= tau { ... }` | `R2 (@cnt)` | `R4 (@src)` | 跳躍表 + `CMP`/`CMOVAE` 駐留時間檢查 | 混合系統模式切換與最小駐留時間 |
| `G09` | `guard` | `guard g(x) >= 0 -> evt;` | `R1 (@trit)` | `R4 (@src)` | `VCOMISD` + `SETcc` 零越檢出遮罩 | 切換守衛表面與觸發條件 |
| `G10` | `reset` | `reset x <- R(x);` | `R5 (@dst)` | `R4 (@src)` | `XCHG` 雙緩衝指標翻轉（零拷貝） | 狀態重置映射與原子緩衝交換 |

### 領域 03：條件熵（Conditional Entropy）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G11` | `dist` | `dist P[k] = ...;` | `R4 (@src)` | `R3 (@ent)` | 32B/64B 對齊機率查表 + `PREFETCHT0` | 離散/直方圖機率分佈宣告 |
| `G12` | `cent` | `cent(Y \| X)` | `R3 (@ent)` | `R4 (@src)` | SIMD `log2` 多項式逼近 + `VFMADD231PD` | 條件熵 $H(Y\|X)=-\sum p(x,y)\log p(y\|x)$ |
| `G13` | `jdist` | `jdist(X, Y)` | `R3 (@ent)` | `R4 (@src)` | `VHADDPD` 邊際化 + `VDIVPD` 正規化 | 聯合機率分佈與邊際展開 |
| `G14` | `kl_div` | `kl_div(P \|\| Q)` | `R3 (@ent)` | `R0 (@acc)` | 融合對數差 + `VMAXPD` $\epsilon$ 防下溢保護 | KL 散度 / 條件交叉熵 |
| `G15` | `chain_h` | `chain_h(X, Y)` | `R0 (@acc)` | `R3 (@ent)` | Neumaier/Kahan 補償浮點累加 | 熵鏈式法則 $H(X,Y)=H(X)+H(Y\|X)$ |

### 領域 04：不可判定邊界（Undecidable Boundary）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G16` | `fuel` | `fuel(N) { ... }` | `R8 (@bnd)` | `R2 (@cnt)` | `DEC R8` + `JZ` 單週期資源燃料遞減 | 有界步數強制終止裝飾器 |
| `G17` | `semi` | `semi check(P)` | `R8 (@bnd)` | `R1 (@trit)` | 三態標籤 `Verified/Unknown/Timeout` | 半可判定驗證算子 |
| `G18` | `oracle` | `oracle query(sig)` | `R8 (@bnd)` | `R7 (@stk)` | 間接跳轉表 `CALL [rel oracle]` + 暫存器屏障 | 預言機契約隔離不可判定子句 |
| `G19` | `rice_cut` | `rice_cut(prop) fallback approx;` | `R8 (@bnd)` | `R13 (@reach)` | 編譯期靜態降級為健全過度逼近 (Sound Over-Approx) | Rice 定理語義不可判定切面保護 |
| `G20` | `timeout_bound` | `timeout_bound(cycles) { ... }` | `R8 (@bnd)` | `R2 (@cnt)` | `RDTSC` 硬體時間戳週期上界斷言 | 硬體確定性最壞執行時間界限 (WCET) |

### 領域 05：最佳可行域（Optimal Feasible Region）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G21` | `polytope` | `polytope P = { A * x <= b };` | `R9 (@opt)` | `R4 (@src)` | AVX2 區塊化矩陣-向量乘 `VFMADD231PD` | 凸多面體可行域表示 |
| `G22` | `feasible` | `feasible(x, P)` | `R9 (@opt)` | `R5 (@dst)` | `VMINPD`/`VMAXPD` 向量化可行域投影 | 可行性檢核與歐氏投影 $\Pi_P(x)$ |
| `G23` | `objmin` | `objmin(f, x in P)` | `R0 (@acc)` | `R9 (@opt)` | SIMD 目標內積與對偶間隙極小化 | 凸/線性最佳化目標求解 |
| `G24` | `kkt` | `kkt(f, g, h, lambda)` | `R9 (@opt)` | `R0 (@acc)` | 向量殘差範數 `VFMADD` + `VSQRTSD` | KKT 一階最優性與互補鬆弛認證 |
| `G25` | `active_set` | `active_set(P, x)` | `R9 (@opt)` | `R1 (@trit)` | `POPCNT`/`TZCNT`/`BTS` 64-bit 活躍集遮罩 | 活躍約束集合位元維護 |

### 領域 06：互資訊（Mutual Information）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G26` | `mi` | `mi(X; Y)` | `R3 (@ent)` | `R0 (@acc)` | 單遍掃描融合邊際熵與條件熵 | 互資訊 $I(X;Y)=H(X)-H(X\|Y)$ |
| `G27` | `cmi` | `cmi(X; Y \| Z)` | `R3 (@ent)` | `R4 (@src)` | 3D 分塊快取友善步進累積 | 條件互資訊 $I(X;Y\|Z)$ |
| `G28` | `dpi` | `dpi(X -> Y -> Z)` | `R0 (@acc)` | `R3 (@ent)` | `UCOMISD` 帶浮點容差 $\epsilon$ 單調斷言 | 資料處理不等式 $I(X;Z) \le I(X;Y)$ |
| `G29` | `ib_opt` | `ib_opt(X, Y, T, beta)` | `R9 (@opt)` | `R3 (@ent)` | `VFMADD231PD` 權重迭代最佳化 | 資訊瓶頸目標 $\min I(X;T)-\beta I(T;Y)$ |
| `G30` | `mine_est` | `mine_est(samples_x, samples_y)` | `R4 (@src)` | `R3 (@ent)` | SIMD 分箱直方圖 + 數值穩定 log-sum-exp | 互資訊神經/直方圖下界估計器 |

### 領域 07：李雅普諾夫函數（Lyapunov Function）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G31` | `lyap` | `lyap V(x) = x^T * P * x;` | `R10 (@lyap)` | `R4 (@src)` | 對稱二次型 AVX2 FMA 展開 | 李雅普諾夫能量函數 $V(x)$ |
| `G32` | `ldot` | `ldot(V, f, x)` | `R10 (@lyap)` | `R5 (@dst)` | 梯度與流場內積 `VFMADD231PD` | 沿軌跡時間導數 $\dot{V}(x)=\nabla V\cdot f(x)$ |
| `G33` | `posdef` | `posdef(P)` | `R10 (@lyap)` | `R6 (@frm)` | 區塊化 Cholesky 分解 + `VSQRTSD` | 正定性驗證 $P \succ 0$ |
| `G34` | `decay` | `decay(V, f, lambda)` | `R10 (@lyap)` | `R0 (@acc)` | `VFNMADD231SD` + `COMISD` | 指數衰減認證 $\dot{V}(x) \le -\lambda V(x)$ |
| `G35` | `roa` | `roa(V, c)` | `R10 (@lyap)` | `R13 (@reach)` | SIMD 批次等位面遮罩 `VCMPPD` | 吸引域次水平集 $\{x \mid V(x) \le c\}$ |

### 領域 08：控制屏障函數 CBF（Control Barrier Function）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G36` | `cbf` | `cbf h(x) >= 0;` | `R11 (@cbf)` | `R4 (@src)` | 向量化有號距離場評估 | 安全集合屏障函數 $\mathcal{C}=\{x \mid h(x)\ge 0\}$ |
| `G37` | `lie_f` | `lie_f(h, f, x)` | `R11 (@cbf)` | `R4 (@src)` | `VFMADD231PD` 漂移李導數 | $L_f h(x) = \nabla h(x)\cdot f(x)$ |
| `G38` | `lie_g` | `lie_g(h, g, x)` | `R11 (@cbf)` | `R5 (@dst)` | 控制輸入矩陣列向量 SIMD 內積 | $L_g h(x) = \nabla h(x)\cdot g(x)$ |
| `G39` | `class_k` | `class_k(alpha, h)` | `R11 (@cbf)` | `R0 (@acc)` | 無分支單調多項式 `VFMADD` + `VMAXSD` | 擴展 Class-$\mathcal{K}_\infty$ 函數 $\alpha(h)$ |
| `G40` | `cbf_qp` | `cbf_qp(u_nom, Lf, Lg, ah)` | `R11 (@cbf)` | `R9 (@opt)` | 單約束閉式解析投影（零迴圈 `VDIVSD`） | 即時 CBF-QP 安全濾波控制律 |

### 領域 09：$H_\infty$ 控制與小增益定理（$H_\infty$ Control & Small-Gain Theorem）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G41` | `hinf_norm` | `hinf_norm(G, omega)` | `R12 (@gain)` | `R0 (@acc)` | 複數 SIMD 乘法 + 冪迭代求最大奇異值 | $\|G\|_\infty = \sup_\omega \bar{\sigma}(G(j\omega))$ |
| `G42` | `l2_gain` | `l2_gain(z, w, gamma)` | `R12 (@gain)` | `R4 (@src)` | 能量積分滑動累加 `VFMADD231PD` | $L_2$-增益抑制 $\|z\|_2 \le \gamma \|w\|_2$ |
| `G43` | `riccati` | `riccati(A, B, Q, R)` | `R12 (@gain)` | `R10 (@lyap)` | 區塊化 FMA 矩陣迭代核心 | 代數 Riccati 方程 (ARE) 求解 |
| `G44` | `small_gain` | `small_gain(g1, g2)` | `R12 (@gain)` | `R1 (@trit)` | `VMULSD` + `COMISD` 編譯/執行雙重認證 | 小增益互連穩定性定理 $\gamma_1 \gamma_2 < 1$ |
| `G45` | `loop_shape` | `loop_shape(W1, W3, K)` | `R5 (@dst)` | `R12 (@gain)` | 雙二階 (Biquad) IIR SIMD 管線 | 混合靈敏度迴路塑形 $W_1 S, W_3 T$ |

### 領域 10：時態邏輯（Temporal Logic: LTL / STL / MTL）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G46` | `always` | `always[a, b](phi)` | `R2 (@cnt)` | `R0 (@acc)` | 滑動視窗單調佇列 + `VMINSD` | 有界全域算子 $\square_{[a,b]} \varphi$ |
| `G47` | `eventually` | `eventually[a, b](phi)` | `R2 (@cnt)` | `R0 (@acc)` | 滑動視窗單調佇列 + `VMAXSD` | 有界最終算子 $\Diamond_{[a,b]} \varphi$ |
| `G48` | `until` | `until[a, b](p1, p2)` | `R2 (@cnt)` | `R1 (@trit)` | 反向動態規劃線性掃描（零堆積配置） | 有界直到算子 $\varphi_1 \mathcal{U}_{[a,b]} \varphi_2$ |
| `G49` | `next_t` | `next_t(phi, k)` | `R2 (@cnt)` | `R4 (@src)` | 2 次冪環形緩衝區位元遮罩 `AND RCX, mask` | 時序前移算子 $\bigcirc^k \varphi$ |
| `G50` | `stl_rob` | `stl_rob(phi, sig, t)` | `R0 (@acc)` | `R2 (@cnt)` | 實數 min/max SIMD 水平歸約（無分支） | STL 量化魯棒度 $\rho(\varphi, x, t)$ |

### 領域 11：可達性分析（Reachability Analysis）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G51` | `zono` | `zono Z = <c, G>;` | `R13 (@reach)` | `R4 (@src)` | SOA 佈局 32B 對齊生成矩陣 | Zonotope 幾何集合表示 |
| `G52` | `interval` | `interval I = [lo, hi];` | `R13 (@reach)` | `R0 (@acc)` | `VMINPD`/`VMAXPD` + 有向捨入安全界 | 區間算術與嚴格浮點包絡 |
| `G53` | `minkowski` | `minkowski(Z1, Z2)` | `R13 (@reach)` | `R5 (@dst)` | 串流向量拼接 + AVX2 GEMM | 閔可夫斯基和 $Z_1 \oplus Z_2$ |
| `G54` | `flowpipe` | `flowpipe(f, Z0, dt, steps)` | `R13 (@reach)` | `R2 (@cnt)` | Taylor 展開矩陣指數 + 餘項膨脹 | 連續動力系統流管推進 |
| `G55` | `overapprox` | `overapprox(Z, order)` | `R13 (@reach)` | `R9 (@opt)` | `VANDPD` 絕對值符號遮罩 + L1 盒狀降階 | 安全過度逼近與生成元降階 |

### 領域 12：可達性（Reachability）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G56` | `reach_fwd` | `reach_fwd(S, trans)` | `R5 (@dst)` | `R13 (@reach)` | 位元集合前沿 `VPOR`/`TZCNT` 展開 | 前向可達算子 $\text{Post}(S)$ |
| `G57` | `reach_bwd` | `reach_bwd(T, trans)` | `R4 (@src)` | `R13 (@reach)` | 反向鄰接位元遮罩遍歷 | 後向可達算子 $\text{Pre}(T)$ |
| `G58` | `fixpoint` | `fixpoint(X0, step)` | `R6 (@frm)` | `R8 (@bnd)` | `VPTEST` 零變動快速收斂終止 | 最小/最大不動點計算 $\mu X.F(X)$ |
| `G59` | `avoid_set` | `avoid_set(R, U)` | `R11 (@cbf)` | `R13 (@reach)` | 分離軸定理 (SAT) + `VPTEST` 提早退出 | 不安全集空交檢驗 $R \cap U = \emptyset$ |
| `G60` | `ctrl_reach` | `ctrl_reach(T, U_ctrl)` | `R13 (@reach)` | `R11 (@cbf)` | 交替存在/全稱極小極大向量掃描 | 受控前驅吸引子 $\text{CPre}(T)$ |

### 領域 13：不變量（Invariants）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G61` | `inv` | `inv I(x) { ... }` | `R6 (@frm)` | `R7 (@stk)` | 框架不變量登記，靜態驗證後免重測 | 系統/資料結構正不變量 |
| `G62` | `loop_inv` | `loop_inv P(i, x);` | `R6 (@frm)` | `R2 (@cnt)` | 觸發編譯期邊界檢查消除 (BCE) | 迴圈歸納不變量 |
| `G63` | `induct` | `induct(k, base, step)` | `R6 (@frm)` | `R2 (@cnt)` | $k$-步展開暫存器輪轉管線 | $k$-歸納證明與強化算子 |
| `G64` | `pos_inv` | `pos_inv(P, f)` | `R9 (@opt)` | `R6 (@frm)` | 邊界法向量點積 `VFMADD231PD` | 正向不變集 / Nagumo 切錐條件 |
| `G65` | `ghost` | `ghost g = expr;` | `R6 (@frm)` | `R7 (@stk)` | **零指令擦除 (Zero-Cost Erasure)** | 純邏輯證明輔助變數 |

### 領域 14：Lipschitz 連續性（Lipschitz Continuity）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G66` | `lip_bound` | `lip_bound(f, L)` | `R12 (@gain)` | `R0 (@acc)` | 靜態常數傳播至 `R12` + 契約驗證 | 全域 Lipschitz 上界 $\|f(x)-f(y)\|\le L\|x-y\|$ |
| `G67` | `spec_norm` | `spec_norm(W, iters)` | `R12 (@gain)` | `R4 (@src)` | 4–8 步 FMA 冪迭代 `VFMADD231PD` | 線性算子譜範數 $\|W\|_2$ |
| `G68` | `lip_comp` | `lip_comp(Lf, Lg)` | `R0 (@acc)` | `R12 (@gain)` | 編譯期常數摺疊 / `VMULSD` | 函數合成界限 $L_{f\circ g}\le L_f L_g$ |
| `G69` | `lip_local` | `lip_local(f, box)` | `R4 (@src)` | `R13 (@reach)` | 區間 Jacobian 絕對行和 ($\infty$-範數) | 區域 Lipschitz 常數估計 |
| `G70` | `contract` | `contract(f, L < 1)` | `R5 (@dst)` | `R12 (@gain)` | `COMISD` 驗證 + 固定收斂步數展開 | Banach 壓縮映射不動點收斂保證 |

### 領域 15：覆蓋率與選擇性風險（Coverage & Selective Risk）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G71` | `conformal` | `conformal(scores, alpha)` | `R14 (@risk)` | `R4 (@src)` | 快速選擇 (Quickselect) / SIMD 分區 | 順應預測分位數校準 $\hat{q}_{1-\alpha}$ |
| `G72` | `coverage` | `coverage(preds, truth)` | `R14 (@risk)` | `R0 (@acc)` | `POPCNT` 位元集合快速統計 | 經驗/邊際覆蓋率 $\mathbb{P}(Y\in C(X))$ |
| `G73` | `abstain` | `abstain(conf < tau, fallback)` | `R14 (@risk)` | `R1 (@trit)` | `COMISD` + `CMOV` 無分支選擇性棄權 | 選擇性分類棄權閘門 |
| `G74` | `sel_risk` | `sel_risk(loss, gate)` | `R14 (@risk)` | `R0 (@acc)` | `VBLENDVPD` 遮罩累加 + `VDIVSD` | 選擇性風險 $\mathbb{E}[\ell\cdot g]/\mathbb{E}[g]$ |
| `G75` | `rcps` | `rcps(losses, alpha, delta)` | `R14 (@risk)` | `R8 (@bnd)` | 查表 / 牛頓法單調求上置信界 | 風險控制預測集 (RCPS UCB 校準) |

### 領域 16：依賴型別與精煉型別（Dependent & Refinement Types）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G76` | `refine` | `refine T { x \| P(x) }` | `R7 (@stk)` | `R6 (@frm)` | 編譯期證明義務 + 執行期 BCE 消除 | 精煉子型別 $\{x:T \mid P(x)\}$ |
| `G77` | `pi_type` | `pi_type (n: Nat) -> Vec[T, n]` | `R7 (@stk)` | `R2 (@cnt)` | 單態化固定寬度 SIMD 向量展開 | 依賴函數型別 $\Pi$-Type |
| `G78` | `sigma_type` | `sigma_type (x: T, P(x))` | `R7 (@stk)` | `R6 (@frm)` | 擦除證明項，僅將純值保留於暫存器 | 依賴對偶型別 $\Sigma$-Type |
| `G79` | `witness` | `witness proof_of(P)` | `R7 (@stk)` | `R6 (@frm)` | 編譯後零指令開銷（見證擦除） | 型別精煉見證構造與安全強制轉換 |
| `G80` | `dim_vec` | `dim_vec M[R, C]` | `R7 (@stk)` | `R4 (@src)` | 靜態展開偏移與 32B/64B 對齊檢查 | 編譯期維度索引矩陣/向量型別 |

### 領域 17：結構方程（Structural Equations / SCM）

| 編號 | 關鍵字 | RoB 語法形式 | 主儲存器 | 輔助儲存器 | x86-64 硬體最佳化策略 | 數學語義 |
|---|---|---|---|---|---|---|
| `G81` | `scm` | `scm Model(U, V) { ... }` | `R15 (@scm)` | `R4 (@src)` | DAG 拓撲序線性陣列消除指標跳躍 | 結構因果模型 $(U,V,F,P(U))$ |
| `G82` | `eq_struct` | `eq_struct X := f(Pa, U);` | `R15 (@scm)` | `R5 (@dst)` | 依拓撲序融合評估與暫存器重用 | 結構賦值方程 $X_i := f_i(\text{Pa}_i, U_i)$ |
| `G83` | `do_op` | `do_op(X = x0, target)` | `R15 (@scm)` | `R1 (@trit)` | `ANDN` 位元遮罩屏蔽入邊（零拷貝圖手術） | Pearl 干預算子 $\text{do}(X=x_0)$ |
| `G84` | `counterfact` | `counterfact(obs, do_x, query)` | `R15 (@scm)` | `R4 (@src)` | 雙軌並行 SIMD 同時推演事實/反事實 | 反事實三步驟 (Abduction-Action-Prediction) |
| `G85` | `backdoor` | `backdoor(Y, X, Z)` | `R15 (@scm)` | `R3 (@ent)` | 分層加權 `VFMADD231PD` 歸約 | 後門調整公式 $\sum_z P(Y\|X,z)P(z)$ |

---

## 四、編譯器核心模組規劃與硬體邊界誠實聲明

> **務實邊界聲明**：MoonBit 中端轉譯目標編譯至 MoonBit 強型別原碼（執行於 Wasm / C / Native 目標），並不會在 Wasm 中直接內聯裸 x86-64 AVX2/FMA 機器碼或執行 `RDTSC` 指令。因此本專案嚴格區分：
> 1. **已完整實作並驗證（100% 真實可執行）**：
>    - 全部 **85 種語法（`G01`–`G85`）** 各自一對一映射至 `src/rt/` 下 **85 個獨立、強型別之真實數學演算法原語**（包含 Belnap/Kleene 雙位元平面、Cholesky 正定分解、DARE Riccati 求解器、$2n\times 2n$ 實數同構複數頻掃 $H_\infty$ 範數、交替半空間多面體投影、PGD、KKT 四條件認證、多維閉式 CBF-QP、Donzé-Maler STL 遞迴量化魯棒度、Zonotope 流管與 Girard L1 降階、64-bit 位元圖不動點與 `CPre`、$k$-歸納驗證、Nagumo 切錐、冪迭代譜範數、Banach 壓縮誤差界、Split Conformal 與 Hoeffding RCPS、精煉/維度檢查、Kahn DAG 環偵測與 Pearl 三步驟反事實推論），**零共用 fallback、零假邏輯**。
>    - 前端真實執行 **Arity 嚴格檢核（`E_ARITY`）**、**ABI `RSP` 保護（`E_ABI_RSP`）**、**不可判定無界警告（`W_UNBOUNDED`）**、以及 **線性區間存活分析與 16 儲存器干涉/溢寫分配（`W_REG_SPILL` + 16-byte 對齊堆疊幀計畫）**。
>    - `timeout_bound` 在 MoonBit 目標中以**確定性步數/預算上界**實作；`ghost`/`witness` 則真正於轉譯期執行**零指令擦除**。
> 2. **後續獨立後端路線（x86-64 Native Codegen）**：規格中各語法標註之 `VFMADD231PD` / `VPAND` / `POPCNT` / `RDTSC` 與 `[x86-64 RegPlan]` 降階計畫，係作為未來獨立 x86-64 組合語言後端之指令選擇與暫存器分配輸入，絕不混淆為目前在 Wasm 上已執行裸 AVX2。

### 4.1 詞法分析器（Lexer: `src/lexer`）
- 識別結構關鍵字、85 種領域語法關鍵字（直接帶 `spec_id` 1..85）、16 種顯式儲存器標記 (`@acc`..`@scm` / `@r0`..`@r15`)、多值常數 (`T`/`F`/`U`/`B`)、布林字面 (`true`/`false`)、三值運算子 (`&&&`/`|||`)、數值與精確 `Span(line, col)`。

### 4.2 抽象語法樹（AST Tree: `src/ast`）
- 支援強型別泛型與精煉型別（`Generic("Result", [Named("Vec"), Named("String")])`、`Refined(x, T, P)`）、任意長度陣列/向量字面量 `ArrayLit`、以及 85 種領域構造節點 `ConstructNode`。

### 4.3 前端編譯器（Frontend: `src/frontend`）
1. **Parser (`parser.mbt`)**：遞迴下降與優先級解析器，支援泛型型別、精煉型別、向量字面與 85 種領域語法（含 `[a, b]`、`align`、`dwell`、`fallback`、區塊主體）。
2. **Semantic & Live-Range Register Allocator (`analyzer.mbt`)**：
   - **精確 Arity 檢查 (`E_ARITY`)**：核對每個 `G01`–`G85` 的有效參數數量是否落於 `[min_args, max_args]`。
   - **線性區間存活分析與暫存器干涉偵測 (`W_REG_SPILL`)**：計算每個綁定變數的 `[def_stmt..last_use_stmt]`，偵測同暫存器重疊衝突並分配 `[rbp - 8*k]` 溢寫槽與 16-byte 對齊幀長。
   - **ABI 保護 (`E_ABI_RSP`)** 與 **不可判定無界保護 (`W_UNBOUNDED`)**。

### 4.4 中端轉譯器（Midend Transpiler: `src/midend`）
- 針對 `spec_id = 1..85` 逐一明確轉譯至對應的 `@rt.<fn>(rf, ...)` 強型別呼叫（**85/85 全覆蓋、零 `_ => sum` 敷衍**），輸出可直接通過 `moon check --deny-warn && moon test` 編譯執行的 MoonBit 原碼，並附帶前端計算之 `[x86-64 RegPlan]` 註解與 `ghost`/`witness` 零指令擦除。
