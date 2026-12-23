# Random defs over x, a flag, a local, and a helper that may give back what it takes. SEED and COUNT by the environment.
G = Random.new(Integer(ENV.fetch("SEED", "1")))
def pick(*a) = a[G.rand(a.size)]
def cond(d) = pick("full", "full", "!full", "x", "x.nil?", "k > 1", "x.is_a?(String)", "(full)", "full && #{d > 0 ? cond(d - 1) : "x"}", "full || #{d > 0 ? cond(d - 1) : "k > 1"}", "y")
def val(d) = d <= 0 ? pick("x", "y", "1", "full", "nil") : pick("x", "y", "x", "ask(#{val(d - 1)})", "again(#{val(d - 1)}, full)", "x.name", "y.name", "\"\#{#{val(d - 1)}}\"", "(#{cond(1)} ? #{val(d - 1)} : #{val(d - 1)})", "(#{val(d - 1)} || #{val(d - 1)})", "#{pick("x", "y")}.nil?", "#{pick("x", "y")}.itself", "(#{pick("x", "y")}.name if #{cond(1)})", "ask(#{val(d - 1)}).name", "[#{val(d - 1)}]", "(self.put = #{val(d - 1)})".then { ENV["PUT"] ? _1 : "x.to_s" })
def stmt(d) = pick("y = #{val(1)}", "x = #{val(1)}", val(2), val(2), "return #{val(1)} #{pick("if", "unless")} #{cond(1)}", *(d > 0 ? ["if #{cond(1)}\n#{body(d - 1)}\nelse\n#{body(d - 1)}\nend", "unless #{cond(1)}\n#{body(d - 1)}\nend", "[1, 2].each { |k| #{stmt(0)} }", "begin\n#{body(d - 1)}\nensure\n#{stmt(0)}\nend", "case k\nwhen 1 then #{val(1)}\nelse #{val(1)}\nend"] : []))
def body(d) = Array.new(1 + G.rand(3)) { stmt(d) }.join("\n")
FORMS = Array.new(Integer(ENV.fetch("COUNT", "90"))) do |i|
  flag = pick("false", "true", "nil")
  code = "class CASE\n  def go(x, full: #{flag}, k: 1)\n    y = 1\n#{body(2).gsub(/^/, "    ")}\n  end\n  def ask(x) = #{pick("x", "x.nil?", "[x]", "\"\#{x}\"", "x ? 1 : 2", "(x if x)", "1")}\n  def again(x, full) = #{pick("full ? x : 1", "(x.name if full)", "x.name", "x")}\n  def put=(v)\n    1\n  end\nend\n"
  ["r#{i}", ["CASE#go", code, "[false, nil, true, 1].to_h { |f| [f, [1, 2].map { |k| CASE.new.go(value, full: f, k:) }] }"]]
end.to_h
