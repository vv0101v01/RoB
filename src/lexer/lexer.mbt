///|
#derive(Eq, Debug)
pub(all) struct Span {
  line : Int32
  col : Int32
  start : Int32
  end : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum TokenKind {
  // 結構關鍵字
  KwModule
  KwFn
  KwLet
  KwReturn
  KwIf
  KwElse
  KwIn
  KwAlign
  KwDwell
  KwFallback
  // 85 種領域語法關鍵字 (spec_id 1..85, raw keyword)
  DomainKw(Int32, String)
  // 16 種顯式儲存器標記 (@r0..@r15 / @acc..@scm)
  RegTag(@reg.RegId, String)
  // 字面量與識別字
  BoolLit(Bool)
  TritLit(String) // T | F | U | B
  IntLit(Int32)
  FloatLit(Double)
  StrLit(String)
  Ident(String)
  // 運算子與分隔符
  TriAnd // &&&
  TriOr // |||
  ColonEq // :=
  Arrow // ->
  LArrow // <-
  Le // <=
  Ge // >=
  EqEq // ==
  NotEq // !=
  PipePipe // ||
  AmpAmp // &&
  Plus
  Minus
  Star
  Slash
  Caret
  Lt
  Gt
  Eq
  Pipe
  Bang
  LParen
  RParen
  LBracket
  RBracket
  LBrace
  RBrace
  Comma
  Semi
  Colon
  Dot
  Prime // ' (用於次態 x')
  Eof
}

///|
#derive(Eq, Debug)
pub(all) struct Token {
  kind : TokenKind
  lexeme : String
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct LexError {
  message : String
  line : Int32
  col : Int32
}

///|
fn is_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_alnum(ch : Char) -> Bool {
  is_alpha(ch) || is_digit(ch)
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn parse_int_simple(s : String) -> Int32 {
  let mut acc = 0
  for ch in s {
    if ch >= '0' && ch <= '9' {
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
    }
  }
  acc
}

///|
fn parse_float_simple(s : String) -> Double {
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut in_exp = false
  let mut exp_neg = false
  let mut exp_val = 0
  for ch in s {
    if ch == 'e' || ch == 'E' {
      in_exp = true
    } else if in_exp && ch == '-' {
      exp_neg = true
    } else if in_exp && ch == '+' {
      exp_neg = false
    } else if in_exp && ch >= '0' && ch <= '9' {
      exp_val = exp_val * 10 + (ch.to_int() - '0'.to_int())
    } else if ch == '.' {
      in_frac = true
    } else if ch >= '0' && ch <= '9' {
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if in_frac {
        frac_div = frac_div * 10.0
        frac_part = frac_part + d / frac_div
      } else {
        int_part = int_part * 10.0 + d
      }
    }
  }
  let mut base = int_part + frac_part
  if in_exp && exp_val > 0 {
    let mut factor = 1.0
    for _k = 0; _k < exp_val; _k = _k + 1 {
      factor = factor * 10.0
    }
    if exp_neg {
      base = base / factor
    } else {
      base = base * factor
    }
  }
  base
}

///|
/// 將 RoB 原始碼掃描為 Token 序列
pub fn tokenize(source : String) -> Result[Array[Token], Array[LexError]] {
  let chars : Array[Char] = []
  for ch in source {
    chars.push(ch)
  }
  let n = chars.length()
  let tokens : Array[Token] = []
  let errors : Array[LexError] = []
  let mut i = 0
  let mut line = 1
  let mut col = 1

  while i < n {
    let ch = chars[i]
    // 跳過空白
    if ch == ' ' || ch == '\t' || ch == '\r' {
      i = i + 1
      col = col + 1
      continue
    }
    if ch == '\n' {
      i = i + 1
      line = line + 1
      col = 1
      continue
    }
    // 單行註解 //
    if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      i = i + 2
      col = col + 2
      while i < n && chars[i] != '\n' {
        i = i + 1
        col = col + 1
      }
      continue
    }
    // 區塊註解 /* ... */
    if ch == '/' && i + 1 < n && chars[i + 1] == '*' {
      i = i + 2
      col = col + 2
      while i + 1 < n && !(chars[i] == '*' && chars[i + 1] == '/') {
        if chars[i] == '\n' {
          line = line + 1
          col = 1
        } else {
          col = col + 1
        }
        i = i + 1
      }
      if i + 1 < n {
        i = i + 2
        col = col + 2
      }
      continue
    }

    let start_pos = i
    let start_col = col

    // 顯式儲存器標記 @acc / @r0 .. @r15
    if ch == '@' {
      i = i + 1
      col = col + 1
      while i < n && is_alnum(chars[i]) {
        i = i + 1
        col = col + 1
      }
      let word = slice_chars(chars, start_pos, i)
      match @reg.lookup_reg_alias(word) {
        Some(rid) =>
          tokens.push({
            kind: RegTag(rid, word),
            lexeme: word,
            span: { line, col: start_col, start: start_pos, end: i, },
          })
        None =>
          errors.push({
            message: "未知的儲存器標記: " + word,
            line,
            col: start_col,
          })
      }
      continue
    }

    // 字串字面量
    if ch == '"' {
      i = i + 1
      col = col + 1
      let buf = StringBuilder()
      while i < n && chars[i] != '"' {
        if chars[i] == '\\' && i + 1 < n {
          i = i + 1
          col = col + 1
          buf.write_char(chars[i])
        } else {
          buf.write_char(chars[i])
        }
        i = i + 1
        col = col + 1
      }
      if i < n && chars[i] == '"' {
        i = i + 1
        col = col + 1
        let val = buf.to_string()
        tokens.push({
          kind: StrLit(val),
          lexeme: slice_chars(chars, start_pos, i),
          span: { line, col: start_col, start: start_pos, end: i, },
        })
      } else {
        errors.push({
          message: "未閉合的字串字面量",
          line,
          col: start_col,
        })
      }
      continue
    }

    // 數值（整數或浮點數）
    if is_digit(ch) {
      let mut is_float = false
      while i < n && is_digit(chars[i]) {
        i = i + 1
        col = col + 1
      }
      if i + 1 < n && chars[i] == '.' && is_digit(chars[i + 1]) {
        is_float = true
        i = i + 1
        col = col + 1
        while i < n && is_digit(chars[i]) {
          i = i + 1
          col = col + 1
        }
      }
      if i < n && (chars[i] == 'e' || chars[i] == 'E') {
        let mut j = i + 1
        if j < n && (chars[j] == '+' || chars[j] == '-') {
          j = j + 1
        }
        if j < n && is_digit(chars[j]) {
          is_float = true
          col = col + (j - i)
          i = j
          while i < n && is_digit(chars[i]) {
            i = i + 1
            col = col + 1
          }
        }
      }
      let lex = slice_chars(chars, start_pos, i)
      let kind = if is_float {
        FloatLit(parse_float_simple(lex))
      } else {
        IntLit(parse_int_simple(lex))
      }
      tokens.push({
        kind,
        lexeme: lex,
        span: { line, col: start_col, start: start_pos, end: i, },
      })
      continue
    }

    // 關鍵字 / 85 種領域語法 / 多值字面 / 識別字
    if is_alpha(ch) {
      while i < n && is_alnum(chars[i]) {
        i = i + 1
        col = col + 1
      }
      let word = slice_chars(chars, start_pos, i)
      let kind = match word {
        "module" => KwModule
        "fn" => KwFn
        "let" => KwLet
        "return" => KwReturn
        "if" => KwIf
        "else" => KwElse
        "in" => KwIn
        "align" => KwAlign
        "dwell" => KwDwell
        "fallback" => KwFallback
        "true" => BoolLit(true)
        "false" => BoolLit(false)
        "T" | "F" | "U" | "B" => TritLit(word)
        _ =>
          match @reg.lookup_keyword(word) {
            Some(spec) => DomainKw(spec.id, word)
            None => Ident(word)
          }
      }
      tokens.push({
        kind,
        lexeme: word,
        span: { line, col: start_col, start: start_pos, end: i, },
      })
      continue
    }

    // 三字元運算子 &&& / |||
    if i + 2 < n {
      let c1 = chars[i + 1]
      let c2 = chars[i + 2]
      if ch == '&' && c1 == '&' && c2 == '&' {
        i = i + 3
        col = col + 3
        tokens.push({
          kind: TriAnd,
          lexeme: "&&&",
          span: { line, col: start_col, start: start_pos, end: i, },
        })
        continue
      }
      if ch == '|' && c1 == '|' && c2 == '|' {
        i = i + 3
        col = col + 3
        tokens.push({
          kind: TriOr,
          lexeme: "|||",
          span: { line, col: start_col, start: start_pos, end: i, },
        })
        continue
      }
    }

    // 雙字元運算子
    if i + 1 < n {
      let c1 = chars[i + 1]
      let two : TokenKind? = match (ch, c1) {
        (':', '=') => Some(ColonEq)
        ('-', '>') => Some(Arrow)
        ('<', '-') => Some(LArrow)
        ('<', '=') => Some(Le)
        ('>', '=') => Some(Ge)
        ('=', '=') => Some(EqEq)
        ('!', '=') => Some(NotEq)
        ('|', '|') => Some(PipePipe)
        ('&', '&') => Some(AmpAmp)
        _ => None
      }
      match two {
        Some(tk) => {
          i = i + 2
          col = col + 2
          tokens.push({
            kind: tk,
            lexeme: slice_chars(chars, start_pos, i),
            span: { line, col: start_col, start: start_pos, end: i, },
          })
          continue
        }
        None => ()
      }
    }

    // 單字元運算子與符號
    let one : TokenKind? = match ch {
      '+' => Some(Plus)
      '-' => Some(Minus)
      '*' => Some(Star)
      '/' => Some(Slash)
      '^' => Some(Caret)
      '<' => Some(Lt)
      '>' => Some(Gt)
      '=' => Some(Eq)
      '|' => Some(Pipe)
      '!' => Some(Bang)
      '(' => Some(LParen)
      ')' => Some(RParen)
      '[' => Some(LBracket)
      ']' => Some(RBracket)
      '{' => Some(LBrace)
      '}' => Some(RBrace)
      ',' => Some(Comma)
      ';' => Some(Semi)
      ':' => Some(Colon)
      '.' => Some(Dot)
      '\'' => Some(Prime)
      _ => None
    }
    match one {
      Some(tk) => {
        i = i + 1
        col = col + 1
        tokens.push({
          kind: tk,
          lexeme: slice_chars(chars, start_pos, i),
          span: { line, col: start_col, start: start_pos, end: i, },
        })
      }
      None => {
        errors.push({
          message: "非法字元: " + ch.to_string(),
          line,
          col: start_col,
        })
        i = i + 1
        col = col + 1
      }
    }
  }

  tokens.push({ kind: Eof, lexeme: "", span: { line, col, start: n, end: n, }, })

  if errors.length() > 0 {
    Err(errors)
  } else {
    Ok(tokens)
  }
}
