///|
/// 階段一輸出：從 RoB 原始碼完成詞法、語法與前端分析後之 RoB-IR
pub(all) struct IrOutput {
  tokens : Array[@lexer.Token]
  program : @ast.Program
  ast_text : String
  ir : @frontend.IrProgram
}

///|
/// 完整編譯與轉譯輸出：包含階段一 IR 與階段二目標 MoonBit 函式庫原碼
pub(all) struct CompileOutput {
  tokens : Array[@lexer.Token]
  program : @ast.Program
  ast_text : String
  ir : @frontend.IrProgram
  moonbit_code : String
}

///|
#derive(Eq, Debug)
pub(all) enum CompileError {
  LexFailed(Array[@lexer.LexError])
  ParseFailed(Array[@frontend.ParseError])
  SemanticFailed(Array[@frontend.Diagnostic])
}

///|
/// 階段一：將 RoB 原始碼編譯為帶 16 儲存器配置、Arity 檢核與存活分析計畫之 RoB-IR
pub fn compile_to_ir(source : String) -> Result[IrOutput, CompileError] {
  let tokens = match @lexer.tokenize(source) {
    Ok(t) => t
    Err(errs) => return Err(LexFailed(errs))
  }
  let program = match @frontend.parse(tokens) {
    Ok(p) => p
    Err(errs) => return Err(ParseFailed(errs))
  }
  let ir = @frontend.analyze(program)
  if @frontend.has_errors(ir) {
    return Err(SemanticFailed(ir.diagnostics))
  }
  let ast_text = @ast.pretty_ast(program)
  Ok({ tokens, program, ast_text, ir, })
}

///|
/// 階段二：將 RoB-IR 轉譯為強型別、依賴 @rt 真實數學原語庫之 MoonBit 函式庫原碼
pub fn transpile_ir_to_moonbit(ir : @frontend.IrProgram) -> String {
  @midend.transpile_to_moonbit(ir)
}

///|
/// 完整編譯管線：RoB 原始碼 -> Lexer -> AST -> Frontend IR -> Midend MoonBit 函式庫原碼
pub fn compile_rob(source : String) -> Result[CompileOutput, CompileError] {
  let ir_out = match compile_to_ir(source) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let moonbit_code = transpile_ir_to_moonbit(ir_out.ir)
  Ok({
    tokens: ir_out.tokens,
    program: ir_out.program,
    ast_text: ir_out.ast_text,
    ir: ir_out.ir,
    moonbit_code,
  })
}

///|
pub fn format_compile_error(err : CompileError) -> String {
  match err {
    LexFailed(errs) => {
      let b = StringBuilder()
      b.write_string("LexFailed(")
      for i = 0; i < errs.length(); i = i + 1 {
        if i > 0 {
          b.write_string("; ")
        }
        b.write_string(
          "L" +
          errs[i].line.to_string() +
          ":" +
          errs[i].col.to_string() +
          " " +
          errs[i].message,
        )
      }
      b.write_string(")")
      b.to_string()
    }
    ParseFailed(errs) => {
      let b = StringBuilder()
      b.write_string("ParseFailed(")
      for i = 0; i < errs.length(); i = i + 1 {
        if i > 0 {
          b.write_string("; ")
        }
        b.write_string(
          "L" +
          errs[i].line.to_string() +
          ":" +
          errs[i].col.to_string() +
          " " +
          errs[i].message,
        )
      }
      b.write_string(")")
      b.to_string()
    }
    SemanticFailed(diags) => {
      let b = StringBuilder()
      b.write_string("SemanticFailed(")
      for i = 0; i < diags.length(); i = i + 1 {
        if i > 0 {
          b.write_string("; ")
        }
        b.write_string(diags[i].code + ": " + diags[i].message)
      }
      b.write_string(")")
      b.to_string()
    }
  }
}

///|
/// 輸出 16 種儲存器與 85 種語法分配統計摘要
pub fn allocation_summary() -> String {
  let buf = StringBuilder()
  let regs = @reg.all_regs()
  let counts = @reg.reg_allocation_counts()
  let mut total = 0
  buf.write_string("=== RoB 16 儲存器與 85 語法分配表 ===\n")
  for i = 0; i < 16; i = i + 1 {
    let r = regs[i]
    let (_, c) = counts[i]
    total = total + c
    buf.write_string(
      "R" +
      r.index.to_string() +
      " " +
      r.alias_name +
      " (" +
      r.x86_gpr +
      "/" +
      r.x86_simd +
      "): " +
      c.to_string() +
      " 種語法 - " +
      r.role +
      "\n",
    )
  }
  buf.write_string("總計: " + total.to_string() + " 種語法\n")
  buf.to_string()
}
