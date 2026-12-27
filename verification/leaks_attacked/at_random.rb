# Random small gems whose classes share names of methods and variables. The
# forms have no verdict: compare the rows of two checkouts. RSEED picks the
# programs and RN says how many.
SEED = (ENV["RSEED"] || 1).to_i; R = Random.new(SEED)
FORMS = (1..(ENV["RN"] || 40).to_i).map do |i|
  s = ->(*a) { a.sample(random: R) }
  names = %w[take pack fill read add]
  vars = %w[@tone @list @map]
  klasses = %w[Desk Box Crate Lid]
  vals = ['"a"', "1", "nil", "JSON.parse(t)", "JSON.parse(t)[0]", ":x", "[1]", "[JSON.parse(t)]", "{a: 1}", "@tone", "@list", "Desk.new", "read(1)"]
  body = lambda do |own|
    Array.new(R.rand(1..3)) do
      s.("#{s.(*vars)} = #{s.(*vals)}", "@list << #{s.(*vals)}", "@list.push(#{s.(*vals)}, #{s.(*vals)})", "@map[:k] = #{s.(*vals)}", "@list.concat(JSON.parse(t))", "@map.merge!(JSON.parse(t))",
         "#{s.("Desk", "Box", "Crate")}.new.#{s.(*names)}(#{s.(*vals)})", "#{s.(*names)}(#{s.(*vals)})", "#{s.("Desk", "Box")}.new.send(#{s.(":take", ":pack", i.odd? ? "t" : ":fill")}, #{s.(*vals)})", "return #{s.(*vals)} if t", "[#{s.(*vals)}].each { |v| #{s.(*names)}(v) }", "x = #{s.(*vals)}; #{s.(*names)}(x)")
    end.push(s.(*vals)).map { "    #{_1}\n" }.join
  end
  code = +"require \"json\"\nmodule Toned\n  def #{s.(*names)}(t)\n#{body.(0)}  end\nend\n"
  sig = +""
  klasses.each_with_index do |k, n|
    up = n > 0 && R.rand(4) == 0 ? " < Desk" : ""
    code << "class #{k}#{up}\n" << (R.rand(3) == 0 ? "  include Toned\n" : "") << "  def initialize\n    @tone = \"a\"\n    @list = [#{s.("1", '"a"', "")}]\n    @map = {a: #{s.("1", '"b"')}}\n  end\n"
    sig << "class #{k}\n"
    own = names.sample(R.rand(2..5), random: R)
    own.each { |m| code << (R.rand(5) == 0 ? "  private\n" : "") << "  def #{m}(t)\n#{body.(k)}  end\n" }
    if R.rand(6) == 0 then code << "  def #{own.first}(t) = JSON.parse(t)\n" end
    code << "end\n"
    own.each { |m| sig << "  def #{m}: (#{s.("String", "Integer", "Array[Integer]", "Desk")} t) -> #{s.("String", "Integer", "Array[Integer]", "Hash[Symbol, Integer]", "Desk")}\n" if R.rand(3) > 0 }
    sig << "  @tone: String\n" if R.rand(2) == 0
    sig << "  @list: Array[#{s.("Integer", "String")}]\n" if R.rand(3) > 0
    sig << "  @map: Hash[Symbol, #{s.("Integer", "String")}]\n" if R.rand(3) > 0
    sig << "end\n"
  end
  code << "def go(t)\n" << Array.new(R.rand(4..14)) { "  #{s.("Desk", "Box", "Crate", "Lid")}.new.#{s.(*names)}(#{s.('"a"', "1", "JSON.parse(t)", "nil", "[1]")})\n" }.join << "end\n"
  ["r#{SEED}-#{i}", {"lib/desk.rb" => code}, sig, "", "true"]
end
