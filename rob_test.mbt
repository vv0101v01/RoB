///|
test "85 syntax specs have unique dedicated @rt bindings and balanced 16 registers" {
  let specs = @reg.all_specs()
  assert_eq(specs.length(), 85)
  assert_eq(@reg.all_regs().length(), 16)

  let seen_kw : Map[String, Bool] = Map([])
  let seen_rt : Map[String, Bool] = Map([])
  for i = 0; i < specs.length(); i = i + 1 {
    let s = specs[i]
    assert_eq(s.id, i + 1)
    assert_true(s.min_args >= 1 && s.max_args >= s.min_args)
    assert_true(seen_kw.get(s.keyword) is None)
    assert_true(seen_rt.get(s.rt_fn) is None) // 確保 85 種語法各自擁有專屬 @rt 實作，絕無共用敷衍！
    seen_kw[s.keyword] = true
    seen_rt[s.rt_fn] = true
  }

  let counts = @reg.reg_allocation_counts()
  let mut sum = 0
  for pair in counts {
    let (_, c) = pair
    assert_true(c >= 5 && c <= 6)
    sum = sum + c
  }
  assert_eq(sum, 85)
}

///|
test "midend transpiles every single one of 85 constructs to its dedicated @rt function (zero fallback)" {
  let buf = StringBuilder()
  buf.write_string("module all_85_dedicated;\n")
  buf.write_string(
    "fn check_85(a : Double, b : Double, c : Double, d : Double, e : Double, f : Double) -> Double {\n",
  )
  buf.write_string("  fuel(100) {\n")
  for s in @reg.all_specs() {
    let args_buf = StringBuilder()
    let names = ["a", "b", "c", "d", "e", "f"]
    for k = 0; k < s.min_args; k = k + 1 {
      if k > 0 {
        args_buf.write_string(", ")
      }
      args_buf.write_string(names[k])
    }
    buf.write_string("    " + s.keyword + "(" + args_buf.to_string() + ");\n")
  }
  buf.write_string("  }\n")
  buf.write_string("  return a;\n")
  buf.write_string("}\n")

  match @rob.compile_rob(buf.to_string()) {
    Ok(out) => {
      assert_eq(out.ir.bindings.length(), 86)
      assert_eq(out.ir.erased_ghost_count, 2)
      assert_eq(out.ir.diagnostics.length(), 0)
      // 逐一核對全部 83 個非擦除語法都在產出的 MoonBit 原碼中出現其專屬 @rt.<rt_fn> 呼叫！
      for s in @reg.all_specs() {
        if !s.zero_cost_erased {
          assert_true(out.moonbit_code.contains("@rt." + s.rt_fn + "(rf"))
        } else {
          assert_true(out.moonbit_code.contains("ZERO-COST ERASURE"))
        }
      }
    }
    Err(e) =>
      fail("85 語法全量編譯失敗: " + @rob.format_compile_error(e))
  }
}

///|
test "frontend enforces exact arity (E_ARITY), ABI RSP protection (E_ABI_RSP) and real live-range spill detection (W_REG_SPILL)" {
  // 1) 參數數量不足必須觸發 E_ARITY（不可偷偷補 0！）
  let bad_arity =
    #|module arity_bad;
    #|fn f(x : Double) -> Double {
    #|  cbf_qp(x);
    #|  return x;
    #|}
  match @rob.compile_rob(bad_arity) {
    Err(@rob.SemanticFailed(diags)) => assert_eq(diags[0].code, "E_ARITY")
    _ => fail("cbf_qp 只傳 1 個參數應該觸發 E_ARITY 錯誤")
  }

  // 2) 非法覆寫 @stk (R7/RSP) 必須觸發 E_ABI_RSP
  let bad_abi =
    #|module abi_bad;
    #|fn bad(x : Double, p : Mat) -> Double {
    #|  lyap @stk (p, x);
    #|  return x;
    #|}
  match @rob.compile_rob(bad_abi) {
    Err(@rob.SemanticFailed(diags)) => assert_eq(diags[0].code, "E_ABI_RSP")
    _ => fail("覆寫 @stk 給 lyap 應該觸發 E_ABI_RSP 錯誤")
  }

  // 3) 兩個同時存活變數綁定到同一個硬體暫存器 @acc => 必觸發 W_REG_SPILL 且堆疊幀對齊 16B
  let spill_src =
    #|module spill_case;
    #|fn overlap(x : Double, y : Double) -> Double {
    #|  let a @acc = x + 1.0;
    #|  let b @acc = y + 2.0;
    #|  return a + b;
    #|}
  match @rob.compile_rob(spill_src) {
    Ok(out) => {
      assert_eq(out.ir.fn_plans.length(), 1)
      assert_eq(out.ir.fn_plans[0].spill_count, 1)
      assert_eq(out.ir.fn_plans[0].frame_bytes_16aligned, 16)
      assert_true(out.ir.diagnostics.length() == 1)
      assert_eq(out.ir.diagnostics[0].code, "W_REG_SPILL")
      assert_true(out.moonbit_code.contains("SPILL [rbp-8]"))
    }
    Err(e) =>
      fail(
        "溢寫案例應產生警告並成功分配槽位: " +
        @rob.format_compile_error(e),
      )
  }

  // 4) 反例對照：若 a 在 b 定義前已死（存活區間不重疊），則 spill_count 必須為 0！
  let no_spill_src =
    #|module no_spill_case;
    #|fn sequential(x : Double, y : Double) -> Double {
    #|  let a @acc = x + 1.0;
    #|  let c @src = a * 2.0;
    #|  let b @acc = y + c;
    #|  return b;
    #|}
  match @rob.compile_rob(no_spill_src) {
    Ok(out) => {
      assert_eq(out.ir.fn_plans[0].spill_count, 0)
      assert_eq(out.ir.fn_plans[0].frame_bytes_16aligned, 0)
    }
    Err(e) => fail("非重疊案例失敗: " + @rob.format_compile_error(e))
  }
}
