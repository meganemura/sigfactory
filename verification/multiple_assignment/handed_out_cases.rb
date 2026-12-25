# frozen_string_literal: true

# A list written to a variable, given out by the def that writes it in many ways, and changed by a method that takes it from there.
W = "(@x = [1])"
WAYS = {
  "right, an or-write" => "@x ||= [1]", "right, nothing changes it" => :kept,
  "or" => "@x || #{W}", "or, word" => "(@x or #{W})", "ternary" => "@x ? @x : #{W}", "if" => "if @x then @x else #{W} end", "unless" => "unless @x then #{W} else @x end",
  "if written last" => "if @x.nil? then @x = [1] else @x end", "and" => "@x.nil? && #{W} || @x", "case" => "case @x when nil then #{W} else @x end", "case in" => "case @x; in nil then #{W}; else @x; end",
  "begin" => "begin; #{W}; end", "rescue" => "begin; raise 'a' unless @x; @x; rescue; #{W}; end", "rescue modifier" => "(@x || raise('a') rescue #{W})", "ensure" => "begin; @x || #{W}; ensure; 1; end",
  "to a local" => "y = @x || #{W}\n    y", "local or" => "y = @x\n    y || #{W}", "local or-write" => "y = @x\n    y ||= #{W}\n    y", "local then variable" => "y = @x || [1]\n    @x = y", "two targets" => "@x || ((@x, y = [1], 2); @x)",
  "tap" => "@x || #{W}.tap { }", "then" => "@x || #{W}.then { _1 }", "itself" => "@x || #{W}.itself", "return" => "return #{W} unless @x\n    @x", "return or" => "return @x || #{W}", "loop" => "[1].each { return(@x || #{W}) }\n    @x",
  "block value" => "[1].map { @x || #{W} }.first", "in a list" => "[@x || #{W}].first", "in a hash" => "{ k: @x || #{W} }[:k]", "through a method" => "same(@x || #{W})", "chain of writes" => "@x || (@z = @x = [1])", "a getter" => "self.w = [1] unless @x\n    @x",
  "or of a reader" => "x || #{W}", "frozen no" => "@x || (@x = [1].dup)", "constant" => "@x || (@x = Array.new(1, 1))", "index of a hash" => "h[:a] || (h[:a] = [1])", "fetch" => "@x || (@x = h.fetch(:b) { [1] })", "defined" => "defined?(@x) && @x ? @x : #{W}"
}.freeze
CASES = WAYS.flat_map do |way, body|
  text = body == :kept ? "@x || #{W}" : body
  change = body == :kept ? "1" : "v << w"
  extra = +""
  extra << "  attr_reader :x\n" if way == "or of a reader"
  extra << "  def w=(a)\n    @x = a\n  end\n" if way == "a getter"
  extra << "  def same(a) = a\n" if way == "through a method"
  extra << "  def h = (@h ||= {})\n" if text.match?(/\bh\b/)
  source = "class Box\n#{extra}  def v\n    #{text}\n  end\n  def add(w) = #{change}\nend\n"
  [["#{way} | the result", source, "b = Box.new; b.add('s'); b.v", "Box#v"], ["#{way} | the variable", source, "b = Box.new; b.add('s'); b.instance_variable_get(:@x)", "Box@x"]]
end.freeze
