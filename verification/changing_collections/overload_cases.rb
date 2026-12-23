own = ->(call) { { "probe.rb" => "require_relative 'p_pick'\nclass Q\n  def two(x) = P.new.pick(#{call})\nend\n", "p_pick.rb" => "class P\n  def pick(x) = x.first.is_a?(String) ? :text : 1\nend\n", "sig/p.rbs" => "class P\n  def pick: (::Array[::Integer]) -> ::Integer | (::Array[::String]) -> ::Symbol\nend\n" } }
CASES = [
  ["bare untyped", own.("x"), "Q.new.two(['a'])", "Q#two"],
  ["a list of untyped", own.("[x]"), "Q.new.two('a')", "Q#two"],
  ["a list of untyped, by a local", own.("[x].compact"), "Q.new.two('a')", "Q#two"],
  ["a control", own.("['a']"), "Q.new.two('a')", "Q#two"]
].freeze
