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
- **例外とパース規則**
  - `.next` を持たない要素は `NoNextError`、不正な入力（逆順レンジ・空セグメント・末尾の `-`・`-abc`）は `ParseError`。
  - 負の整数は `ENDPOINT = /(?:-?\d+|[^-]+)/` で扱う。先頭の `-` を許すのは全桁が数字の場合のみ（`-abc` を `ParseError` にするため）。
  - エラーメッセージでは `.inspect` を使う。文字列補間で `to_s` を暗黙に呼ぶと refine 済みの `to_s` が再帰して `SystemStackError` になる。
- **gemspec**: `metadata` に `homepage_uri` を入れていないのは意図的（`source_code_uri` と同じ URI だと `gem build` が重複リンク警告を出すため）。

## Testing & Release

- テストフレームワーク: test-unit（`data` マクロによるパラメタライズドテスト）
- CI: Ruby 3.2 / 3.3 / 3.4 / 4.0 の matrix
- リリース: `lib/range_ppoi_string/version.rb` を更新して `master` に push し、`vX.Y.Z` タグを push すると `.github/workflows/release.yml` が RubyGems Trusted Publisher 経由で publish する（API キー不要）。
