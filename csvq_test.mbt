///|
fn must_parse(text : String) -> @csvq.Table {
  match @csvq.parse(text) {
    Ok(t) => t
    Err(e) => {
      println(e.to_string())
      abort("expected successful parse")
    }
  }
}

///|
fn sample() -> @csvq.Table {
  must_parse(
    "name,amount,city\napple,10,Chongqing\nbanana,2.5,Chengdu\ncherry,30,Chongqing\n",
  )
}

///|
test "parse basic rows and headers" {
  let t = sample()
  assert_true(t.headers == ["name", "amount", "city"])
  assert_true(t.count() == 3)
  assert_true(t.rows[1] == ["banana", "2.5", "Chengdu"])
}

///|
test "parse quoted field with comma" {
  let t = must_parse("a,b\n\"hello, world\",2\n")
  assert_true(t.rows[0][0] == "hello, world")
}

///|
test "parse quoted field with newline" {
  let t = must_parse("a,b\n\"line1\nline2\",2\n")
  assert_true(t.rows[0][0] == "line1\nline2")
  assert_true(t.count() == 1)
}

///|
test "parse escaped double quotes" {
  let t = must_parse("a\n\"say \"\"hi\"\"\"\n")
  assert_true(t.rows[0][0] == "say \"hi\"")
}

///|
test "parse CRLF separators" {
  let t = must_parse("a,b\r\n1,2\r\n3,4\r\n")
  assert_true(t.count() == 2)
  assert_true(t.rows[1] == ["3", "4"])
}

///|
test "parse CR separators" {
  let t = must_parse("a,b\r1,2\r")
  assert_true(t.rows[0] == ["1", "2"])
}

///|
test "parse empty fields and trailing delimiter" {
  let t = must_parse("a,b,c\n,2,\n")
  assert_true(t.rows[0] == ["", "2", ""])
  let t2 = must_parse("a,b\n1,")
  assert_true(t2.rows[0] == ["1", ""])
}

///|
test "parse empty input and header only" {
  let t = must_parse("")
  assert_true(t.headers.length() == 0)
  assert_true(t.count() == 0)
  let t2 = must_parse("a,b\n")
  assert_true(t2.headers == ["a", "b"])
  assert_true(t2.count() == 0)
}

///|
test "parse skips empty lines and strips BOM" {
  let t = must_parse("\u{FEFF}a,b\n\n1,2\n\n")
  assert_true(t.headers == ["a", "b"])
  assert_true(t.count() == 1)
}

///|
test "parse quoted empty single field" {
  let t = must_parse("a\n\"\"\n")
  assert_true(t.rows[0] == [""])
}

///|
test "parse unicode fields" {
  let t = must_parse("城市,数量\n重庆,3\n成都,5\n")
  assert_true(t.rows[0][0] == "重庆")
  assert_true(t.column_index("数量") == Some(1))
}

///|
test "parse custom delimiter" {
  match @csvq.parse_with("a;b\n1;2\n", ';', true, true) {
    Ok(t) => assert_true(t.rows[0] == ["1", "2"])
    Err(_) => abort("semicolon parse failed")
  }
  match @csvq.parse_with("a\tb\n1\t2\n", '\t', true, true) {
    Ok(t) => assert_true(t.rows[0] == ["1", "2"])
    Err(_) => abort("tab parse failed")
  }
}

///|
test "parse without header" {
  match @csvq.parse_with("1,2\n3,4\n", ',', false, true) {
    Ok(t) => {
      assert_true(t.headers.length() == 0)
      assert_true(t.count() == 2)
      assert_true(t.column_index("#1") == Some(1))
    }
    Err(_) => abort("headerless parse failed")
  }
}

///|
test "unterminated quote reports position" {
  match @csvq.parse("a,b\n\"oops,2\n") {
    Ok(_) => abort("expected error")
    Err(e) => {
      assert_true(e.line == 2)
      assert_true(e.column == 1)
    }
  }
}

///|
test "quote in unquoted field is an error" {
  match @csvq.parse("a,b\nx\"y,2\n") {
    Ok(_) => abort("expected error")
    Err(e) => assert_true(e.line == 2)
  }
}

///|
test "character after closing quote is an error" {
  match @csvq.parse("a,b\n\"x\"y,2\n") {
    Ok(_) => abort("expected error")
    Err(e) => assert_true(e.line == 2)
  }
}

///|
test "strict column count mismatch is an error" {
  match @csvq.parse("a,b\n1,2,3\n") {
    Ok(_) => abort("expected error")
    Err(e) => assert_true(e.line == 2)
  }
  match @csvq.parse_with("a,b\n1,2,3\n", ',', true, false) {
    Ok(t) => assert_true(t.rows[0].length() == 3)
    Err(_) => abort("non-strict parse failed")
  }
}

///|
test "stringify minimal quoting" {
  let t = must_parse("a,b\nplain,\"with, comma\"\n")
  assert_true(@csvq.stringify(t) == "a,b\r\nplain,\"with, comma\"\r\n")
}

///|
test "round trip preserves table" {
  let t = must_parse("a,b,c\n\"x\ny\",\"q\"\"q\",plain\n,,\n")
  let t2 = must_parse(@csvq.stringify(t))
  assert_true(t2 == t)
}

///|
test "round trip lone empty field" {
  let t = must_parse("a\n\"\"\n")
  let t2 = must_parse(@csvq.stringify(t))
  assert_true(t2 == t)
}

///|
test "select reorders columns" {
  match sample().select(["city", "name"]) {
    Ok(t) => {
      assert_true(t.headers == ["city", "name"])
      assert_true(t.rows[0] == ["Chongqing", "apple"])
    }
    Err(_) => abort("select failed")
  }
}

///|
test "select unknown column errors" {
  match sample().select(["nope"]) {
    Ok(_) => abort("expected error")
    Err(e) => assert_true(e.contains("nope"))
  }
}

///|
test "filter numeric greater than" {
  match sample().filter("amount", ">", "5") {
    Ok(t) => assert_true(t.count() == 2)
    Err(_) => abort("filter failed")
  }
}

///|
test "filter equality and contains" {
  match sample().filter("city", "=", "Chongqing") {
    Ok(t) => assert_true(t.count() == 2)
    Err(_) => abort("filter failed")
  }
  match sample().filter("name", "contains", "an") {
    Ok(t) => {
      assert_true(t.count() == 1)
      assert_true(t.rows[0][0] == "banana")
    }
    Err(_) => abort("filter failed")
  }
}

///|
test "filter not equal and less or equal" {
  match sample().filter("city", "!=", "Chongqing") {
    Ok(t) => assert_true(t.count() == 1)
    Err(_) => abort("filter failed")
  }
  match sample().filter("amount", "<=", "10") {
    Ok(t) => assert_true(t.count() == 2)
    Err(_) => abort("filter failed")
  }
}

///|
test "filter unknown operator errors" {
  match sample().filter("amount", "~~", "1") {
    Ok(_) => abort("expected error")
    Err(_) => ()
  }
}

///|
test "sum avg min max" {
  let t = sample()
  assert_true(t.sum("amount") == Ok(42.5))
  assert_true(t.min("amount") == Ok(Some(2.5)))
  assert_true(t.max("amount") == Ok(Some(30.0)))
  match t.avg("amount") {
    Ok(Some(v)) => assert_true(v > 14.16 && v < 14.17)
    _ => abort("avg failed")
  }
}

///|
test "aggregates skip non numeric cells" {
  let t = must_parse("a\n1\nx\n\n2\n")
  assert_true(t.sum("a") == Ok(3.0))
  let t2 = must_parse("a\nx\ny\n")
  assert_true(t2.avg("a") == Ok(None))
  assert_true(t2.sum("a") == Ok(0.0))
}

///|
test "sort numeric ascending and descending" {
  match sample().sort_by("amount", false) {
    Ok(t) => assert_true(t.rows[0][0] == "banana")
    Err(_) => abort("sort failed")
  }
  match sample().sort_by("amount", true) {
    Ok(t) => assert_true(t.rows[0][0] == "cherry")
    Err(_) => abort("sort failed")
  }
}

///|
test "sort is stable" {
  let t = must_parse("k,v\na,1\nb,2\na,3\n")
  match t.sort_by("k", false) {
    Ok(s) => {
      assert_true(s.rows[0][1] == "1")
      assert_true(s.rows[1][1] == "3")
      assert_true(s.rows[2][1] == "2")
    }
    Err(_) => abort("sort failed")
  }
}

///|
test "head limits rows" {
  assert_true(sample().head(2).count() == 2)
  assert_true(sample().head(99).count() == 3)
  assert_true(sample().head(0).count() == 0)
}

///|
test "parse_number accepts and rejects" {
  assert_true(@csvq.parse_number(" -12.5 ") == Some(-12.5))
  assert_true(@csvq.parse_number("1e3") == Some(1000.0))
  assert_true(@csvq.parse_number(".5") == Some(0.5))
  assert_true(@csvq.parse_number("") == None)
  assert_true(@csvq.parse_number("12a") == None)
  assert_true(@csvq.parse_number("1.2.3") == None)
}
