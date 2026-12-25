# frozen_string_literal: true

# Variables of one class whose writes read each other, put together at random (SEED, COUNT). Ruby runs each class first, by every order of
# up to four calls, and each class of value it sees in @a is a case of its own, so a type that leaves one out shows as a HOLE.
seed = ENV.fetch("SEED", "1").to_i
count = ENV.fetch("COUNT", "40").to_i
dice = Random.new(seed)
pick = ->(list) { list[dice.rand(list.size)] }
OUT = ["1", "\"s\"", ":x", "2.5", "nil", "[1]", "true"].freeze
read = lambda do |_own|
  other = pick.(%w[@a @b @c])
  pick.([other, other, other, "keep(#{other})", "#{other} || #{pick.(OUT)}", "(#{other} if #{pick.(%w[@a @b @c])})", "[#{other}].first", "#{other}&.to_s", "#{other}.then { |one| one }", "seen_#{other[1]}", "deep_#{other[1]}", "deep_#{other[1]}", "(#{pick.(%w[@a @b @c])} ? #{other} : #{pick.(OUT)})", "{ k: #{other} }[:k]"])
end
CASES = Array.new(count) do |at|
  name = "Wait#{seed}x#{at}"
  writes = %w[@a @b @c].flat_map { |own| ["#{own} = #{read.(own)}", (dice.rand < 0.5 ? "#{own} = #{read.(own)}" : nil)].compact }
  writes += Array.new(1 + dice.rand(2)) { "#{pick.(%w[@a @b @c])} = #{pick.(OUT)}" }
  writes = writes.shuffle(random: dice)
  defs = writes.each_with_index.map { |line, index| "  def w#{index} = #{line}" }
  source = "class #{name}\n#{defs.join("\n")}\n  def seen_a = @a\n  def seen_b = @b\n  def seen_c = @c\n  def mid_a = seen_a\n  def mid_b = keep(seen_b)\n  def mid_c = seen_c\n  def deep_a = mid_a\n  def deep_b = mid_b\n  def deep_c = [mid_c].first\n  private def keep(one) = one\nend\n"
  Object.class_eval(source)
  kind = Object.const_get(name)
  found = {}
  steps = writes.size.times.to_a
  (1..4).each do |size|
    steps.repeated_permutation(size).to_a.sample(400, random: dice).each do |order|
      one = kind.new
      order.each { one.send("w#{_1}") }
      value = one.instance_variable_get(:@a)
      found[value.class] ||= order if one.instance_variable_defined?(:@a)
    end
  end
  Object.send(:remove_const, name)
  found.map { |klass, order| ["#{name} #{klass}", source, "#{name}.new.then { |one| #{order.map { |step| "one.w#{step}" }.join("; ")}; one.instance_variable_get(:@a) }", "#{name}@a"] }
end.flatten(1).freeze
