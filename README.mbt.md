# csvq — MoonBit CSV 解析与查询工具库

用 MoonBit 原创实现的 RFC 4180 CSV 解析/序列化工具库，附带选列、过滤、计数、数值聚合与排序等表格查询操作。核心库零第三方依赖、不做 IO，可在所有 MoonBit 目标上测试；文件与标准输入的命令行入口将在同一套纯函数之上以薄层接入。

> English: csvq is a dependency-free RFC 4180 CSV parser, serializer and table query library written in MoonBit. It supports quoted fields, embedded commas and newlines, `""` escaping, CRLF/LF/CR separators, custom delimiters, position-aware parse errors, and table operations (select, filter, count, sum/avg/min/max, stable sort, head).

## 特性

- **RFC 4180 解析**：引号字段、字段内逗号与换行、双引号转义 `""`、CRLF/LF/CR 分隔、可选 UTF-8 BOM、自定义分隔符（`,` `;` `\t` 等）、可选表头、严格列数校验（可关）。
- **错误定位**：未闭合引号、引号后非法字符、列数不一致等错误带 1 起的行列号。
- **序列化**：最小转义（只在必要时加引号），CRLF 行分隔，保证 `parse(stringify(t)) == t` 往返一致。
- **表格查询**：`count`、`select`（选列重排）、`filter`（`= != > < >= <= contains`，双侧可解析为数字时按数值比较）、`sum/avg/min/max`（跳过非数值单元格）、`sort_by`（稳定排序，升/降序）、`head`。
- **零依赖**：核心库只用 MoonBit 标准库内置类型，不引入第三方包。

## 快速开始

先安装 [MoonBit 工具链](https://www.moonbitlang.com/download)，然后：

```bash
moon check          # 类型检查
moon test           # 运行全部测试
moon run cmd/main   # 运行示例程序
```

示例输出（节选）：

```text
rows: 3
sum(amount): 42.5
city = Chongqing:
name,amount,city
apple,10,Chongqing
cherry,30,Chongqing
```

## 库用法

```moonbit nocheck
match @csvq.parse("name,amount\napple,10\nbanana,2.5\n") {
  Ok(table) => {
    println(table.count())            // 2
    println(table.sum("amount"))      // Ok(12.5)
    match table.filter("amount", ">", "5") {
      Ok(t) => println(@csvq.stringify(t))
      Err(e) => println(e)
    }
  }
  Err(e) => println(e.to_string())    // 带行列号的错误信息
}
```

主要 API：

| API | 说明 |
|---|---|
| `parse(text)` | 逗号分隔、带表头、严格列数 |
| `parse_with(text, delimiter, has_header, strict)` | 自定义分隔符/表头/严格模式 |
| `stringify(table)` / `stringify_with(table, delimiter)` | 序列化，最小转义 |
| `table.count()` | 数据行数 |
| `table.select(columns)` | 选列（可重排） |
| `table.filter(column, op, value)` | 条件过滤 |
| `table.sum/avg/min/max(column)` | 数值聚合 |
| `table.sort_by(column, descending)` | 稳定排序 |
| `table.head(n)` | 前 n 行 |
| `parse_number(text)` | 十进制数字解析（符号/小数/指数） |

无表头时可用 `#0`、`#1` 这类列引用。示例数据见 `examples/sales.csv`。

## 设计说明

- **状态机解析**：逐字符扫描，区分引号字段与非引号字段；引号内换行照常计入行号，错误位置始终准确。
- **纯函数核心**：解析、序列化与查询都不做 IO，因此测试不依赖文件系统与目标平台；CLI 只负责读文件/stdin、解析参数、打印结果。当前仓库先交付库与可运行示例（`cmd/main`），文件/stdin CLI 为下一步，避免把不稳定的 async IO API 耦合进核心库。
- **数值比较**：过滤与排序时，若两侧都能解析为十进制数则按数值比较，否则按字典序；聚合跳过非数值单元格，`avg/min/max` 无数值时返回 `None`。
- **稳定排序**：插入排序实现，保证等值行保持原顺序；面向命令行小表场景，简单可解释。

## 测试

`moon test` 运行 `csvq_test.mbt` 中的黑盒测试，覆盖：基础解析、引号逗号/换行/转义、CRLF 与 CR、空字段与末尾分隔符、空输入、仅表头、BOM 与空行、中文/Unicode、自定义分隔符、无表头模式、三类解析错误的位置、严格列数、最小转义、往返一致性、select/filter 全部运算符、聚合与非数值跳过、稳定排序、head 边界、数字解析。

## 参赛说明

本项目为 MoonBit 线上开源黑客松（12 月赛）参赛项目，本期从零原创开发：核心库、测试、示例与文档均为本期新增工作。AI 辅助用于代码生成、测试与文档，项目目标、技术路径与质量把控由参赛者掌握。

## 许可证与参考

MIT 许可证，见 `LICENSE`。CSV 格式参考 [RFC 4180](https://www.rfc-editor.org/rfc/rfc4180)。
