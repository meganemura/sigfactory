# frozen_string_literal: true

# A list written inside the expression that hands it out, as `@x || (@x = [1])`.
# Another method adds a String to what it is handed, so neither the variable nor
# the result may say that the list holds Integers alone.
W = "(@x = [1])"
box = ->(body, more: "", add: "v << w", priv: true) { "class Box\n#{more}  def add(w) = #{add}\n  def got = @x\n#{"\n  private\n\n" if priv}  def v\n    #{body}\n  end\nend\n" }
WAYS = {
  "or, private" => box.("@x || #{W}"), "return two" => box.("@x ||= [1]\n    return @x, 1", add: "v.first << w"), "def rescue" => box.("raise \"a\" unless @x\n    @x\n  rescue\n    #{W}"),
  "def ensure" => box.("@x || #{W}\n  ensure\n    1"), "def else" => box.("1\n  rescue\n    nil\n  else\n    @x || #{W}"), "while break" => box.("while true\n      break @x || #{W}\n    end"),
  "loop break" => box.("loop { break(@x || #{W}) }"), "a hash" => box.("@x || (@x = { a: 1 })", add: "v[:a] = w"), "inner list" => box.("@x || (@x = [[1]])", add: "v.first << w"),
  "case when" => box.("case\n    when @x then @x\n    else #{W}\n    end"), "elsif" => box.("if w0 then [2]\n    elsif @x then @x\n    else #{W}\n    end", more: "  def w0 = false\n"),
  "a local or" => box.("y = nil\n    y || @x || #{W}"), "yield_self" => box.("(@x || #{W}).yield_self { |a| a }"), "not nil" => box.("!@x && #{W} || @x"), "a call between" => box.("inner || #{W}", more: "  def inner = @x\n"),
  "inner private" => box.("inner", more: "  def inner = @x || #{W}\n"), "two names" => box.("@y || (@y = @x = [1])"), "next in a block" => box.("[1].map { next(@x || #{W}) }.first"),
  "catch" => box.("catch(:a) { throw(:a, @x || #{W}) }"), "a lambda" => box.("-> { @x || #{W} }.call"), "an if modifier" => box.("#{W} if @x.nil?\n    @x"), "a nested if" => box.("(@x ? (@x) : (1; #{W}))"),
  "op assign" => box.("@x ||= [1]\n    @x &&= @x"), "begin while" => box.("begin\n      #{W}\n    end while false\n    @x"), "index" => box.("[@x || #{W}][0]"), "tap last" => box.("@x || #{W}.tap { |a| a }"),
  "dig out" => box.("{ a: (@x || #{W}) }.fetch(:a)"), "concat" => box.("@x || #{W}", add: "v.concat([w])"), "push in a local" => box.("@x || #{W}", add: "(a = v; a.push(w))"), "handed on" => box.("@x || #{W}", add: "put(v, w)", more: "  def put(a, w) = a << w\n"),
  "public" => box.("@x || #{W}", priv: false), "control" => box.("@x || #{W}", add: "(v; 1)")
}.freeze
CASES = WAYS.flat_map { |name, source| [["#{name} | v", source, "b = Box.new; b.add('s'); b.send(:v)", "Box#v"], ["#{name} | got", source, "b = Box.new; b.add('s'); b.got", "Box#got"]] }.freeze
