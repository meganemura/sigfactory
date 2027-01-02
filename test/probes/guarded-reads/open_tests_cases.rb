# frozen_string_literal: true
# A test of an instance variable that finds a nil, in a def whose reads all
# have a value. A note that hides the nil from the checker must take no value
# from what the test does for it.
TESTS = {
  "ends return" => "@name and return 1",
  "not or" => "!@name || @name.size",
  "not word" => "(not @name) || @name.size",
  "nil or" => "@name.nil? || @name.size",
  "nil and" => "@name.nil? && :none",
  "held and" => "@name.size if @name && @name.size > 1",
  "and write" => "@name &&= @name.upcase",
  "or write" => "@name ||= nil",
  "and and" => "@name && @name.size > 0 && @name.size",
  "and right" => "1 && @name && @name.size",
  "in if" => "(@name && @name.size) ? 1 : 2",
  "in not" => "!(@name && @name.size)",
  "both" => "(@name || @name) && 1",
  "parens" => "(@name) && 1",
  "begin" => "begin; @name; end && 1",
  "local" => "(n = @name) && n.size",
  "statement" => "@name && @name.size\n1",
  "guarded" => "return 0 unless @name\n@name && @name.size",
  "presence and" => "@name.itself && 1",
  "or and" => "false || (@name && 1)",
  "if value" => "if @name && @name.size\n  1\nend",
  "if ends" => "if true\n  @name && @name.size\nend",
  "string" => "\"\#{@name && @name.size}\"",
  "if cond safe" => "@name&.size && 1",
  "safe chain" => "@name&.size&.succ",
  "if nil else" => "@name ? @name : 1",
  "unless else" => "unless @name then 1 else @name.size end",
  "flow unless" => "@name.size if @name\nx = :a\nx = 1 unless @name\nx",
  "flow if nil" => "@name.size if @name\nx = :a\nx = 1 if @name.nil?\nx",
  "flow else" => "@name.size if @name\nif @name\n  x = :a\nelse\n  x = 1\nend\nx",
  "flow and" => "@name.size if @name\nx = :a\n@name.nil? && (x = 1)\nx",
  "flow or" => "@name.size if @name\nx = :a\n@name || (x = 1)\nx",
  "flow not" => "@name.size if @name\nx = :a\n!@name && (x = 1)\nx",
  "ivar unless" => "@name.size if @name\n@size = :a\n@size = 1 unless @name\n@size",
  "arg unless" => "@name.size if @name\nreturn take(1) unless @name\ntake(:a)",
  "ternary arg" => "@name.size if @name\ntake(@name ? :a : 1)",
  "blank string" => "@name.size if @name\n@name.nil? ? \"a\" : 1",
  "elsif" => "@name.size if @name\nif @name\n  :a\nelsif true\n  1\nend",
  "until" => "@name.size if @name\nx = :a\nuntil @name\n  x = 1\n  break\nend\nx",
  "guard" => "@name.size if @name\ncase\nwhen @name then :a\nelse 1\nend",
  "yield" => "@name.size if @name\n[1].map { @name ? :a : 1 }.first",
  "in and if" => "@name.size if @name\n@name && true ? :a : 1",
  "stmt and" => "@name.size if @name\nx = (@name && :a) || 1\nx",
  "safe" => "@name.size if @name\n@name&.size",
  "safe arg" => "@name.size if @name\n[@name&.size].first",
  "narrow after" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nreturn 1 if @name && y.nil?\ny",
  "narrow or" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nreturn y unless @name && y.nil?\n1",
  "loses after" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nif @name\n  raise if y.nil?\nend\ny",
  "raise if" => "@name.size if @name\nx = :a\nraise \"a\" if @name\nx",
  "or literal" => "@name.size if @name\n@name || 1",
  "nil ask" => "@name.size if @name\n@name.nil?",
  "nil ask passed" => "@name.size if @name\ntake(@name.nil?)",
  "while" => "@name.size if @name\nx = :a\nwhile @name\n  break\nend\nx",
  "memo" => "@name.size if @name\nx = :a\n@name ||= (x = 1; \"a\")\nx",
  "return y" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nreturn y if @name.nil?\n1",
  "two" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nreturn 1 if y && @name\ny",
  "last nested" => "@name.size if @name\nif ENV[\"PATH\"]\n  @name ? :a : 1\nend",
  "statement again" => "@name.size if @name\ntake(1) if @name\n:z",
  "safe and" => "@name.size if @name\nx = @name&.size\nx",
  "case" => "@name.size if @name\ncase\nwhen @name then :a\nend",
  "assign if" => "@name.size if @name\nx = if @name then :a else 1 end\nx",
  "safe call chain" => "@name.size if @name\n(@name&.size).to_s",
  "bool" => "@name.size if @name\n!@name",
  "not not" => "@name.size if @name\n!!@name",
  "not ternary" => "@name.size if @name\n!@name ? 1 : :a",
  "unless and" => "@name.size if @name\nunless @name && @name.size > 1\n  return 1\nend\n:a",
  "and" => "@name && label(@name)",
  "and direct" => "@name && @name.size",
  "safe again" => "@name&.size",
  "if" => "if @name\n  @name.size\nend",
  "if else" => "if @name\n  @name.size\nelse\n  :none\nend",
  "unless" => "unless @name\n  :none\nend",
  "ternary" => "@name ? @name.size : :none",
  "nil ternary" => "@name.nil? ? :none : @name.size",
  "return" => "return :none unless @name\n@name.size",
  "bare return" => "return unless @name\n@name.size",
  "return nil?" => "return :none if @name.nil?\n@name.size",
  "or" => "(@name && @name.size) || :none",
  "or alone" => "@name || :none",
  "presence" => "@name.then { _1 }",
  "not" => "!@name && :none",
  "case again" => "case @name\nwhen nil then :none\nelse @name.size\nend",
  "local again" => "x = @name && @name.size\nx",
  "and word" => "(@name and @name.size)",
  "eq" => "@name == nil ? :none : @name.size",
  "is_a" => "@name.is_a?(String) ? @name.size : :none",
  "modifier" => "@name.size if @name",
  "string again" => "[@name && @name.size].first",
  "ivar" => "@size = @name && @name.size\n@size",
  "while again" => "while @name\n  return @name.size\nend\n:none",
  "begin again" => "begin\n  @name.size if @name\nend",
  "pass" => "take(@name && @name.size)",
  "self" => "@name if @name.nil? || @name.size",
  "write beside" => "@name.size if @name\ny = :a\nreturn 1 unless @name || (y = 2)\ny",
  "write beside and" => "@name.size if @name\ny = :a\nreturn 1 if @name && (y = 2)\ny",
  "break" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nloop do\n  break unless @name\n  raise if y.nil?\n  break\nend\ny",
  "while break" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nwhile true\n  break unless @name\n  raise if y.nil?\nend\ny",
  "next" => "@name.size if @name\n[1].map do\n  next 1 unless @name\n  :a\nend.first",
  "raise rescued" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nbegin\n  raise \"a\" unless @name\n  raise \"b\" if y.nil?\nrescue\n  return y\nend\n1",
  "nested ends" => "@name.size if @name\ny = ENV[\"ALSO_NOT\"]\nif @name\n  return 1 if y\n  raise\nelsif y.nil?\n  return :a\nend\ny",
  "other reader" => "@name.size if @name\nraise if @name && other.nil?\nother",
  "other else" => "@name.size if @name\n@name || other ? 1 : other"
}.freeze
CASES = TESTS.map { |name, body| [name, <<~RUBY, "Keeper.new.run", "Keeper#run"] }.freeze
  class Keeper
    def initialize = @name = ENV["NOT_THERE_AT_ALL"]

    def run
      #{body.gsub("\n", "\n    ")}
    end

    private

    def label(name) = name.size

    def other = ENV["ALSO_NOT"]

    def take(size)
      size
    end
  end
RUBY
