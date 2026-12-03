///|
#derive(Eq, Debug)
pub(all) struct Program {
  module_name : String
  items : Array[TopItem]
}

///|
#derive(Eq, Debug)
pub(all) enum TopItem {
  FnDecl(FnDef)
  TopConstruct(ConstructNode)
}

///|
#derive(Eq, Debug)
pub(all) struct Param {
  name : String
  ty : TypeExpr?
  reg_hint : @reg.RegId?
}

///|
#derive(Eq, Debug)
pub(all) struct FnDef {
  name : String
  params : Array[Param]
  ret_ty : TypeExpr?
  ret_reg : @reg.RegId?
  body : Array[Stmt]
}

///|
#derive(Eq, Debug)
pub(all) enum TypeExpr {
  Named(String)
  Generic(String, Array[TypeExpr])
  Refined(String, String, Expr)
}

///|
#derive(Eq, Debug)
pub(all) enum Stmt {
  LetStmt(String, @reg.RegId?, TypeExpr?, Expr)
  ConstructStmt(ConstructNode)
  ReturnStmt(Expr)
  ExprStmt(Expr)
}

///|
/// 85 種數學與硬體語法構造之統一 AST 節點
#derive(Eq, Debug)
pub(all) struct ConstructNode {
  spec_id : Int32 // 1..85 (對應 G01..G85)
  keyword : String
  reg_override : @reg.RegId?
  label : String?
  bounds : (Expr, Expr)?
  args : Array[Expr]
  align_bytes : Int32?
  dwell_min : Expr?
  fallback_expr : Expr?
  body : Array[Stmt]
}

///|
#derive(Eq, Debug)
pub(all) enum Expr {
  BoolLit(Bool)
  IntLit(Int32)
  FloatLit(Double)
  StrLit(String)
  TritLit(String) // T | F | U | B
  Ident(String)
  RegRef(@reg.RegId)
  Unary(String, Expr)
  Binary(String, Expr, Expr)
  Call(String, Array[Expr])
  Index(Expr, Expr)
  ArrayLit(Array[Expr])
  ConstructExpr(ConstructNode)
}

///|
fn write_indent(buf : StringBuilder, depth : Int32) -> Unit {
  for _i = 0; _i < depth; _i = _i + 1 {
    buf.write_string("  ")
  }
}

///|
fn render_expr(expr : Expr) -> String {
  match expr {
    BoolLit(b) => b.to_string()
    IntLit(v) => v.to_string()
    FloatLit(v) => v.to_string()
    StrLit(s) => "\"" + s + "\""
    TritLit(t) => "Trit(" + t + ")"
    Ident(name) => name
    RegRef(r) => @reg.get_reg_spec(r).alias_name
    Unary(op, inner) => "(" + op + render_expr(inner) + ")"
    Binary(op, l, r) =>
      "(" + render_expr(l) + " " + op + " " + render_expr(r) + ")"
    Call(callee, args) => {
      let b = StringBuilder()
      b.write_string(callee)
      b.write_string("(")
      for i = 0; i < args.length(); i = i + 1 {
        if i > 0 {
          b.write_string(", ")
        }
        b.write_string(render_expr(args[i]))
      }
      b.write_string(")")
      b.to_string()
    }
    Index(base, idx) => render_expr(base) + "[" + render_expr(idx) + "]"
    ArrayLit(elems) => {
      let b = StringBuilder()
      b.write_string("[")
      for i = 0; i < elems.length(); i = i + 1 {
        if i > 0 {
          b.write_string(", ")
        }
        b.write_string(render_expr(elems[i]))
      }
      b.write_string("]")
      b.to_string()
    }
    ConstructExpr(node) => {
      let spec = @reg.lookup_spec_by_id(node.spec_id)
      let code = match spec {
        Some(s) => s.code
        None => "G??"
      }
      code +
      ":" +
      node.keyword +
      "(argc=" +
      node.args.length().to_string() +
      ")"
    }
  }
}

///|
fn render_construct(
  buf : StringBuilder,
  node : ConstructNode,
  depth : Int32,
) -> Unit {
  write_indent(buf, depth)
  let spec_opt = @reg.lookup_spec_by_id(node.spec_id)
  let (code, reg_str) = match spec_opt {
    Some(s) => {
      let r = match node.reg_override {
        Some(ov) => ov
        None => s.primary_reg
      }
      (s.code, @reg.get_reg_spec(r).alias_name)
    }
    None => ("G??", "@?")
  }
  buf.write_string(
    "Construct[" + code + " " + node.keyword + " -> " + reg_str + "]",
  )
  match node.label {
    Some(lbl) => buf.write_string(" label=" + lbl)
    None => ()
  }
  match node.bounds {
    Some((lo, hi)) =>
      buf.write_string(
        " bounds=[" + render_expr(lo) + ", " + render_expr(hi) + "]",
      )
    None => ()
  }
  if node.args.length() > 0 {
    buf.write_string(" args=(")
    for i = 0; i < node.args.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(", ")
      }
      buf.write_string(render_expr(node.args[i]))
    }
    buf.write_string(")")
  }
  buf.write_string("\n")
  for st in node.body {
    render_stmt(buf, st, depth + 1)
  }
}

///|
fn render_stmt(buf : StringBuilder, stmt : Stmt, depth : Int32) -> Unit {
  match stmt {
    LetStmt(name, reg_hint, _ty, value) => {
      write_indent(buf, depth)
      buf.write_string("Let " + name)
      match reg_hint {
        Some(r) => buf.write_string(" " + @reg.get_reg_spec(r).alias_name)
        None => ()
      }
      buf.write_string(" = " + render_expr(value) + "\n")
    }
    ConstructStmt(node) => render_construct(buf, node, depth)
    ReturnStmt(expr) => {
      write_indent(buf, depth)
      buf.write_string("Return " + render_expr(expr) + "\n")
    }
    ExprStmt(expr) => {
      write_indent(buf, depth)
      buf.write_string("Expr " + render_expr(expr) + "\n")
    }
  }
}

///|
/// 產生易讀的縮排 AST 樹視覺化字串
pub fn pretty_ast(prog : Program) -> String {
  let buf = StringBuilder()
  buf.write_string("Program(module=" + prog.module_name + ")\n")
  for item in prog.items {
    match item {
      FnDecl(f) => {
        buf.write_string("  FnDecl " + f.name + "(")
        for i = 0; i < f.params.length(); i = i + 1 {
          if i > 0 {
            buf.write_string(", ")
          }
          buf.write_string(f.params[i].name)
        }
        buf.write_string(")\n")
        for st in f.body {
          render_stmt(buf, st, 2)
        }
      }
      TopConstruct(node) => render_construct(buf, node, 1)
    }
  }
  buf.to_string()
}
