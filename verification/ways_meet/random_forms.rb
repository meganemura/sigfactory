# frozen_string_literal: true

# Random classes in a booted shop, in which the forms that several typing rules read stand side by side: locals and variables written by `=`, `||=`, several targets, and `case ... in`; safe calls and conditions in conditions; private methods with parameters; writers that a send reaches; moved dates, lengths of time, and records. For verification/constant_elements/shop_groups.rb:
#
#   SEED=1 COUNT=60 FORMS=verification/ways_meet/random_forms.rb ruby verification/constant_elements/shop_groups.rb
#
# Names are the class's own, since many rules ask by the name alone. Each class is asked with four rows of flags, for what the method gives and for two variables. A class holds few forms, since one value with no type takes the types of all that it reaches.
RND = Random.new(Integer(ENV.fetch("SEED", "1")))
SOURCES = <<~RUBY
  class Zsrc
    def self.num(on) = on ? 1 : nil
    def self.word(on) = on ? "s" : nil
    def self.day(on) = on ? Date.tomorrow : nil
    def self.span(on) = on ? 2 * 1.day : nil
    def self.time(on) = on ? Time.current.beginning_of_day : nil
    def self.row(on) = on ? Order.new : nil
    def self.yes(on) = on ? true : false
  end
RUBY
pick = ->(list) { list[RND.rand(list.size)] }
flag = -> { "f#{RND.rand(4)}" }
source = lambda do
  f = flag.()
  pick.(["Zsrc.num(#{f})", "Zsrc.word(#{f})", "Zsrc.day(#{f})", "Zsrc.span(#{f})", "Zsrc.time(#{f})", "Zsrc.row(#{f})", "Zsrc.yes(#{f})",
         "Zsrc.num(#{f})&.succ", "Zsrc.word(#{f})&.size", "Zsrc.day(#{f})&.beginning_of_month", "Zsrc.time(#{f})&.to_date", "Zsrc.word(#{f})&.empty?",
         "Zsrc.span(#{f})&.ago", "Date.current", "Date.yesterday", "1.day", "nil", "3"])
end
value = lambda do |deep, names|
  case RND.rand(deep.zero? ? 6 : 11)
  when 0, 1, 2, 3 then source.()
  when 4, 5 then names.empty? ? source.() : pick.(names)
  when 6 then "(#{value.(deep - 1, names)} || #{value.(deep - 1, names)})"
  when 7 then "(#{value.(deep - 1, names)} && #{value.(deep - 1, names)})"
  when 8 then "(#{flag.()} ? #{value.(deep - 1, names)} : #{value.(deep - 1, names)})"
  else "help(#{value.(deep - 1, names)}, #{value.(deep - 1, names)})"
  end
end
line = lambda do |deep, names, pad|
  name = pick.(names)
  local = pick.(%w[a b])
  more = -> { line.(deep - 1, names, "#{pad}  ") }
  case RND.rand(deep.zero? ? 8 : 15)
  when 0, 1, 2 then "#{pad}#{name} = #{value.(1, names)}\n"
  when 3 then "#{pad}#{name} ||= #{value.(1, names)}\n"
  when 4, 5 then "#{pad}#{name}, #{pick.(names - [name])} = #{value.(1, names)}, #{value.(0, names)}\n"
  when 6 then "#{pad}#{pick.(["self.kept = #{value.(1, names)}", "send(:kept=, #{value.(1, names)})", "keep(#{value.(1, names)})"])}\n"
  when 7 then "#{pad}#{name}, #{pick.(names - [name])} = two(#{flag.()})\n"
  when 8 then "#{pad}if #{flag.()}\n#{more.()}#{pad}else\n#{more.()}#{pad}end\n"
  when 9 then "#{pad}#{pick.(%w[if unless])} (#{name} = #{value.(1, names)})\n#{more.()}#{pad}else\n#{more.()}#{pad}end\n"
  when 10, 11 then "#{pad}case #{value.(0, names)}\n#{pad}in Integer | String\n#{more.()}#{pad}in Date => #{local}\n#{more.()}#{pad}else\n#{more.()}#{pad}end\n"
  when 12 then "#{pad}[1, 2].each do\n#{more.()}#{pad}end\n"
  when 13 then "#{pad}return #{value.(1, names)} if #{pick.(names)}\n"
  else "#{pad}#{local} = begin\n#{pad}  #{value.(1, names)}\n#{pad}rescue\n#{pad}  #{value.(0, names)}\n#{pad}end\n"
  end
end
Array.new(Integer(ENV.fetch("PARTS", "1"))) do |part|
  built = Array.new(Integer(ENV.fetch("COUNT", "60"))) do |n|
    names = RND.rand(3).zero? ? %w[a b @x @y] : %w[a b @x]
    body = "    a = #{value.(1, [])}\n    b = #{value.(1, %w[a])}\n    @x = #{value.(0, %w[a b])}\n#{Array.new(1 + RND.rand(2)) { line.(1, names, "    ") }.join}    #{value.(1, names)}\n"
    help = pick.(["p && q", "p || q", "p.nil? ? q : p", "p", "q"])
    "class Zr#{n}\n  attr_reader :x, :y, :kept\n\n  def got(f0, f1, f2, f3)\n#{body}  end\n\n  private\n\n  attr_writer :kept\n\n  def two(on) = on ? [Date.tomorrow, 1.day] : [1, nil]\n\n  def keep(v)\n    @y = v\n    nil\n  end\n\n  def help(p, q) = #{help}\nend\n".gsub(/\b(?:kept|keep|help|two|x|y)\b/) { "#{_1}#{n}" }
  end
  asked = built.each_index.flat_map do |n|
    Array.new(4) { Array.new(4) { pick.(%w[true false]) }.join(", ") }.uniq.flat_map do |flags|
      ["Zr#{n}.new.got(#{flags})", *%w[x y kept].map { |name| "(z = Zr#{n}.new; z.got(#{flags}); z.#{name}#{n})" }]
    end
  end
  files = { "app/services/zsrc.rb" => SOURCES, "app/services/qq.rb" => "class Qq\n#{asked.each_with_index.map { |ask, n| "  def zq#{n} = #{ask}\n" }.join}end\n" }
  built.each_with_index { |text, n| files["app/services/zr#{n}.rb"] = text }
  ["seed #{ENV.fetch("SEED", "1")} part #{part}", files, "Qq"]
end
