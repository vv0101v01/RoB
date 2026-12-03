///|
#derive(Eq, Debug)
pub(all) enum DiagLevel {
  Warning
  Error
}

///|
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  level : DiagLevel
  code : String
  message : String
}

///|
/// 單一變數之存活區間與暫存器綁定紀錄
#derive(Eq, Debug)
pub(all) struct LiveRange {
  var_name : String
  reg : @reg.RegId
  def_stmt : Int32
  last_use_stmt : Int32
  spill_slot : Int32? // None = 全程駐留硬體暫存器；Some(k) = 溢寫至 [rbp - 8*k]
}

///|
/// 單一函式之 System V AMD64 x86-64 暫存器配置與堆疊幀計畫
#derive(Eq, Debug)
pub(all) struct FnRegPlan {
  fn_name : String
  live_ranges : Array[LiveRange]
  spill_count : Int32
  frame_bytes_16aligned : Int32
}

///|
/// 單一 RoB 語法節點在前端分析後的暫存器與專屬 @rt 函式綁定
#derive(Eq, Debug)
pub(all) struct IrBinding {
  spec_id : Int32
  spec_code : String
  keyword : String
  rt_fn : String
  primary_reg : @reg.RegId
  aux_reg : @reg.RegId
  x86_gpr : String
  x86_simd : String
  x86_hint : String
  zero_cost_erased : Bool
}

///|
/// 前端分析輸出的 RoB-IR（含真實 Arity 檢查、存活分析/溢寫計畫、Callee-saved 清單與診斷）
#derive(Eq, Debug)
pub(all) struct IrProgram {
  program : @ast.Program
  bindings : Array[IrBinding]
  reg_usage : Array[Int32] // 長度 16，對應 R0..R15
  callee_saved_used : Array[@reg.RegId]
  fn_plans : Array[FnRegPlan]
  erased_ghost_count : Int32
  diagnostics : Array[Diagnostic]
}

///|
priv struct AnalyzerCtx {
  bindings : Array[IrBinding]
  reg_usage : Array[Int32]
  fn_plans : Array[FnRegPlan]
  diagnostics : Array[Diagnostic]
  mut erased_ghost_count : Int32
  mut fuel_depth : Int32
}

///|
fn AnalyzerCtx::new() -> AnalyzerCtx {
  {
    bindings: [],
    reg_usage: Array::make(16, 0),
    fn_plans: [],
    diagnostics: [],
    erased_ghost_count: 0,
    fuel_depth: 0,
  }
}

///|
fn AnalyzerCtx::touch_reg(self : AnalyzerCtx, r : @reg.RegId) -> Unit {
  let idx = @reg.reg_index(r)
  self.reg_usage[idx] = self.reg_usage[idx] + 1
}

///|
fn collect_expr_uses(expr : @ast.Expr, out : Array[String]) -> Unit {
  match expr {
    @ast.Ident(name) => out.push(name)
    @ast.Unary(_, inner) => collect_expr_uses(inner, out)
    @ast.Binary(_, l, r) => {
      collect_expr_uses(l, out)
      collect_expr_uses(r, out)
    }
    @ast.Call(_, args) =>
      for a in args {
        collect_expr_uses(a, out)
      }
    @ast.Index(b, idx) => {
      collect_expr_uses(b, out)
      collect_expr_uses(idx, out)
    }
    @ast.ArrayLit(elems) =>
      for e in elems {
        collect_expr_uses(e, out)
      }
    @ast.ConstructExpr(node) => collect_construct_uses(node, out)
    _ => ()
  }
}

///|
fn collect_construct_uses(
  node : @ast.ConstructNode,
  out : Array[String],
) -> Unit {
  match node.bounds {
    Some((lo, hi)) => {
      collect_expr_uses(lo, out)
      collect_expr_uses(hi, out)
    }
    None => ()
  }
  for a in node.args {
    collect_expr_uses(a, out)
  }
  match node.dwell_min {
    Some(e) => collect_expr_uses(e, out)
    None => ()
  }
  match node.fallback_expr {
    Some(e) => collect_expr_uses(e, out)
    None => ()
  }
  for st in node.body {
    collect_stmt_uses(st, out)
  }
}

///|
fn collect_stmt_uses(stmt : @ast.Stmt, out : Array[String]) -> Unit {
  match stmt {
    @ast.LetStmt(_, _, _, value) => collect_expr_uses(value, out)
    @ast.ConstructStmt(node) => collect_construct_uses(node, out)
    @ast.ReturnStmt(expr) => collect_expr_uses(expr, out)
    @ast.ExprStmt(expr) => collect_expr_uses(expr, out)
  }
}

///|
/// 線性區間存活分析與暫存器干涉/溢寫分配 (Linear-Scan Register Interference Check)
fn AnalyzerCtx::build_fn_reg_plan(
  self : AnalyzerCtx,
  f : @ast.FnDef,
) -> FnRegPlan {
  let raw_defs : Array[(String, @reg.RegId, Int32)] = []
  // 函式參數若帶 @reg 標記，視為定義於語句 -1
  for p in f.params {
    match p.reg_hint {
      Some(r) => raw_defs.push((p.name, r, -1))
      None => ()
    }
  }
  // 收集每條語句使用到的變數名稱
  let stmt_uses : Array[Array[String]] = []
  for i = 0; i < f.body.length(); i = i + 1 {
    let st = f.body[i]
    let uses : Array[String] = []
    collect_stmt_uses(st, uses)
    stmt_uses.push(uses)
    match st {
      @ast.LetStmt(name, Some(r), _, _) => raw_defs.push((name, r, i))
      _ => ()
    }
  }

  // 計算每個綁定變數的最後使用點
  let intervals : Array[(String, @reg.RegId, Int32, Int32)] = []
  for def in raw_defs {
    let (vname, rid, def_idx) = def
    let mut last_use = def_idx
    for i = 0; i < stmt_uses.length(); i = i + 1 {
      if i > def_idx {
        for u in stmt_uses[i] {
          if u == vname {
            last_use = i
          }
        }
      }
    }
    intervals.push((vname, rid, def_idx, last_use))
  }

  // 偵測同暫存器之存活區間重疊（Interference）並分配 Spill Slot
  let live_ranges : Array[LiveRange] = []
  let mut spill_count = 0
  for i = 0; i < intervals.length(); i = i + 1 {
    let (vname, rid, d1, u1) = intervals[i]
    let mut conflict_with : String? = None
    for j = 0; j < i; j = j + 1 {
      let (prev_name, prev_reg, d2, u2) = intervals[j]
      // 若前一個同暫存器變數在當前變數定義之後仍存活（u2 >= d1 且 d2 <= u1），則發生干涉！
      if prev_reg == rid && u2 >= d1 && d2 <= u1 && prev_name != vname {
        conflict_with = Some(prev_name)
        break
      }
    }
    let spill_slot = match conflict_with {
      Some(other) => {
        spill_count = spill_count + 1
        let rspec = @reg.get_reg_spec(rid)
        self.diagnostics.push({
          level: Warning,
          code: "W_REG_SPILL",
          message: "函式 " +
          f.name +
          " 發生暫存器干涉: 變數 '" +
          vname +
          "' 與仍在存活區間的 '" +
          other +
          "' 同時佔用 " +
          rspec.alias_name +
          "(" +
          rspec.x86_gpr +
          ")，已自動溢寫至堆疊槽 [rbp-" +
          (spill_count * 8).to_string() +
          "]",
        })
        Some(spill_count)
      }
      None => None
    }
    live_ranges.push({
      var_name: vname,
      reg: rid,
      def_stmt: d1,
      last_use_stmt: u1,
      spill_slot,
    })
  }

  // System V AMD64 ABI 要求堆疊幀 16-byte 對齊
  let raw_bytes = spill_count * 8
  let frame_bytes = if raw_bytes == 0 { 0 } else { (raw_bytes + 15) / 16 * 16 }
  {
    fn_name: f.name,
    live_ranges,
    spill_count,
    frame_bytes_16aligned: frame_bytes,
  }
}

///|
fn AnalyzerCtx::analyze_expr(self : AnalyzerCtx, expr : @ast.Expr) -> Unit {
  match expr {
    @ast.RegRef(r) => self.touch_reg(r)
    @ast.Unary(_, inner) => self.analyze_expr(inner)
    @ast.Binary(_, l, r) => {
      self.analyze_expr(l)
      self.analyze_expr(r)
    }
    @ast.Call(_, args) =>
      for a in args {
        self.analyze_expr(a)
      }
    @ast.Index(b, idx) => {
      self.analyze_expr(b)
      self.analyze_expr(idx)
    }
    @ast.ArrayLit(elems) =>
      for e in elems {
        self.analyze_expr(e)
      }
    @ast.ConstructExpr(node) => self.analyze_construct(node)
    _ => ()
  }
}

///|
fn AnalyzerCtx::analyze_construct(
  self : AnalyzerCtx,
  node : @ast.ConstructNode,
) -> Unit {
  let spec = match @reg.lookup_spec_by_id(node.spec_id) {
    Some(s) => s
    None => {
      self.diagnostics.push({
        level: Error,
        code: "E_SPEC",
        message: "未知的語法規格編號: " + node.spec_id.to_string(),
      })
      return
    }
  }

  // 精確 Arity 檢查（若帶有 [a, b] bounds 如 always[0, 5](sig, t)，bounds 貢獻 2 個有效參數；align_bytes 貢獻 1 個）
  let mut effective_argc = node.args.length()
  match node.bounds {
    Some(_) => effective_argc = effective_argc + 2
    None => ()
  }
  match node.align_bytes {
    Some(_) => effective_argc = effective_argc + 1
    None => ()
  }
  match node.dwell_min {
    Some(_) => effective_argc = effective_argc + 1
    None => ()
  }
  match node.fallback_expr {
    Some(_) => effective_argc = effective_argc + 1
    None => ()
  }
  if effective_argc < spec.min_args || effective_argc > spec.max_args {
    self.diagnostics.push({
      level: Error,
      code: "E_ARITY",
      message: spec.code +
      " (" +
      spec.keyword +
      ") 參數數量不符: 需要 " +
      spec.min_args.to_string() +
      ".." +
      spec.max_args.to_string() +
      " 個參數，實際傳入 " +
      effective_argc.to_string() +
      " 個",
    })
  }

  let effective_reg = match node.reg_override {
    Some(ov) => {
      if ov == @reg.R7 && spec.domain != @reg.DependentRefinementTypes {
        self.diagnostics.push({
          level: Error,
          code: "E_ABI_RSP",
          message: "ABI 違規: 禁止將堆疊儲存器 R7(@stk/RSP) 覆寫給 " +
          spec.code +
          " (" +
          spec.keyword +
          ")",
        })
      }
      ov
    }
    None => spec.primary_reg
  }

  // 不可判定邊界檢查：semi(17) / oracle(18) / fixpoint(58) 必須檢查是否位於 fuel(16) 或 timeout_bound(20) 內
  if (spec.id == 17 || spec.id == 18 || spec.id == 58) && self.fuel_depth == 0 {
    self.diagnostics.push({
      level: Warning,
      code: "W_UNBOUNDED",
      message: spec.code +
      " (" +
      spec.keyword +
      ") 位於不可判定/不動點邊界，建議包裹於 fuel(...) 或 timeout_bound(...) 內以保證終止性",
    })
  }

  let reg_info = @reg.get_reg_spec(effective_reg)
  if spec.zero_cost_erased {
    self.erased_ghost_count = self.erased_ghost_count + 1
  } else {
    self.touch_reg(effective_reg)
    self.touch_reg(spec.aux_reg)
  }

  self.bindings.push({
    spec_id: spec.id,
    spec_code: spec.code,
    keyword: spec.keyword,
    rt_fn: spec.rt_fn,
    primary_reg: effective_reg,
    aux_reg: spec.aux_reg,
    x86_gpr: reg_info.x86_gpr,
    x86_simd: reg_info.x86_simd,
    x86_hint: spec.x86_hint,
    zero_cost_erased: spec.zero_cost_erased,
  })

  match node.bounds {
    Some((lo, hi)) => {
      self.analyze_expr(lo)
      self.analyze_expr(hi)
    }
    None => ()
  }
  for a in node.args {
    self.analyze_expr(a)
  }
  match node.dwell_min {
    Some(e) => self.analyze_expr(e)
    None => ()
  }
  match node.fallback_expr {
    Some(e) => self.analyze_expr(e)
    None => ()
  }

  let enters_bound = spec.id == 16 || spec.id == 20
  if enters_bound {
    self.fuel_depth = self.fuel_depth + 1
  }
  for st in node.body {
    self.analyze_stmt(st)
  }
  if enters_bound {
    self.fuel_depth = self.fuel_depth - 1
  }
}

///|
fn AnalyzerCtx::analyze_stmt(self : AnalyzerCtx, stmt : @ast.Stmt) -> Unit {
  match stmt {
    @ast.LetStmt(_, reg_hint, _, value) => {
      match reg_hint {
        Some(r) => {
          if r == @reg.R7 {
            self.diagnostics.push({
              level: Error,
              code: "E_ABI_RSP",
              message: "ABI 違規: let 變數不可直接綁定至堆疊指標儲存器 R7(@stk/RSP)",
            })
          }
          self.touch_reg(r)
        }
        None => ()
      }
      self.analyze_expr(value)
    }
    @ast.ConstructStmt(node) => self.analyze_construct(node)
    @ast.ReturnStmt(expr) => self.analyze_expr(expr)
    @ast.ExprStmt(expr) => self.analyze_expr(expr)
  }
}

///|
/// 執行前端語義分析、Arity 檢核、存活區間/暫存器干涉分析與 ABI 檢查，輸出 RoB-IR
pub fn analyze(prog : @ast.Program) -> IrProgram {
  let ctx = AnalyzerCtx::new()
  for item in prog.items {
    match item {
      @ast.FnDecl(f) => {
        for p in f.params {
          match p.reg_hint {
            Some(r) => ctx.touch_reg(r)
            None => ()
          }
        }
        match f.ret_reg {
          Some(r) => ctx.touch_reg(r)
          None => ()
        }
        for st in f.body {
          ctx.analyze_stmt(st)
        }
        let plan = ctx.build_fn_reg_plan(f)
        ctx.fn_plans.push(plan)
      }
      @ast.TopConstruct(node) => ctx.analyze_construct(node)
    }
  }

  let callee_saved_used : Array[@reg.RegId] = []
  let regs = @reg.all_regs()
  for i = 0; i < 16; i = i + 1 {
    if ctx.reg_usage[i] > 0 && regs[i].abi == @reg.CalleeSaved {
      callee_saved_used.push(regs[i].id)
    }
  }

  {
    program: prog,
    bindings: ctx.bindings,
    reg_usage: ctx.reg_usage,
    callee_saved_used,
    fn_plans: ctx.fn_plans,
    erased_ghost_count: ctx.erased_ghost_count,
    diagnostics: ctx.diagnostics,
  }
}

///|
pub fn has_errors(ir : IrProgram) -> Bool {
  for d in ir.diagnostics {
    if d.level == Error {
      return true
    }
  }
  false
}
