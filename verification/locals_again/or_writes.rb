# frozen_string_literal: true

# Tables for mixed.rb (TABLES=or_writes.rb): writes that keep some of what the local held, `x ||= V` and `x &&= V`,
# in each place where they may run or not, on first values that are true, false, nil, or one of two.
%i[FIRST VALUES WRITES].each { Object.send(:remove_const, _1) }
FIRST = {
  "a number" => "x = Src.int", "a word" => "x = Src.word", "nil" => "x = nil", "false" => "x = false", "true" => "x = true", "a word or nil" => "x = Src.maybe(flag)", "yes or no" => "x = flag", "no or yes" => "x = !flag",
  "a number or nil" => "x = flag ? 6 : nil", "nil or a number" => "x = flag ? nil : 6", "a number or false" => "x = flag ? 6 : false", "false or nil" => "x = flag ? false : nil", "untyped" => "x = Src.any(5)", "untyped nil" => "x = Src.any(nil)", "none" => nil,
  "in a branch" => "x = Src.int if flag", "in both branches" => "if flag\n  x = 6\nelse\n  x = \"w\"\nend", "in one of two" => "if flag\n  x = 6\nelse\n  Src.int\nend", "twice" => "x = Src.int\nx = Src.word if flag", "by an or" => "x ||= Src.maybe(flag)",
  "in a block" => "x = nil\n[1].each { x = 6 }", "in a loop" => "x = nil\n2.times { |i| x = i if flag }", "in a rescue" => "begin\n  x = Src.int\n  Src.risky(flag)\nrescue KeyError\n  x = :k\nend", "in a cut body" => "begin\n  x = Src.int\n  x = Src.risky(flag)\n  x = :k\nrescue KeyError\n  nil\nend",
  "a list" => "x = [1]", "a list or nil" => "x = flag ? [1] : nil", "a hash" => "x = { k: 1 }", "by a pair" => "x, z = Src.pair(6)", "a constant" => "x = String", "a test" => "x = Src.int == 6", "nil by a call" => "x = [1].index(flag ? 1 : 2)", "by a case" => "case flag\nwhen true then x = 6\nwhen false then x = nil\nend",
  "a copy" => "y = flag ? 6 : nil\nx = y", "a range" => "x = (1..2)", "a float" => "x = 1.5", "a safe call" => "x = Src.maybe(flag)&.size"
}.freeze
VALUES = { "a number" => "Src.int", "a word" => "Src.word", "nil" => "nil", "false" => "false", "a symbol" => ":s", "maybe" => "Src.maybe(flag)", "maybe not" => "Src.maybe(!flag)", "yes or no" => "flag", "a list" => "[1]", "an empty list" => "[]", "an empty hash" => "{}", "untyped" => "Src.any(1.5)", "itself" => "x", "its text" => "x.to_s", "a list of it" => "[x]" }.freeze
one = { "or" => "x ||= V", "and" => "x &&= V" }
WRITES = one.flat_map do |name, write|
  other = name == "or" ? "and" : "or"
  {
    name => write, "#{name}, with parentheses" => "(#{write})", "#{name} in an if" => "if flag\n  #{write}\nend", "#{name} by a modifier" => "#{write} if flag", "#{name} by unless" => "#{write} unless flag", "#{name} where it is nil" => "#{write} if x.nil?", "#{name} where it is set" => "#{write} if x",
    "#{name}, twice" => "#{write}\n#{write.sub("V", ":t")}", "#{name}, then #{other}" => "#{write}\n#{one[other].sub("V", ":t")}", "#{other}, then #{name}" => "#{one[other].sub("V", ":t")}\n#{write}", "#{name}, then a write" => "#{write}\nx = :t if flag", "a write, then #{name}" => "x = :t if flag\n#{write}",
    "#{name} in a block" => "[1].each { #{write} }", "#{name} in a loop" => "2.times do\n  #{write}\n  x = nil if flag\nend", "#{name} in a while" => "i = 0\nwhile (i += 1) < 3\n  #{write}\n  x = :t\nend", "a write after #{name} in a while" => "i = 0\nwhile (i += 1) < 3\n  x = :t\n  #{write}\nend",
    "#{name} in a cut body" => "begin\n  #{write}\n  Src.risky(flag)\nrescue KeyError\n  nil\nend", "#{name} in a rescue" => "begin\n  Src.risky(flag)\nrescue KeyError\n  #{write}\nend", "#{name} after a cut write" => "begin\n  x = :t\n  Src.risky(flag)\nrescue KeyError\n  #{write}\nend",
    "#{name} in an ensure" => "begin\n  Src.risky(false)\nensure\n  #{write}\nend", "#{name} by a rescue modifier" => "x #{name == "or" ? "||=" : "&&="} (Src.risky(flag) rescue V)", "#{name} of a cut value" => "(x #{name == "or" ? "||=" : "&&="} Src.risky(flag)) rescue nil", "#{name} of a begin" => "x #{name == "or" ? "||=" : "&&="} begin\n  z = V\n  z\nend",
    "#{name} of a write" => "x #{name == "or" ? "||=" : "&&="} (x = V)", "#{name} of a chain" => "x #{name == "or" ? "||=" : "&&="} y ||= V", "#{name} into another" => "y = (#{write})\nx = y", "#{name} handed on" => "Src.any(#{write})", "#{name} in a condition" => "if (#{write})\n  Src.int\nend", "#{name} behind an and" => "flag && (#{write})",
    "#{name} before an and" => "(#{write}) && (x = :t)", "#{name} before an or" => "(#{write}) || (x = :t)", "#{name} with a return" => "x #{name == "or" ? "||=" : "&&="} (return :r)", "#{name} with a raise" => "x #{name == "or" ? "||=" : "&&="} (raise ZeroDivisionError)", "#{name} of an if" => "x #{name == "or" ? "||=" : "&&="} (V if flag)",
    "#{name} of an or" => "x #{name == "or" ? "||=" : "&&="} (Src.maybe(flag) || V)", "#{name} of an and" => "x #{name == "or" ? "||=" : "&&="} (Src.maybe(flag) && V)", "#{name} in a case" => "case flag\nwhen true then #{write}\nend", "#{name} in a tap" => "Src.any(1).tap { #{write} }", "#{name} in a lambda" => "go = -> { #{write} }\ngo.call",
    "#{name} in a text" => "\"\#{#{write}}\"", "#{name} in an op" => "#{write}\nx = [x]", "#{name}, changed" => "#{write}\nx << \"z\" if x.is_a?(Array)", "#{name} in a list" => "[#{write}]", "#{name} over lines" => "x #{name == "or" ? "||=" : "&&="}\n  V"
  }.to_a
end.to_h.freeze
