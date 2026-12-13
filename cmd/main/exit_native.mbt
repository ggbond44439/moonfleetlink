///|
#cfg(target="native")
extern "C" fn platform_exit(code : Int32) -> Unit = "exit"

///|
#cfg(target="native")
fn terminate(code : Int32) -> Unit {
  platform_exit(code)
}
