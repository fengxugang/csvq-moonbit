///|
/// csvq: a small RFC 4180 CSV parser, serializer and table query library.
///
/// The core library has no third-party dependencies and performs no IO,
/// so it can be tested on every MoonBit target. File and stdin handling
/// belongs in a thin CLI layer on top of these pure functions.

///|
/// A parsed CSV table. When the input has no header row, `headers` is empty
/// and every record is in `rows`.
#derive(Eq)
pub(all) struct Table {
  headers : Array[String]
  rows : Array[Array[String]]
}

///|
/// A parse failure with a 1-based line and column position.
#derive(Eq)
pub(all) struct ParseError {
  line : Int32
  column : Int32
  message : String
}

///|
pub fn ParseError::to_string(self : ParseError) -> String {
  "CSV parse error at line " +
  self.line.to_string() +
  ", column " +
  self.column.to_string() +
  ": " +
  self.message
}

///|
/// Parse CSV text with a comma delimiter, a header row and strict
/// column-count checking.
pub fn parse(text : String) -> Result[Table, ParseError] {
  parse_with(text, ',', true, true)
}

///|
/// Parse CSV text with a custom delimiter.
///
/// * `has_header`: treat the first record as column names.
/// * `strict`: require every record to have the same number of fields
///   as the first record.
///
/// Supported RFC 4180 features: quoted fields, commas and newlines inside
/// quotes, `""` quote escaping, CRLF / LF / CR record separators and an
/// optional UTF-8 BOM. Completely empty lines are skipped; a line
/// containing `""` is a record with one empty field.
pub fn parse_with(
  text : String,
  delimiter : Char,
  has_header : Bool,
  strict : Bool,
) -> Result[Table, ParseError] {
  if delimiter == '"' || delimiter == '\n' || delimiter == '\r' {
    return Err({
      line: 1,
      column: 1,
      message: "delimiter must not be a quote or newline",
    })
  }
  let chars = text.to_array()
  let n = chars.length()
  let records : Array[Array[String]] = []
  let record_lines : Array[Int32] = []
  let mut i = 0
  if n > 0 && chars[0] == '\u{FEFF}' {
    i = 1
  }
  let mut line = 1
  let mut line_start = i
  while i < n {
    if chars[i] == '\n' {
      i += 1
      line += 1
      line_start = i
      continue
    }
    if chars[i] == '\r' {
      i += 1
      if i < n && chars[i] == '\n' {
        i += 1
      }
      line += 1
      line_start = i
      continue
    }
    let record_line = line
    let record : Array[String] = []
    let mut record_done = false
    while !record_done {
      let field = StringBuilder()
      if i < n && chars[i] == '"' {
        let quote_line = line
        let quote_col = i - line_start + 1
        i += 1
        let mut closed = false
        while i < n && !closed {
          let c = chars[i]
          if c == '"' {
            if i + 1 < n && chars[i + 1] == '"' {
              field.write_char('"')
              i += 2
            } else {
              closed = true
              i += 1
            }
          } else {
            field.write_char(c)
            i += 1
            if c == '\n' {
              line += 1
              line_start = i
            } else if c == '\r' {
              if i < n && chars[i] == '\n' {
                field.write_char('\n')
                i += 1
              }
              line += 1
              line_start = i
            }
          }
        }
        if !closed {
          return Err({
            line: quote_line,
            column: quote_col,
            message: "unterminated quoted field",
          })
        }
        if i < n &&
          chars[i] != delimiter &&
          chars[i] != '\n' &&
          chars[i] != '\r' {
          return Err({
            line,
            column: i - line_start + 1,
            message: "unexpected character after closing quote",
          })
        }
      } else {
        while i < n &&
              chars[i] != delimiter &&
              chars[i] != '\n' &&
              chars[i] != '\r' {
          if chars[i] == '"' {
            return Err({
              line,
              column: i - line_start + 1,
              message: "quote inside unquoted field",
            })
          }
          field.write_char(chars[i])
          i += 1
        }
      }
      record.push(field.to_string())
      if i < n && chars[i] == delimiter {
        i += 1
        if i >= n {
          record.push("")
          record_done = true
        }
      } else {
        record_done = true
      }
    }
    if i < n && (chars[i] == '\n' || chars[i] == '\r') {
      if chars[i] == '\r' {
        i += 1
        if i < n && chars[i] == '\n' {
          i += 1
        }
      } else {
        i += 1
      }
      line += 1
      line_start = i
    }
    records.push(record)
    record_lines.push(record_line)
  }
  if strict && records.length() > 0 {
    let width = records[0].length()
    for idx in 1..<records.length() {
      if records[idx].length() != width {
        return Err({
          line: record_lines[idx],
          column: 1,
          message: "expected " +
          width.to_string() +
          " fields, got " +
          records[idx].length().to_string(),
        })
      }
    }
  }
  if has_header && records.length() > 0 {
    let headers = records[0]
    let rows : Array[Array[String]] = []
    for idx in 1..<records.length() {
      rows.push(records[idx])
    }
    Ok({ headers, rows, })
  } else {
    Ok({ headers: [], rows: records, })
  }
}

///|
fn needs_quotes(field : String, delimiter : Char) -> Bool {
  for c in field {
    if c == delimiter || c == '"' || c == '\n' || c == '\r' {
      return true
    }
  }
  false
}

///|
fn write_record(
  out : StringBuilder,
  record : Array[String],
  delimiter : Char,
) -> Unit {
  for idx in 0..<record.length() {
    if idx > 0 {
      out.write_char(delimiter)
    }
    let field = record[idx]
    if needs_quotes(field, delimiter) ||
      (record.length() == 1 && field.is_empty()) {
      out.write_char('"')
      for c in field {
        if c == '"' {
          out.write_string("\"\"")
        } else {
          out.write_char(c)
        }
      }
      out.write_char('"')
    } else {
      out.write_string(field)
    }
  }
  out.write_string("\r\n")
}

///|
/// Serialize a table with a comma delimiter. Fields are quoted only when
/// necessary, so `parse(stringify(t))` returns an equal table.
pub fn stringify(table : Table) -> String {
  stringify_with(table, ',')
}

///|
/// Serialize a table with a custom delimiter, using CRLF record
/// separators as specified by RFC 4180.
pub fn stringify_with(table : Table, delimiter : Char) -> String {
  let out = StringBuilder()
  if table.headers.length() > 0 {
    write_record(out, table.headers, delimiter)
  }
  for row in table.rows {
    write_record(out, row, delimiter)
  }
  out.to_string()
}

///|
/// Number of data rows (excluding the header).
pub fn Table::count(self : Table) -> Int32 {
  self.rows.length()
}

///|
/// Index of a column by header name, or by a `#<index>` reference such
/// as `#0` for headerless tables.
pub fn Table::column_index(self : Table, name : String) -> Int32? {
  for idx in 0..<self.headers.length() {
    if self.headers[idx] == name {
      return Some(idx)
    }
  }
  if name.has_prefix("#") {
    match parse_number(name[1:].to_owned()) {
      Some(v) => {
        let idx = v.to_int()
        if v == idx.to_double() && idx >= 0 {
          let width = if self.headers.length() > 0 {
            self.headers.length()
          } else if self.rows.length() > 0 {
            self.rows[0].length()
          } else {
            0
          }
          if idx < width {
            return Some(idx)
          }
        }
        None
      }
      None => None
    }
  } else {
    None
  }
}

///|
fn require_column(table : Table, name : String) -> Result[Int32, String] {
  match table.column_index(name) {
    Some(idx) => Ok(idx)
    None => Err("unknown column: " + name)
  }
}

///|
fn cell(row : Array[String], idx : Int32) -> String {
  if idx >= 0 && idx < row.length() {
    row[idx]
  } else {
    ""
  }
}

///|
/// Project a subset of columns, in the given order.
pub fn Table::select(
  self : Table,
  columns : Array[String],
) -> Result[Table, String] {
  let indexes : Array[Int32] = []
  for name in columns {
    match require_column(self, name) {
      Ok(idx) => indexes.push(idx)
      Err(e) => return Err(e)
    }
  }
  let headers = indexes.map(fn(idx) { cell(self.headers, idx) })
  let rows = self.rows.map(fn(row) { indexes.map(fn(idx) { cell(row, idx) }) })
  Ok({ headers, rows, })
}

///|
/// Parse a decimal number. Accepts an optional sign, fraction and
/// exponent; surrounding spaces are ignored. Returns `None` for
/// anything else, including empty strings.
pub fn parse_number(text : String) -> Double? {
  let chars = text.trim().to_owned().to_array()
  let n = chars.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1.0
  if chars[i] == '-' || chars[i] == '+' {
    if chars[i] == '-' {
      sign = -1.0
    }
    i += 1
  }
  let mut value = 0.0
  let mut digits = 0
  while i < n && chars[i] >= '0' && chars[i] <= '9' {
    value = value * 10.0 + (chars[i].to_int() - '0'.to_int()).to_double()
    digits += 1
    i += 1
  }
  if i < n && chars[i] == '.' {
    i += 1
    let mut scale = 0.1
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      value += (chars[i].to_int() - '0'.to_int()).to_double() * scale
      scale /= 10.0
      digits += 1
      i += 1
    }
  }
  if digits == 0 {
    return None
  }
  if i < n && (chars[i] == 'e' || chars[i] == 'E') {
    i += 1
    let mut exp_sign = 1
    if i < n && (chars[i] == '-' || chars[i] == '+') {
      if chars[i] == '-' {
        exp_sign = -1
      }
      i += 1
    }
    let mut exp = 0
    let mut exp_digits = 0
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      exp = exp * 10 + (chars[i].to_int() - '0'.to_int())
      exp_digits += 1
      i += 1
    }
    if exp_digits == 0 {
      return None
    }
    let mut factor = 1.0
    for _ in 0..<exp {
      factor *= 10.0
    }
    if exp_sign > 0 {
      value *= factor
    } else {
      value /= factor
    }
  }
  if i != n {
    return None
  }
  Some(sign * value)
}

///|
fn compare_values(a : String, b : String) -> Int32 {
  match (parse_number(a), parse_number(b)) {
    (Some(x), Some(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    _ => a.lexical_compare(b)
  }
}

///|
/// Keep rows where `column <op> value` holds. `op` is one of
/// `=`, `!=`, `>`, `<`, `>=`, `<=`, `contains`. Comparison is numeric
/// when both sides parse as numbers, otherwise lexicographic.
pub fn Table::filter(
  self : Table,
  column : String,
  op : String,
  value : String,
) -> Result[Table, String] {
  let idx = match require_column(self, column) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if op != "=" &&
    op != "!=" &&
    op != ">" &&
    op != "<" &&
    op != ">=" &&
    op != "<=" &&
    op != "contains" {
    return Err("unknown operator: " + op)
  }
  let rows = self.rows.filter(fn(row) {
    let v = cell(row, idx)
    if op == "contains" {
      v.contains(value)
    } else {
      let cmp = compare_values(v, value)
      if op == "=" {
        cmp == 0
      } else if op == "!=" {
        cmp != 0
      } else if op == ">" {
        cmp > 0
      } else if op == "<" {
        cmp < 0
      } else if op == ">=" {
        cmp >= 0
      } else {
        cmp <= 0
      }
    }
  })
  Ok({ headers: self.headers.copy(), rows, })
}

///|
fn numeric_values(
  table : Table,
  column : String,
) -> Result[Array[Double], String] {
  let idx = match require_column(table, column) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let values : Array[Double] = []
  for row in table.rows {
    match parse_number(cell(row, idx)) {
      Some(v) => values.push(v)
      None => ()
    }
  }
  Ok(values)
}

///|
/// Sum of the numeric values in a column; non-numeric cells are skipped.
pub fn Table::sum(self : Table, column : String) -> Result[Double, String] {
  match numeric_values(self, column) {
    Ok(values) => {
      let mut total = 0.0
      for v in values {
        total += v
      }
      Ok(total)
    }
    Err(e) => Err(e)
  }
}

///|
/// Mean of the numeric values in a column, or `None` when the column
/// has no numeric values.
pub fn Table::avg(self : Table, column : String) -> Result[Double?, String] {
  match numeric_values(self, column) {
    Ok(values) =>
      if values.length() == 0 {
        Ok(None)
      } else {
        let mut total = 0.0
        for v in values {
          total += v
        }
        Ok(Some(total / values.length().to_double()))
      }
    Err(e) => Err(e)
  }
}

///|
/// Smallest numeric value in a column, or `None` when there is none.
pub fn Table::min(self : Table, column : String) -> Result[Double?, String] {
  match numeric_values(self, column) {
    Ok(values) =>
      if values.length() == 0 {
        Ok(None)
      } else {
        let mut best = values[0]
        for v in values {
          if v < best {
            best = v
          }
        }
        Ok(Some(best))
      }
    Err(e) => Err(e)
  }
}

///|
/// Largest numeric value in a column, or `None` when there is none.
pub fn Table::max(self : Table, column : String) -> Result[Double?, String] {
  match numeric_values(self, column) {
    Ok(values) =>
      if values.length() == 0 {
        Ok(None)
      } else {
        let mut best = values[0]
        for v in values {
          if v > best {
            best = v
          }
        }
        Ok(Some(best))
      }
    Err(e) => Err(e)
  }
}

///|
/// Stable sort by a column. Numeric when both compared cells parse as
/// numbers, otherwise lexicographic. The original table is unchanged.
pub fn Table::sort_by(
  self : Table,
  column : String,
  descending : Bool,
) -> Result[Table, String] {
  let idx = match require_column(self, column) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rows = self.rows.copy()
  for i in 1..<rows.length() {
    let current = rows[i]
    let mut j = i - 1
    let mut shifting = true
    while j >= 0 && shifting {
      let cmp = compare_values(cell(rows[j], idx), cell(current, idx))
      let should_shift = if descending { cmp < 0 } else { cmp > 0 }
      if should_shift {
        rows[j + 1] = rows[j]
        j -= 1
      } else {
        shifting = false
      }
    }
    rows[j + 1] = current
  }
  Ok({ headers: self.headers.copy(), rows, })
}

///|
/// First `n` data rows.
pub fn Table::head(self : Table, n : Int32) -> Table {
  let rows : Array[Array[String]] = []
  let limit = if n < self.rows.length() { n } else { self.rows.length() }
  for i in 0..<limit {
    rows.push(self.rows[i])
  }
  { headers: self.headers.copy(), rows, }
}
