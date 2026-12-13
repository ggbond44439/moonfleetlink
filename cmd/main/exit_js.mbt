///|
#cfg(target="js")
fn platform_exit(code : Int32) -> Unit = "console" "exit"

///|
#cfg(target="js")
fn terminate(code : Int32) -> Unit {
  platform_exit(code)
}
