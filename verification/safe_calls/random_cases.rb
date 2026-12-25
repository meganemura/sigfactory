# Random programs of conditions, locals written in them, and safe calls whose receiver may be nil, for bin/probe:
#
#   SEED=1 COUNT=150 bundle exec bin/probe --checker scarp verification/safe_calls/random_cases.rb
#
# Each source gives an object of one class, or nil or false, by a flag.
SOURCES = "class Src\n  def self.num(on) = on ? 1 : nil\n  def self.word(on) = on ? \"s\" : nil\n  def self.sym(on) = on ? :k : false\n  def self.flo(on) = on ? 1.5 : nil\nend\n"
RND = Random.new(Integer(ENV.fetch("SEED", "1")))
pick = ->(list) { list[RND.rand(list.size)] }
flag = -> { "f#{RND.rand(4)}" }
value = lambda do |deep, locals|
  case RND.rand(deep.zero? ? 6 : 13)
  when 0, 1, 2, 3 then "Src.#{pick.(["num(#{flag.()})&.succ", "word(#{flag.()})&.size", "word(#{flag.()})&.upcase", "word(#{flag.()})&.empty?", "num(#{flag.()})&.zero?", "num(#{flag.()})&.to_f", "sym(#{flag.()})", "word(#{flag.()})"])}"
  when 4 then pick.(%w[nil false 1 "t" :j])
  when 5 then locals.empty? ? "Src.num(#{flag.()})" : pick.(locals)
  when 6, 7 then "(#{value.(deep - 1, locals)} || #{value.(deep - 1, locals)})"
  when 8, 9 then "(#{value.(deep - 1, locals)} && #{value.(deep - 1, locals)})"
  when 10 then "(#{flag.()} ? #{value.(deep - 1, locals)} : #{value.(deep - 1, locals)})"
  when 11 then locals.empty? ? "Src.word(#{flag.()})&.to_sym" : "(#{pick.(locals)} = #{value.(deep - 1, locals)})"
  else locals.empty? ? "Src.word(#{flag.()})" : "(#{pick.(locals)} #{pick.(%w[||= &&=])} #{value.(deep - 1, locals)})"
  end
end
line = lambda do |deep, locals, pad|
  name = pick.(locals)
  write = "#{name} #{pick.(["=", "||=", "||=", "&&=", "&&="])} #{value.(1, locals)}"
  case RND.rand(deep.zero? ? 3 : 9)
  when 0, 1, 2 then "#{pad}#{write}\n"
  when 3 then "#{pad}if #{flag.()}\n#{line.(deep - 1, locals, "#{pad}  ")}#{pad}else\n#{line.(deep - 1, locals, "#{pad}  ")}#{pad}end\n"
  when 4 then "#{pad}#{write} unless #{pick.(locals)}\n"
  when 5 then "#{pad}[1, 2].each do\n#{line.(deep - 1, locals, "#{pad}  ")}#{line.(deep - 1, locals, "#{pad}  ")}#{pad}end\n"
  when 6 then "#{pad}case #{flag.()}\n#{pad}when true\n#{line.(deep - 1, locals, "#{pad}  ")}#{pad}end\n"
  when 7 then "#{pad}#{pick.(["if", "unless"])} (#{write})\n#{line.(deep - 1, locals, "#{pad}  ")}#{pad}end\n"
  else "#{pad}return #{value.(1, locals)} if #{pick.(locals)}\n"
  end
end
CASES = Array.new(Integer(ENV.fetch("COUNT", "60"))) do |n|
  locals = %w[a b]
  body = "    a = #{value.(1, [])}\n    b = #{value.(1, ["a"])}\n#{Array.new(1 + RND.rand(3)) { line.(1, locals, "    ") }.join}    #{pick.(["a", "b", "a || b", "a && b", value.(2, locals)])}\n"
  given = Array.new(4) { pick.(%w[true false]) }.join(", ")
  ["#{ENV.fetch("SEED", "1")}.#{n}", "#{SOURCES}class Q\n  def got(f0, f1, f2, f3)\n#{body}  end\nend\n", "Q.new.got(#{given})", "Q#got"]
end.freeze
