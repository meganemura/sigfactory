# frozen_string_literal: true

# A list handed to a method that gives it back in many ways, changed by the caller through what it got, and read through the first name.
WAYS = {
  "right, another list" => "f.dup", "plain" => "f", "if" => "f.size > 0 ? f : f", "if, one arm" => "f if f.size > 0", "unless" => "unless f.empty? then f end", "or" => "f || [2]", "and" => "f.size && f", "or, second" => "nil || f",
  "case" => "case f.size when 1 then f end", "case in" => "case f; in [*] then f; end", "begin" => "begin; f; end", "rescue" => "begin; raise 'a'; rescue; f; end", "rescue modifier" => "(raise('a') rescue f)", "ensure" => "begin; f; ensure; 1; end",
  "then" => "1.then { f }", "then of it" => "f.then { _1 }", "lambda" => "-> { f }.call", "proc" => "proc { f }.()", "block value" => "[1].map { f }.first", "hash" => "{ k: f }[:k]", "splat" => "[*[f]].first", "write" => "(g = f)", "write or" => "g = nil\n    g ||= f", "loop" => "[1].each { return f }\n    [2]", "while" => "while true do break f end",
  "each" => "f.each { }", "concat" => "f.concat([])", "push" => "f.push", "tap" => "f.tap { }", "freeze no" => "f.itself", "replace" => "f.replace(f)", "sort!" => "f.sort!", "keep_if" => "f.keep_if { true }", "reject!" => "f.reject! { true } || f", "public_send" => "f.public_send(:itself)", "a second method" => "same(f)", "a second, in an if" => "f.empty? ? f : same(f)", "a block" => "yielded { f }", "catch" => "catch(:a) { throw(:a, f) }", "fetch" => "{}.fetch(:a) { f }", "max" => "[f].max_by(&:size)", "array" => "Array(f)", "to_a" => "f.to_a", "flatten no" => "[f].flatten(0).first", "inject" => "[f].inject { |a, _| a }", "values_at" => "[f].values_at(0).first", "dig" => "[f].dig(0)", "sum" => "[f].sum([])", "variable" => "@v = f", "or of a variable" => "@v || (@v = f)"
}.freeze
CASES = WAYS.flat_map do |way, body|
  more = "#{"  def same(a) = a\n" if body.include?("same(")}#{"  def yielded = yield\n" if body.include?("yielded")}"
  head = "class Q\n  def pick(f)\n    #{body}\n  end\n#{more}"
  [["#{way} | a local", "#{head}  def go\n    l = [1]\n    a = pick(l)\n    a << 's'\n    l.last\n  end\nend\n", "Q.new.go", "Q#go"],
   ["#{way} | a variable", "#{head}  def held\n    @l = [1]\n    a = pick(@l)\n    a << 's'\n    1\n  end\n  def kept = @l\nend\n", "q = Q.new; q.held; q.kept", "Q#kept"]]
end.freeze
