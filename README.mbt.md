# RoB v0.1.0 — Formal Math & Register-Oriented eDSL in MoonBit

[![CI check](https://github.com/vv0101v01/RoB/actions/workflows/stable_check.yml/badge.svg)](https://github.com/vv0101v01/RoB/actions/workflows/stable_check.yml)

**RoB**（Register-oriented & Formal-Bound eDSL）是一個以最新穩定版 **MoonBit** 建構的領域專屬編譯器、IR 分析器、中端轉譯器與強型別數學演算法執行期庫，專為開發高等數學定理庫、形式化驗證工具與控制/因果演算法引擎而設計。

- **17 大數學領域 × 5 = 85 種語法構造（`G01`–`G85`）**：每種語法一對一對映至獨立強型別 `@rt` 真實演算法原語，零退化 fallback。
- **16 種 x86-64 對齊儲存器（`R0`–`R15` ↔ `RAX..R15` / `YMM0..YMM15`）**：嚴格均衡分配（每槽 5–6 種語法，總計 85 種），附前端線性區間存活分析、暫存器干涉溢寫分配（`W_REG_SPILL`）與 16-byte 對齊堆疊幀計畫。
- **完整編譯管線**：`RoB Source` → `Lexer` → `AST Tree` → `Frontend IR`（Arity 檢核 / ABI 保護 / Live-Range 溢寫分析 / 不可判定邊界保護 / 零成本幽靈擦除）→ `Midend Transpiler`（輸出零警告可編譯之 MoonBit 函式庫原碼）。

---

## 專案結構

```text
.
├── moon.mod                       # vv0101v01/rob v0.1.0
├── rob.mbt                        # 頂層編譯與轉譯函式庫 API (compile_to_ir / transpile_ir_to_moonbit / compile_rob)
├── src/
│   ├── reg/                       # 16 儲存器規格與 85 語法權威註冊表 (G01..G85)
│   ├── lexer/                     # 詞法分析器（含 85 語法、16 儲存器標籤、科學記號、三值運算子）
│   ├── ast/                       # 強型別 AST（支援泛型型別、精煉型別、向量字面與 85 種構造節點）
│   ├── frontend/                  # Parser + 語義/Arity/ABI/存活區間溢寫分析器 -> RoB-IR
│   ├── midend/                    # 中端轉譯器（85/85 專屬強型別 @rt 轉譯 + [x86-64 RegPlan]）
│   └── rt/                        # 85 種真實數學演算法執行期函式庫（17 大領域完整實作與正反例測試）
├── lib/
│   └── rob_engine/                # 由 RoB -> IR -> MoonBit 轉譯封裝而成之標準多領域函式庫套件
├── examples/
│   └── real_engine/               # 端到端轉譯執行驗證範例
├── cmd/main/                      # CLI 工具：將標準 RoB 原始碼編譯為 IR 並轉譯為 MoonBit 函式庫原碼
└── docs/
    ├── RoB_Architecture_Spec.md   # 完整架構設計書（85 語法、16 儲存器矩陣、硬體邊界聲明）
    └── Library_Guide.md           # 函式庫使用指引與 API 手冊
```

---

## 快速開始

### 1. 檢查、測試與執行 CLI

```bash
moon check --deny-warn
moon test -v
moon run cmd/main
```

### 2. 兩階段使用：編譯至 IR → 轉譯為 MoonBit 函式庫

```moonbit nocheck
// 在你的 moon.pkg 中引入：
// import { "vv0101v01/rob" @rob }

let source =
  #|module my_ctrl;
  #|fn filter(u_nom : Vec, lf : Double, lg : Vec, h : Double) -> Result[Array[Double], String] {
  #|  let _ah @cbf = class_k(2.0, 0.5, h);
  #|  ghost cert = h;
  #|  return cbf_qp(u_nom, lf, lg, 0.0);
  #|}

// 階段一：編譯為 RoB-IR（含 Arity 檢查、ABI 檢查與 16 暫存器存活/溢寫計畫）
match @rob.compile_to_ir(source) {
  Ok(ir_out) => {
    // 階段二：轉譯為強型別 MoonBit 函式庫原碼
    let mbt_source = @rob.transpile_ir_to_moonbit(ir_out.ir)
    println(mbt_source)
  }
  Err(e) => println(@rob.format_compile_error(e))
}
```

### 3. 直接使用已封裝之執行期函式庫 `@rt` 與 `@rob_engine`

詳見完整文件：
- **函式庫指引與 API 手冊**：[`docs/Library_Guide.md`](docs/Library_Guide.md)
- **85 語法與 16 儲存器架構規格書**：[`docs/RoB_Architecture_Spec.md`](docs/RoB_Architecture_Spec.md)

---

## 授權

Apache-2.0 License
