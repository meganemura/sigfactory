# frozen_string_literal: true

# Ways to make a value that is nil because a safe call's receiver is nil, each used in every way that a condition's value or a local after it can be. A name that ends in "on" is the same with a receiver that is there.
SOURCE = "class Src\n  def self.maybe(flag) = flag ? 'm'.dup : nil\nend\n"
S = "Src.maybe(flag)&.upcase"
WAYS = {
  "plain" => S,
  "call without &" => "Src.maybe(flag)",
  "ternary" => "([1].first ? #{S} : 's')",
  "ternary else" => "([].first ? 's' : #{S})",
  "if" => "(if [1].first then #{S} else 's' end)",
  "unless" => "(unless [].first then #{S} end)",
  "case" => "(case 1 when Integer then #{S} else 's' end)",
  "case in" => "(case 1; in Integer then #{S}; end)",
  "rescue" => "(#{S} rescue 's')",
  "begin rescue" => "begin; #{S}; rescue; 's'; end",
  "begin ensure" => "begin; #{S}; ensure; 1; end",
  "begin else" => "begin; 1; rescue; 's'; else; #{S}; end",
  "or-write" => "(z ||= #{S})",
  "variable or-write" => "(@z ||= #{S})",
  "chain" => "Src.maybe(flag)&.upcase&.strip",
  "index" => "Src.maybe(flag)&.[](0)",
  "then" => "Src.maybe(flag)&.then { _1.upcase }",
  "then of" => "Src.maybe(flag).then { _1&.upcase }",
  "tap" => "#{S}.tap { }",
  "itself" => "#{S}.itself",
  "proc" => "->(a) { a&.upcase }.call(Src.maybe(flag))",
  "yield self" => "[Src.maybe(flag)].map { _1&.upcase }.first",
  "first of a list" => "[#{S}].first",
  "fetch" => "{ k: #{S} }[:k]",
  "to_i" => "Src.maybe(flag)&.to_i",
  "predicate" => "Src.maybe(flag)&.empty?",
  "frozen" => "Src.maybe(flag)&.frozen?",
  "is_a" => "Src.maybe(flag)&.is_a?(String)",
  "nil?" => "Src.maybe(flag)&.nil?",
  "match" => "Src.maybe(flag)&.match(/m/)",
  "=~" => "Src.maybe(flag)&.=~(/m/)",
  "==" => "Src.maybe(flag)&.==('m')",
  "local before" => "(w = Src.maybe(flag); w&.upcase)",
  "and of and" => "([1].first && #{S})",
  "or of or" => "(Src.maybe(nil) || #{S})",
  "not not" => "(!!#{S})",
  "it" => "Src.maybe(flag)&.then { it }"
}.freeze
USES = {
  "and" => "%s && 1",
  "and two" => "%s && [2].first && 1",
  "and word" => "x = (%s and 1)\nx",
  "a truth" => "%s && true",
  "local else" => "if (x = %s) then 1 else x end",
  "local after" => "x = %s\nx && 1",
  "local after, else" => "x = %s\nif x then 1 else x end",
  "local after, exit" => "x = %s\nreturn 1 if x\nx",
  "local after, unless" => "x = %s\nx unless x",
  "local and local" => "(x = %s) && (y = 1)\ny",
  "local not" => "if !(x = %s) then x else 1 end",
  "local not word" => "if not (x = %s) then x else 1 end",
  "local or exit" => "(x = %s) or return x\n1",
  "local while" => "while (x = %s)\n  return 1\nend\nx",
  "local ternary" => "(x = %s) ? 1 : x",
  "local two" => "if (x = %s) && (y = [1].first) then 1 else x end",
  "local or two" => "if [].first || (x = %s) then 1 else x end",
  "or-write local" => "x = nil\nx ||= %s\nx ? 1 : x",
  "and-write local" => "x = 1\nx &&= %s\nx ? 1 : x",
  "then" => "(%s && 1).then { _1 }",
  "to a list" => "[(%s && 1), 2].first",
  "to a method" => "keep(%s && 1)",
  "case subject" => "case (x = %s) when String then 1 else x end",
  "case in" => "case %s; in String | true | Integer | MatchData then 1; in y then y; end",
  "and of ivar" => "@q = %s\n@q && 1",
  "ivar else" => "(@q = %s) ? 1 : @q",
  "string" => "%s && 1 || nil"
}.freeze
CASES = WAYS.flat_map do |way, made|
  USES.flat_map do |use, form|
    body = form.gsub("%s") { made }.gsub("\n", "\n    ")
    source = "#{SOURCE}class Q\n  def got(flag = nil)\n    #{body}\n  end\n\n  private\n\n  def keep(v) = v\nend\nclass Go\n  def go = Q.new.got(true)\nend\n"
    [["#{way} | #{use}", source, "Q.new.got", "Q#got"]]
  end
end.freeze
