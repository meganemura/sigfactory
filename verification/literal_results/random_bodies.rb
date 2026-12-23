# frozen_string_literal: true

# Random bodies of a def built from literals, tests, returns, blocks, raises,
# and writes, each run in Ruby with every value of its three flags. The values
# it gives have to be among those that LiteralEnds reads from the text, and a
# value it reads that no run gives is counted (a branch that cannot be
# reached, or two tests of one flag).
#
#   ruby random_bodies.rb CHECKOUT [COUNT] [SEED]      in sigfactory's bundle
$LOAD_PATH.unshift(File.join(ARGV.fetch(0), "lib"))
require "sigfactory/literal_ends"

count = ARGV.fetch(1, 20_000).to_i
seed = ARGV.fetch(2, 1).to_i
R = Random.new(seed)
SYMBOLS = %w[:asc :desc :up? :end :nil :"plain" %s(raw) :B].freeze
NUMBERS = %w[1 -2 0x1f 1_000 +7 0b11 100000000000000000000].freeze
ODD = ["\"a\"", ":\"a b\"", "1.5", "2r", ":\"a\#{1}\"", "[:asc]", "true", "f", "it_is", "- 1", "2.-@", ":asc.to_s", "(x = :asc)", "x", ":asc..:desc", "a.then { :asc }", "__method__", "!:asc"].freeze

def value(kind) = R.rand(60).zero? ? ODD.sample(random: R) : (R.rand(12).zero? ? "nil" : (kind == :symbol ? SYMBOLS : NUMBERS).sample(random: R))
def flag = %w[a b c !a !b (a&&b) (b||c)].sample(random: R)

def tail(kind, depth)
  return value(kind) if depth.zero?

  case R.rand(19)
  when 0..3 then value(kind)
  when 4 then "(#{flag} ? #{tail(kind, depth - 1)} : #{tail(kind, depth - 1)})"
  when 5 then "if #{flag}\n#{body(kind, depth - 1)}\nelse\n#{body(kind, depth - 1)}\nend"
  when 6 then "if #{flag}\n#{body(kind, depth - 1)}\nelsif #{flag}\n#{body(kind, depth - 1)}\nend"
  when 7 then "unless #{flag}\n#{body(kind, depth - 1)}\nelse\n#{body(kind, depth - 1)}\nend"
  when 8 then "case a\nwhen true then #{tail(kind, depth - 1)}\nwhen nil, 3 then #{tail(kind, depth - 1)}\n#{"else #{tail(kind, depth - 1)}\n" if R.rand(2).zero?}end"
  when 9 then "case\nwhen #{flag}, #{flag}\n#{body(kind, depth - 1)}\nend"
  when 10 then "return #{tail(kind, 0)}"
  when 11 then "(#{value(kind)} if #{flag})"
  when 12 then "raise(\"no\")"
  when 13 then "begin\n#{body(kind, depth - 1)}\nend"
  when 14 then "begin\n#{body(kind, depth - 1)}\nrescue StandardError\n#{body(kind, depth - 1)}\nend"
  when 15 then "#{flag} && #{value(kind)}"
  when 16 then "case { a: a }\nin { a: true } then #{value(kind)}\nelse #{value(kind)}\nend"
  when 17 then "(#{value(kind)}; #{value(kind)})"
  else "begin\n#{body(kind, depth - 1)}\nensure\n#{body(kind, 0)}\nend"
  end
end

def body(kind, depth)
  lines = Array.new(R.rand(3)) do
    case R.rand(13)
    when 0 then "return #{tail(kind, 0)} if #{flag}"
    when 1 then "return if #{flag}"
    when 2 then "[1, 2].each { |n| return #{value(kind)} if #{flag} }"
    when 3 then "[1].map { next #{value(kind)} if #{flag}; 1 }"
    when 4 then "-> { return #{value(kind)} }.call"
    when 5 then "raise \"no\" if #{flag}"
    when 6 then "x = #{value(kind)}"
    when 7 then "while true\nbreak #{value(kind)} if true\nend"
    when 8 then "return #{value(kind)}, #{value(kind)} if #{flag}"
    when 9 then "define_singleton_method(:odd#{R.rand(100)}) { return #{value(kind)} if a }"
    when 10 then "return *[#{value(kind)}] if #{flag}"
    when 11 then "return(#{flag} ? #{value(kind)} : #{value(kind)}) if #{flag}"
    else value(kind)
    end
  end
  [*lines, tail(kind, depth)].join("\n")
end

counts = Hash.new(0)
$VERBOSE = nil
count.times do
  kind = R.rand(2).zero? ? :symbol : :integer
  text = "def go(a, b, c)\n  f = 1\n  x = 1\n  it_is = :asc\n#{body(kind, 3)}\nend\n"
  found = Sigfactory::LiteralEnds.scan(text).find { _1.line == 1 }
  next counts["none"] += 1 unless found

  holder = Object.new
  begin
    holder.instance_eval(text)
  rescue SyntaxError
    next counts["not Ruby"] += 1
  end
  held = found.values.to_set { eval(_1) }.merge(found.nils ? [nil] : [])
  gave = [true, false].repeated_permutation(3).filter_map do |flags|
    [holder.go(*flags)]
  rescue StandardError
    nil
  end.map(&:first).to_set
  wrong = gave - held
  counts[wrong.empty? ? "right" : "WRONG"] += 1
  counts["with a value no run gives"] += 1 if wrong.empty? && !(held - gave).empty?
  puts "WRONG #{wrong.to_a} not in #{found.values} #{found.nils}\n#{text}" if !wrong.empty? && counts["WRONG"] < 4
end
p counts
