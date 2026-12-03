///|
/// RoB CLI：將內建多領域標準 RoB 原始碼編譯為 IR，再轉譯為可獨立封裝之 MoonBit 函式庫原碼
fn main {
  let std_engine_rob =
    #|module rob_std_engine;
    #|
    #|fn safe_control_step(u_nom : Vec, lf : Double, lg : Vec, h : Double) -> Result[Array[Double], String] {
    #|  let ah_res @cbf = class_k(2.0, 0.5, h);
    #|  let u_res = cbf_qp(u_nom, lf, lg, 0.0);
    #|  ghost safety_certificate = h;
    #|  return u_res;
    #|}
    #|
    #|fn verify_trit_and_stl(a : Trit, b : Trit, sig : Vec) -> Trit {
    #|  let logic_v @trit = a &&& b;
    #|  let _r = always[0, 2](sig, 0);
    #|  return logic_v;
    #|}
    #|
    #|fn check_gain_and_contraction(g1 : Double, g2 : Double, lip_l : Double) -> Result[Double, String] {
    #|  let _sg = small_gain(g1, g2);
    #|  return contract(lip_l, 1.0, 3);
    #|}
    #|
    #|fn check_info_dpi(j_xy : JointDist, j_xz : JointDist) -> Result[Double, String] {
    #|  let i_xy @ent = mi(j_xy);
    #|  let i_xz = mi(j_xz);
    #|  return dpi(i_xy, i_xz, 1.0e-9);
    #|}
    #|
    #|fn check_lyap_posdef_and_roa(p : Mat, x : Vec, level_c : Double) -> Result[Bool, String] {
    #|  let _chol = posdef(p);
    #|  return roa(p, x, level_c);
    #|}
    #|
    #|fn calibrate_conformal(scores : Vec, alpha : Double) -> Result[Double, String] {
    #|  return conformal(scores, alpha);
    #|}
    #|
    #|fn eval_causal_cf(model : ScmModel, obs : Vec, do_val : Double) -> Result[Double, String] {
    #|  return counterfact(model, obs, 1, do_val, 2);
    #|}

  match @rob.compile_to_ir(std_engine_rob) {
    Ok(ir_out) => {
      let mbt_lib = @rob.transpile_ir_to_moonbit(ir_out.ir)
      println(mbt_lib)
    }
    Err(e) => println("Compile Error: " + @rob.format_compile_error(e))
  }
}
