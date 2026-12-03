///|
#derive(Eq, Debug)
pub(all) struct ParseError {
  message : String
  line : Int32
  col : Int32
}

///|
priv struct Parser {
  tokens : Array[@lexer.Token]
  mut pos : Int32
  errors : Array[ParseError]
}

///|
fn Parser::new(tokens : Array[@lexer.Token]) -> Parser {
  { tokens, pos: 0, errors: [], }
}

///|
fn Parser::peek(self : Parser) -> @lexer.Token {
  if self.pos < self.tokens.length() {
    self.tokens[self.pos]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::peek_next(self : Parser) -> @lexer.Token {
  if self.pos + 1 < self.tokens.length() {
    self.tokens[self.pos + 1]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::advance(self : Parser) -> @lexer.Token {
  let tok = self.peek()
  if self.pos + 1 < self.tokens.length() {
    self.pos = self.pos + 1
  }
  tok
}

///|
fn Parser::is_eof(self : Parser) -> Bool {
  self.peek().kind == @lexer.Eof
}

///|
fn Parser::error_here(self : Parser, msg : String) -> Unit {
  let tok = self.peek()
  self.errors.push({ message: msg, line: tok.span.line, col: tok.span.col, })
}

///|
fn Parser::match_kind(self : Parser, expected : @lexer.TokenKind) -> Bool {
  if self.peek().kind == expected {
    let _ = self.advance()
    true
  } else {
    false
  }
}

///|
fn Parser::expect(
  self : Parser,
  expected : @lexer.TokenKind,
  msg : String,
) -> Bool {
  if self.match_kind(expected) {
    true
  } else {
    self.error_here(msg + "，實際遇到: " + self.peek().lexeme)
    false
  }
}

///|
fn Parser::parse_optional_reg(self : Parser) -> @reg.RegId? {
  match self.peek().kind {
    @lexer.RegTag(rid, _) => {
      let _ = self.advance()
      Some(rid)
    }
    _ => None
  }
}

///|
fn Parser::parse_type(self : Parser) -> @ast.TypeExpr {
  // 支援精煉型別 { x: T | P(x) }
  if self.match_kind(@lexer.LBrace) {
    let var_name = match self.peek().kind {
      @lexer.Ident(s) => {
        let _ = self.advance()
        s
      }
      _ => {
        self.error_here("精煉型別缺少變數名稱")
        "_"
      }
    }
    let _ = self.expect(@lexer.Colon, "精煉型別缺少 ':'")
    let base_ty = match self.peek().kind {
      @lexer.Ident(s) => {
        let _ = self.advance()
        s
      }
      _ => "Double"
    }
    let _ = self.expect(@lexer.Pipe, "精煉型別缺少 '|'")
    let pred = self.parse_expr()
    let _ = self.expect(@lexer.RBrace, "精煉型別缺少 '}'")
    return @ast.Refined(var_name, base_ty, pred)
  }

  let name = match self.peek().kind {
    @lexer.Ident(s) => {
      let _ = self.advance()
      s
    }
    @lexer.DomainKw(_, kw) => {
      let _ = self.advance()
      kw
    }
    _ => {
      self.error_here("預期型別名稱")
      "Double"
    }
  }
  if self.match_kind(@lexer.LBracket) {
    let args : Array[@ast.TypeExpr] = []
    if self.peek().kind != @lexer.RBracket {
      args.push(self.parse_type())
      while self.match_kind(@lexer.Comma) {
        args.push(self.parse_type())
      }
    }
    let _ = self.expect(@lexer.RBracket, "泛型/維度型別缺少 ']'")
    @ast.Generic(name, args)
  } else {
    @ast.Named(name)
  }
}

///|
fn Parser::parse_param_list(self : Parser) -> Array[@ast.Param] {
  let params : Array[@ast.Param] = []
  if self.peek().kind == @lexer.RParen {
    return params
  }
  while true {
    let pname = match self.peek().kind {
      @lexer.Ident(s) => {
        let _ = self.advance()
        s
      }
      _ => {
        self.error_here("預期參數名稱")
        break
      }
    }
    let mut reg_hint = self.parse_optional_reg()
    let ty = if self.match_kind(@lexer.Colon) {
      Some(self.parse_type())
    } else {
      None
    }
    if reg_hint == None {
      reg_hint = self.parse_optional_reg()
    }
    params.push({ name: pname, ty, reg_hint, })
    if !self.match_kind(@lexer.Comma) {
      break
    }
  }
  params
}

///|
fn Parser::parse_block(self : Parser) -> Array[@ast.Stmt] {
  let stmts : Array[@ast.Stmt] = []
  let _ = self.expect(@lexer.LBrace, "預期 '{'")
  while !self.is_eof() && self.peek().kind != @lexer.RBrace {
    stmts.push(self.parse_stmt())
  }
  let _ = self.expect(@lexer.RBrace, "預期 '}'")
  stmts
}

///|
/// 解析 85 種領域語法節點（支援區間、標籤、參數、對齊、駐留、fallback 與主體區塊）
fn Parser::parse_construct(self : Parser, as_stmt : Bool) -> @ast.ConstructNode {
  let tok = self.advance()
  let (spec_id, keyword) = match tok.kind {
    @lexer.DomainKw(id, kw) => (id, kw)
    _ => {
      self.error_here("預期 RoB 領域語法關鍵字")
      (1, "trit")
    }
  }
  let reg_override = self.parse_optional_reg()

  // 可選標籤名稱，例如 lyap V = ... / state S[4] align 64 / scm Model { ... }
  let mut label : String? = None
  match self.peek().kind {
    @lexer.Ident(name) => {
      let nxt = self.peek_next().kind
      if nxt == @lexer.Eq ||
        nxt == @lexer.ColonEq ||
        nxt == @lexer.LArrow ||
        nxt == @lexer.LBrace ||
        nxt == @lexer.LBracket ||
        nxt == @lexer.LParen ||
        nxt == @lexer.KwAlign ||
        nxt == @lexer.KwDwell ||
        nxt == @lexer.Prime {
        let _ = self.advance()
        // 若遇到次態符號 x'，保留於標籤名
        if self.match_kind(@lexer.Prime) {
          label = Some(name + "_next")
        } else {
          label = Some(name)
        }
      }
    }
    _ => ()
  }

  // 可選區間 [a, b] 或維度 [n]
  let mut bounds : (@ast.Expr, @ast.Expr)? = None
  if self.match_kind(@lexer.LBracket) {
    let lo = self.parse_expr()
    let hi = if self.match_kind(@lexer.Comma) { self.parse_expr() } else { lo }
    let _ = self.expect(@lexer.RBracket, "語法區間缺少 ']'")
    bounds = Some((lo, hi))
  }

  let args : Array[@ast.Expr] = []
  // 可選參數列表 (...)
  if self.match_kind(@lexer.LParen) {
    if self.peek().kind != @lexer.RParen {
      args.push(self.parse_expr())
      while self.match_kind(@lexer.Comma) || self.match_kind(@lexer.Semi) {
        if self.peek().kind == @lexer.RParen {
          break
        }
        args.push(self.parse_expr())
      }
    }
    let _ = self.expect(@lexer.RParen, "語法參數列表缺少 ')'")
  }

  // 可選賦值 / 條件關係式 (=, :=, <-)
  if self.match_kind(@lexer.Eq) ||
    self.match_kind(@lexer.ColonEq) ||
    self.match_kind(@lexer.LArrow) {
    args.push(self.parse_expr())
  }

  // 若為陳述式且尚未吃入參數，亦允許無括號表達式如 `guard g(x) >= 0 -> evt;`
  if as_stmt &&
    args.length() == 0 &&
    self.peek().kind != @lexer.LBrace &&
    self.peek().kind != @lexer.Semi &&
    self.peek().kind != @lexer.KwAlign &&
    self.peek().kind != @lexer.KwDwell &&
    self.peek().kind != @lexer.KwFallback &&
    self.peek().kind != @lexer.RBrace &&
    !self.is_eof() {
    args.push(self.parse_expr())
  }

  // 可選硬體對齊 align N
  let mut align_bytes : Int32? = None
  if self.match_kind(@lexer.KwAlign) {
    match self.peek().kind {
      @lexer.IntLit(n) => {
        let _ = self.advance()
        align_bytes = Some(n)
      }
      _ =>
        self.error_here(
          "align 後必須為整數對齊位元組數（如 32 或 64）",
        )
    }
  }

  // 可選駐留時間 dwell >= expr
  let mut dwell_min : @ast.Expr? = None
  if self.match_kind(@lexer.KwDwell) {
    let _ = self.match_kind(@lexer.Ge)
    dwell_min = Some(self.parse_expr())
  }

  // 可選降級保護 fallback expr
  let mut fallback_expr : @ast.Expr? = None
  if self.match_kind(@lexer.KwFallback) {
    fallback_expr = Some(self.parse_expr())
  }

  // 可選主體區塊 { ... }
  let body = if self.peek().kind == @lexer.LBrace {
    self.parse_block()
  } else {
    []
  }

  {
    spec_id,
    keyword,
    reg_override,
    label,
    bounds,
    args,
    align_bytes,
    dwell_min,
    fallback_expr,
    body,
  }
}

///|
fn Parser::parse_stmt(self : Parser) -> @ast.Stmt {
  match self.peek().kind {
    @lexer.KwLet => {
      let _ = self.advance()
      let name = match self.peek().kind {
        @lexer.Ident(s) => {
          let _ = self.advance()
          s
        }
        _ => {
          self.error_here("let 後預期變數名稱")
          "_err"
        }
      }
      let reg_hint = self.parse_optional_reg()
      let ty = if self.match_kind(@lexer.Colon) {
        Some(self.parse_type())
      } else {
        None
      }
      let _ = self.expect(@lexer.Eq, "let 宣告缺少 '='")
      let value = self.parse_expr()
      let _ = self.match_kind(@lexer.Semi)
      @ast.LetStmt(name, reg_hint, ty, value)
    }
    @lexer.KwReturn => {
      let _ = self.advance()
      let value = self.parse_expr()
      let _ = self.match_kind(@lexer.Semi)
      @ast.ReturnStmt(value)
    }
    @lexer.DomainKw(_, _) => {
      let node = self.parse_construct(true)
      let _ = self.match_kind(@lexer.Semi)
      @ast.ConstructStmt(node)
    }
    _ => {
      let expr = self.parse_expr()
      let _ = self.match_kind(@lexer.Semi)
      @ast.ExprStmt(expr)
    }
  }
}

///|
fn binary_prec(kind : @lexer.TokenKind) -> Int32 {
  match kind {
    @lexer.Arrow | @lexer.LArrow | @lexer.ColonEq | @lexer.Eq => 1
    @lexer.Pipe | @lexer.PipePipe | @lexer.TriOr => 2
    @lexer.AmpAmp | @lexer.TriAnd => 3
    @lexer.EqEq
    | @lexer.NotEq
    | @lexer.Lt
    | @lexer.Le
    | @lexer.Gt
    | @lexer.Ge => 4
    @lexer.Plus | @lexer.Minus => 5
    @lexer.Star | @lexer.Slash => 6
    @lexer.Caret => 7
    _ => 0
  }
}

///|
fn Parser::parse_expr(self : Parser) -> @ast.Expr {
  self.parse_binary(1)
}

///|
fn Parser::parse_binary(self : Parser, min_prec : Int32) -> @ast.Expr {
  let mut left = self.parse_unary()
  while true {
    let tok = self.peek()
    let prec = binary_prec(tok.kind)
    if prec < min_prec || prec == 0 {
      break
    }
    let op_tok = self.advance()
    let right = self.parse_binary(prec + 1)
    left = @ast.Binary(op_tok.lexeme, left, right)
  }
  left
}

///|
fn Parser::parse_unary(self : Parser) -> @ast.Expr {
  match self.peek().kind {
    @lexer.Minus | @lexer.Bang => {
      let op = self.advance().lexeme
      let rhs = self.parse_unary()
      @ast.Unary(op, rhs)
    }
    _ => self.parse_postfix()
  }
}

///|
fn Parser::parse_postfix(self : Parser) -> @ast.Expr {
  let mut expr = self.parse_primary()
  while true {
    if self.match_kind(@lexer.LBracket) {
      let idx = self.parse_expr()
      let _ = self.expect(@lexer.RBracket, "索引表達式缺少 ']'")
      expr = @ast.Index(expr, idx)
    } else if self.match_kind(@lexer.Prime) {
      expr = @ast.Unary("prime_", expr)
    } else {
      break
    }
  }
  expr
}

///|
fn Parser::parse_primary(self : Parser) -> @ast.Expr {
  let tok = self.peek()
  match tok.kind {
    @lexer.BoolLit(b) => {
      let _ = self.advance()
      @ast.BoolLit(b)
    }
    @lexer.IntLit(v) => {
      let _ = self.advance()
      @ast.IntLit(v)
    }
    @lexer.FloatLit(v) => {
      let _ = self.advance()
      @ast.FloatLit(v)
    }
    @lexer.StrLit(s) => {
      let _ = self.advance()
      @ast.StrLit(s)
    }
    @lexer.TritLit(t) => {
      let _ = self.advance()
      @ast.TritLit(t)
    }
    @lexer.RegTag(rid, _) => {
      let _ = self.advance()
      @ast.RegRef(rid)
    }
    @lexer.DomainKw(_, _) => {
      let node = self.parse_construct(false)
      @ast.ConstructExpr(node)
    }
    @lexer.Ident(name) => {
      let _ = self.advance()
      if self.match_kind(@lexer.LParen) {
        let args : Array[@ast.Expr] = []
        if self.peek().kind != @lexer.RParen {
          args.push(self.parse_expr())
          while self.match_kind(@lexer.Comma) {
            args.push(self.parse_expr())
          }
        }
        let _ = self.expect(@lexer.RParen, "函式呼叫缺少 ')'")
        @ast.Call(name, args)
      } else {
        @ast.Ident(name)
      }
    }
    @lexer.LParen => {
      let _ = self.advance()
      let inner = self.parse_expr()
      let _ = self.expect(@lexer.RParen, "括號表達式缺少 ')'")
      inner
    }
    @lexer.LBracket => {
      let _ = self.advance()
      let elems : Array[@ast.Expr] = []
      if self.peek().kind != @lexer.RBracket {
        elems.push(self.parse_expr())
        while self.match_kind(@lexer.Comma) {
          if self.peek().kind == @lexer.RBracket {
            break
          }
          elems.push(self.parse_expr())
        }
      }
      let _ = self.expect(@lexer.RBracket, "陣列/向量字面量缺少 ']'")
      @ast.ArrayLit(elems)
    }
    _ => {
      self.error_here("無法解析的表達式符號: " + tok.lexeme)
      let _ = self.advance()
      @ast.IntLit(0)
    }
  }
}

///|
fn Parser::parse_fn(self : Parser) -> @ast.FnDef {
  let _ = self.expect(@lexer.KwFn, "預期 'fn'")
  let name = match self.peek().kind {
    @lexer.Ident(s) => {
      let _ = self.advance()
      s
    }
    _ => {
      self.error_here("fn 後預期函式名稱")
      "anonymous"
    }
  }
  let _ = self.expect(@lexer.LParen, "函式參數缺少 '('")
  let params = self.parse_param_list()
  let _ = self.expect(@lexer.RParen, "函式參數缺少 ')'")
  let mut ret_ty : @ast.TypeExpr? = None
  let mut ret_reg : @reg.RegId? = None
  if self.match_kind(@lexer.Arrow) {
    ret_ty = Some(self.parse_type())
    ret_reg = self.parse_optional_reg()
  }
  let body = self.parse_block()
  { name, params, ret_ty, ret_reg, body, }
}

///|
/// 將 Token 陣列解析為 RoB AST Program
pub fn parse(
  tokens : Array[@lexer.Token],
) -> Result[@ast.Program, Array[ParseError]] {
  let p = Parser::new(tokens)
  let mut module_name = "rob_unit"
  if p.match_kind(@lexer.KwModule) {
    match p.peek().kind {
      @lexer.Ident(name) => {
        let _ = p.advance()
        module_name = name
      }
      _ => p.error_here("module 後預期模組名稱")
    }
    let _ = p.match_kind(@lexer.Semi)
  }

  let items : Array[@ast.TopItem] = []
  while !p.is_eof() {
    match p.peek().kind {
      @lexer.KwFn => items.push(@ast.FnDecl(p.parse_fn()))
      @lexer.DomainKw(_, _) => {
        let node = p.parse_construct(true)
        let _ = p.match_kind(@lexer.Semi)
        items.push(@ast.TopConstruct(node))
      }
      _ => {
        p.error_here("頂層僅允許 module、fn 或 RoB 領域語法宣告")
        let _ = p.advance()
      }
    }
  }

  if p.errors.length() > 0 {
    Err(p.errors)
  } else {
    Ok({ module_name, items, })
  }
}
