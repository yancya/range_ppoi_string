require "test-unit"
require "tempfile"
require "range_ppoi_string"

# README.md と lib の docstring に書いた例を実行し、書かれた結果と実際の挙動が
# 一致することを確かめる。ドキュメントが実装からずれたら、このテストが落ちる。
#
# 検証する記法は 3 つ。
#
#   式 #=> 値                 Ruby のコードブロックと @example の中
#   式 # raises 例外クラス    同上
#   | `式` | `値` |           見出しが "| Call | Result |" の表の行
#                             （2 列目は "raises `例外クラス`" でもよい）
module DocExamples
  ROOT = File.expand_path("..", __dir__)
  README = File.join(ROOT, "README.md")
  LIB = File.join(ROOT, "lib", "range_ppoi_string.rb")

  Block = Struct.new(:path, :line, :lines) do
    def label
      "#{File.basename(path)}:#{line}"
    end
  end

  RESULT = /\A(\s*)(.+?)\s+#=>\s*(.+?)\s*\z/
  RAISES = /\A(\s*)(.+?)\s+# raises ([\w:]+)\s*\z/
  TABLE_HEADER = /\A\|\s*Call\s*\|\s*Result\s*\|/
  TABLE_ROW = /\A\|\s*`([^`]+)`\s*\|\s*(?:`([^`]+)`|raises `([\w:]+)`)\s*\|/

  class << self
    attr_accessor :test_case

    # ```ruby ... ``` で囲まれたコードブロック。
    def fenced_blocks(path)
      blocks = []
      current = nil
      File.readlines(path, chomp: true).each.with_index(1) do |line, number|
        if current
          if line.start_with?("```")
            blocks << current
            current = nil
          else
            current.lines << line
          end
        elsif line.start_with?("```ruby")
          current = Block.new(path, number + 1, [])
        end
      end
      blocks.select { |block| checked?(block) }
    end

    # 見出し行が "| Call | Result |" の Markdown の表。行どうしは独立しているので、
    # 1 行を 1 ブロックにする。ほかの表（例外の一覧など）は対象にしない。
    def table_blocks(path)
      in_table = false
      File.readlines(path, chomp: true).each.with_index(1).filter_map do |line, number|
        in_table = TABLE_HEADER.match?(line) || (in_table && line.start_with?("|"))
        next unless in_table && (match = TABLE_ROW.match(line))

        code, value, error = match.captures
        Block.new(path, number, [value ? "#{code} #=> #{value}" : "#{code} # raises #{error}"])
      end
    end

    # コメント中の @example に続く、字下げされたコード。
    def comment_blocks(path)
      blocks = []
      current = nil
      File.readlines(path, chomp: true).each.with_index(1) do |line, number|
        comment = line[/\A\s*#(.*)\z/, 1]
        if current && comment && (comment.strip.empty? || comment.start_with?("   "))
          current.lines << comment
          next
        end

        if current
          blocks << current
          current = nil
        end
        current = Block.new(path, number + 1, []) if comment&.match?(/\A\s*@example/)
      end
      blocks << current if current
      blocks.select { |block| checked?(block) }
    end

    def checked?(block)
      block.lines.any? { |line| RESULT.match?(line) || RAISES.match?(line) }
    end

    def compile(block)
      block.lines.each_with_index.map { |line, index|
        location = "#{block.path}:#{block.line + index}".inspect
        if (match = RESULT.match(line))
          indent, code, expected = match.captures
          "#{indent}DocExamples.equal(#{location}, (#{expected}), (#{code}))"
        elsif (match = RAISES.match(line))
          indent, code, error = match.captures
          "#{indent}DocExamples.raises(#{location}, #{error}) { #{code} }"
        else
          line
        end
      }.join("\n")
    end

    # `using` はファイルのトップレベルでしか呼べないので、一時ファイルに書き出して load する。
    def run(block, test_case)
      self.test_case = test_case
      Tempfile.create(["doc_example", ".rb"]) do |file|
        file.write(compile(block))
        file.flush
        load file.path
      end
    ensure
      self.test_case = nil
    end

    def equal(location, expected, actual)
      test_case.assert_equal(expected, actual, location)
    end

    def raises(location, error, &block)
      test_case.assert_raise(error, location, &block)
    end
  end
end

class DocExamplesTest < Test::Unit::TestCase
  def self.labeled(blocks)
    blocks.to_h { |block| [block.label, block] }
  end

  readme_blocks = DocExamples.fenced_blocks(DocExamples::README) +
                  DocExamples.table_blocks(DocExamples::README)
  lib_blocks = DocExamples.comment_blocks(DocExamples::LIB)

  data(labeled(readme_blocks))
  test "README example matches the actual behavior" do |block|
    DocExamples.run(block, self)
  end

  data(labeled(lib_blocks))
  test "docstring example matches the actual behavior" do |block|
    DocExamples.run(block, self)
  end

  # 例が 1 つも拾えなくなったとき（記法の変更など）に、上のテストが空振りで通るのを防ぐ。
  test "README has checked examples in code blocks and in the behavior tables" do
    assert { !DocExamples.fenced_blocks(DocExamples::README).empty? }
    assert { DocExamples.table_blocks(DocExamples::README).size >= 20 }
  end

  data(
    "RangePpoiString" => /^module RangePpoiString$/,
    "NoNextError" => /^  class NoNextError\b/,
    "ParseError" => /^  class ParseError\b/,
    "dump" => /^  def dump\b/,
    "parse" => /^  def parse\b/,
    "Array#to_s" => /^    def to_s\b/,
    "String#to_a" => /^    def to_a\b/,
  )
  test "every public module, method and error class has a docstring with a checked example" do |definition|
    lines = File.readlines(DocExamples::LIB, chomp: true)
    index = lines.index { |line| definition.match?(line) }
    assert_not_nil(index, "definition not found: #{definition.inspect}")

    first = index
    first -= 1 while first > 0 && lines[first - 1].match?(/\A\s*#/)
    blocks = DocExamples.comment_blocks(DocExamples::LIB).select { |block|
      (first + 1..index).cover?(block.line)
    }
    assert { !blocks.empty? }
  end
end
