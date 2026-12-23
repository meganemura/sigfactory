# bin/rails runner buffer_methods.rb   (in a booted app)
# Calls each method that SafeBuffer writes itself with one value at each place, on a SafeBuffer and on the same plain String,
# and prints where the two part: a value only one takes, and a result of another class.
SAFE = ActiveSupport::SafeBuffer
class Texty
  def to_str = "z"
end
VALUES = { "nil" => nil, "Integer" => 65, "Float" => 1.5, "Symbol" => :a, "true" => true, "Array" => ["a"], "Hash" => { a: "b" }, "String" => "a", "SafeBuffer" => "a".html_safe, "to_str" => Texty.new, "Regexp" => /b/, "Range" => (0..1), "Time" => Time.now, "no argument" => :none }.freeze
TEXT = "ab %s"
names = SAFE.public_instance_methods(false).sort - %i[encode_with]
places = names.flat_map { |n| [[n, []]] + (%i[[]= insert bytesplice].include?(n) ? [[n, [0]], [n, [0, 1]]] : []) + (%i[sub gsub sub! gsub!].include?(n) ? [[n, ["a"]]] : []) + (%i[tr tr_s tr! tr_s!].include?(n) ? [[n, ["a"]]] : []) + (%i[[] slice slice!].include?(n) ? [[n, [0]]] : []) }
run = ->(on, name, args) { [:ok, on.public_send(name, *args)] rescue [:raised, $!.class] }
rows = places.flat_map do |name, lead|
  VALUES.map do |kind, value|
    args = value == :none ? lead : [*lead, value]
    one, two = run.(TEXT.html_safe, name, args), run.(+"ab %s", name, args)
    [name, lead, kind, *one, *two]
  end
end
puts "A SafeBuffer takes it, a String raises (String's signature would refuse code that runs):"
rows.select { |r| r[3] == :ok && r[5] == :raised }.group_by { _1.first(2) }.each { |(n, lead), rs| puts "  #{n}#{" after #{lead.inspect}" if lead.any?}: #{rs.map { _1[2] }.join(", ")} -> #{rs.map { _1[4].class }.uniq.join(", ")}" }
puts "", "A String takes it, a SafeBuffer raises:"
rows.select { |r| r[3] == :raised && r[5] == :ok }.group_by { _1.first(2) }.each { |(n, lead), rs| puts "  #{n}#{" after #{lead.inspect}" if lead.any?}: #{rs.map { "#{_1[2]} (#{_1[4]})" }.join(", ")}" }
puts "", "Both take it, and the SafeBuffer's result is no String where the String's is, or the other way round:"
rows.select { |r| r[3] == :ok && r[5] == :ok && r[4].is_a?(String) != r[6].is_a?(String) }.each { |r| puts "  #{r[0]} #{r[2]}: #{r[4].class} beside #{r[6].class}" }
puts "", "What each gives (SafeBuffer or a plain String), over the calls that ran:"
rows.select { _1[3] == :ok }.group_by(&:first).group_by { |_, rs| rs.map { _1[4].class.name }.uniq.sort.join(" | ") }.each { |given, list| puts "  #{given}: #{list.map(&:first).join(" ")}" }
puts "", "Methods SafeBuffer takes from String that give the same class as self:"
rest = (String.public_instance_methods(false) - names).sort
puts "  " + rest.filter_map { |n| v = [[], [1], ["a"], [5, "x"], [1, 2]].lazy.map { |a| run.(TEXT.html_safe, n, a) }.find { _1[0] == :ok }; "#{n}=#{v[1].class}" if v && v[1].is_a?(String) }.join(" ")
