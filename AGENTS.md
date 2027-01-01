# AGENTS.md

## Project Overview

RangePpoiString は配列とレンジっぽい文字列（`"1-3,5,7"`）を相互変換する Ruby gem。`module_function` のモジュール API と、Ruby の Refinements による `Array#to_s` / `String#to_a` 拡張を提供する。

## Commands

```bash
# テスト実行（デフォルトタスク）
rake test

# 依存関係インストール
bin/setup

# 対話コンソール
bin/console
```

## Architecture

- **本体 API**（`lib/range_ppoi_string.rb`）
  - `RangePpoiString.dump(array)` と `RangePpoiString.parse(string, type: nil)` が本体（`module_function`）。
  - Refinements（`using RangePpoiString` で有効化する `Array#to_s` / `String#to_a(type:)`）はこれらに委譲する薄いラッパー。グローバル汚染なし。
  - `.next` に応答するオブジェクト（Integer、String の各文字など）で動作し、`uniq.sort` で重複排除・ソート後に連続要素をグルーピングする（Ruby 3.2 で stdlib から削除された `SortedSet` は使用しない）。
  - `parse` は既定で文字列の配列を返す。`type: Integer` を渡すと `Integer(el, 10)` で変換し、`nil` と `Integer` 以外の `type` は `ArgumentError` になる。
  - `parse` の `limit:`（既定は `DEFAULT_LIMIT` = 100,000）は全セグメント合計の要素数の上限で、超えると `ParseError`。非負の Integer 以外を渡すと `ArgumentError`。
  - `dump` は、空文字列・`,` を含む文字列・`-` を含む文字列（負の整数の符号を除く）を `ArgumentError` で拒否する。負数やゼロ埋めの数字文字列（`"-2"`、`"01"`）はレンジにまとめず 1 つずつ書く。
- **例外とパース規則**
  - `.next` を持たない要素は `NoNextError`、不正な入力（逆順レンジ・空セグメント・末尾の `-`・`-abc`）は `ParseError`。
  - 負の整数は `ENDPOINT = /(?:-?\d+|[^-]+)/` で扱う。先頭の `-` を許すのは全桁が数字の場合のみ（`-abc` を `ParseError` にするため）。
  - エラーメッセージでは `.inspect` を使う。文字列補間で `to_s` を暗黙に呼ぶと refine 済みの `to_s` が再帰して `SystemStackError` になる。
- **gemspec**: `metadata` に `homepage_uri` を入れていないのは意図的（`source_code_uri` と同じ URI だと `gem build` が重複リンク警告を出すため）。

## Documentation

- **例は実行される**: `test/doc_examples_test.rb` が README.md と `lib/range_ppoi_string.rb` の docstring の例を実行し、書かれた結果と照合する。挙動を変えたら、同じ commit で README と docstring も直す。
  - コードブロックと `@example` の中: `式 #=> 値`、`式 # raises 例外クラス`（どちらも 1 行で書く）
  - README の表: 見出し行が `| Call | Result |` の表の各行。2 列目は `` `値` `` か ``raises `例外クラス` ``
  - 公開メソッドと例外クラスの docstring に検証される例が 1 つも無いと、テストが落ちる。
- **docstring は YARD**（`.yardopts` で Markdown、`@private` は非表示）。YARD は `refine` ブロックの中のメソッドを拾わないので、refinement の説明は `module RangePpoiString` の概要にも書く。
- **`@private` を付けた定数**（`HAVE_NEXT`、`INTEGER`、`ENDPOINT`、`SINGLE_VALUE`、`RANGE_SEGMENT`、`SUPPORTED_TYPES`）は文書上だけ非公開で、`private_constant` にはまだしていない。
- **refinement の例は `using` の行から書く**。例のブロックは 1 つずつ別ファイルとして load されるので、前のブロックの `using` は引き継がれない。

## Testing & Release

- テストフレームワーク: test-unit（`data` マクロによるパラメタライズドテスト）
- CI: Ruby 3.2 / 3.3 / 3.4 / 4.0 の matrix
- リリース: `lib/range_ppoi_string/version.rb` を更新して `master` に push し、`vX.Y.Z` タグを push すると `.github/workflows/release.yml` が RubyGems Trusted Publisher 経由で publish する（API キー不要）。
