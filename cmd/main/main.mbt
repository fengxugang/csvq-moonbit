///|
/// Runnable demo of the csvq library.
///
/// A full file/stdin CLI is planned on top of the same pure functions;
/// this entry point keeps the demo target-independent so it runs with
/// `moon run cmd/main` everywhere.
fn main {
  let text = "name,amount,city\napple,10,Chongqing\nbanana,2.5,Chengdu\ncherry,30,Chongqing\n"
  match @csvq.parse(text) {
    Err(e) => println(e.to_string())
    Ok(table) => {
      println("rows: " + table.count().to_string())
      match table.sum("amount") {
        Ok(total) => println("sum(amount): " + total.to_string())
        Err(e) => println(e)
      }
      match table.filter("city", "=", "Chongqing") {
        Ok(t) => println("city = Chongqing:\n" + @csvq.stringify(t))
        Err(e) => println(e)
      }
      match table.sort_by("amount", true) {
        Ok(t) => println("sort by amount desc:\n" + @csvq.stringify(t))
        Err(e) => println(e)
      }
    }
  }
}
