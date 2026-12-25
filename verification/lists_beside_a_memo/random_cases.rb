# frozen_string_literal: true

# Defs put together at random (SEED, COUNT) around `x = @l; x ||= "s"`: the value goes from name to name, into lists, hashes, and blocks,
# and at the end each name takes a String. Ruby runs each one first, and says what the list ends with.
dice = Random.new(ENV.fetch("SEED", "1").to_i)
pick = ->(list) { list[dice.rand(list.size)] }
NAMES = %w[x y z w].freeze
step = lambda do
  a, b, c = Array.new(3) { pick.(NAMES) }
  pick.(["#{a} = #{b}", "#{a} = #{b}", "#{a} = [#{b}].first", "#{a} = { k: #{b} }[:k]", "#{a}, #{b} = #{b}, #{a}", "#{a} = #{b} if #{c}.is_a?(Array)", "#{a} = #{b} unless #{c}.is_a?(String)", "#{a} = (#{c}.is_a?(String) ? #{b} : #{a})",
         "[#{b}].each { |v| #{a} = v }", "#{a} = [#{b}, #{c}].last", "#{a} ||= #{b}", "#{a} = nil\n#{a} ||= #{b}", "#{a} &&= #{b}", "#{a} = same(#{b})", "#{a} = #{b}.then { |v| v }", "#{a} = [#{b}].map { |v| v }.first",
         "case #{b}\nwhen String then #{a} = #{c}\nelse #{a} = #{b}\nend", "#{a} = begin\n  #{b}\nensure\n  #{c}\nend", "#{a} = +\"v\"", "#{a} = +\"v\"", "held = [+\"q\"]\nheld[0] = #{b}\n#{a} = held.last", "#{a} = memo(#{b})", "1.times { #{a} = #{b} }"])
end
count = ENV.fetch("COUNT", "40").to_i
found = []
at = 0
until found.size >= count
  at += 1
  name = "Round#{ENV.fetch("SEED", "1")}x#{at}"
  steps = Array.new(3 + dice.rand(4)) { step.() }
  source = "class #{name}\n  def initialize = @l = [1]\n  def go = @l.last\n  def bad\n    x = @l\n    y = +\"y\"\n    z = +\"z\"\n    w = +\"w\"\n    x ||= +\"s\"\n#{steps.join("\n").gsub(/^/, "    ")}\n    #{pick.(%w[y z w])} << \"t\"\n    1\n  end\n" \
           "  def same(v) = v\n  def memo(v)\n    e = v\n    e ||= +\"e\"\n    e\n  end\nend\n"
  Object.class_eval(source)
  one = Object.const_get(name).new
  begin
    one.bad
  rescue NoMethodError
    next
  end
  # One in ten where the list keeps its number, to see that such a def may keep the type.
  next if one.go.is_a?(Integer) && dice.rand(10) > 0

  found << [name, source, "one = #{name}.new; one.bad; one.go", "#{name}#go"]
end
CASES = found.freeze
