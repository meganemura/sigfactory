# frozen_string_literal: true

# What comes into a list or a hash after it is written, and types whose parentheses count.
d = ->(body) { "class Desk\n#{body.gsub(/^/, "  ")}\nend\n" }
S = "JSON.parse('\"s\"')"
L = "@l of Desk"
list = ->(add) { d["def initialize\n  @l = [1]\nend\ndef add\n  #{add.gsub("\n", "\n  ")}\nend\ndef l = @l"] }
LIST = d["@l: Array[Integer]\ndef l: () -> Array[Integer]"]
hash = ->(add) { d["def initialize\n  @h = { a: 1 }\nend\ndef add\n  #{add.gsub("\n", "\n  ")}\nend\ndef h = @h"] }
HASH = d["@h: Hash[Symbol, Integer]\ndef h: () -> Hash[Symbol, Integer]"]
put = ->(name, add) { [name, list[add], LIST, L, "k = Desk.new; k.add; k.l.any?(String)"] }
kept = ->(name, add) { [name, hash[add], HASH, "@h of Desk", "k = Desk.new; k.add; k.h.values.any?(String)"] }
FORMS = [
  put["map!", "@l.map! { #{S} }"],
  put["collect! by symbol", "@l.map!(&:to_s)"],
  put["insert", "@l.insert(0, #{S})"],
  put["index", "@l[3] = #{S}"],
  put["fill block", "@l.fill { #{S} }"],
  put["replace", "@l.replace(JSON.parse('[\"s\"]'))"],
  put["op assign", "@l[0] &&= #{S}"],
  put["or assign", "@l[5] ||= #{S}"],
  put["multiple write", "@l[0], x = #{S}, 1\nx"],
  put["local alias", "a = @l\na << #{S}"],
  put["tap", "@l.tap { |a| a << #{S} }"],
  put["then", "@l.then { |a| a.push(#{S}) }"],
  put["send", "@l.send(:push, #{S})"],
  put["method object", "@l.method(:push).call(#{S})"],
  put["each to proc", "[#{S}].each(&@l.method(:<<))"],
  put["splat push", "@l.push(*JSON.parse('[\"s\"]'))"],
  put["for index", "for @l[0] in [#{S}] do end"],
  put["rescue index", "begin\n  raise \"s\"\nrescue => @l[0]\n  @l[0] = @l[0].message.then { |m| JSON.parse(m.to_json) }\nend"],
  put["through a class", "Sink.new.take(@l)"].then { |n, r, s, w, e| [n, r + "class Sink\n  def take(given) = given << #{S}\nend\n", s, w, e] },
  put["through a hash", "h = { a: @l }\nh[:a] << #{S}"],
  put["through each", "[@l].each { |a| a << #{S} }"],
  put["kept elsewhere", "@m = @l\n@m << #{S}"],
  put["typed as Object", "o = [@l, 1].first\no << #{S} if o.is_a?(Array)"],
  kept["store", "@h.store(:b, #{S})"],
  kept["merge!", "@h.merge!(JSON.parse('{\"b\":\"s\"}', symbolize_names: true))"],
  kept["update block", "@h.update({ a: 2 }) { #{S} }"],
  kept["transform_values!", "@h.transform_values! { #{S} }"],
  kept["fetch or", "@h[:z] ||= #{S}"],
  ["default of a hash", d["def initialize\n  @h = Hash.new { |t, k| t[k] = #{S} }\nend\ndef x = @h[:a]"], d["@h: Hash[Symbol, Integer]\ndef x: () -> Integer?"], "@h of Desk", "Desk.new.x.is_a?(String)"],
  ["nested list", d["def initialize\n  @g = { a: [1] }\nend\ndef add = @g[:a] << #{S}\ndef g = @g"], d["@g: Hash[Symbol, Array[Integer]]\ndef g: () -> Hash[Symbol, Array[Integer]]"], "@g of Desk", "k = Desk.new; k.add; k.g[:a].any?(String)"],
  ["nested index", d["def initialize\n  @g = [[1]]\nend\ndef add = @g[0][0] = #{S}\ndef g = @g"], d["@g: Array[Array[Integer]]\ndef g: () -> Array[Array[Integer]]"], "@g of Desk", "k = Desk.new; k.add; k.g[0].any?(String)"],
  ["set", "require \"set\"\n" + d["def initialize\n  @s = Set.new([1])\nend\ndef add = @s << #{S}\ndef s = @s"], d["@s: Set[Integer]\ndef s: () -> Set[Integer]"], "@s of Desk", "k = Desk.new; k.add; k.s.any?(String)"],
  ["constant list", "class Desk\n  L = [1]\n  def add = L << #{S}\n  def x = L\nend\n", d["L: Array[Integer]\ndef x: () -> Array[Integer]"], "the result of Desk#x", "k = Desk.new; k.add; k.x.any?(String)"],
  ["text changed in place", d["def initialize\n  @l = [+\"1\"]\nend\ndef add = @l << JSON.parse('1')\ndef l = @l"], d["@l: Array[String]\ndef l: () -> Array[String]"], L, "k = Desk.new; k.add; k.l.any?(Integer)"],
  # parentheses that say something
  ["proc in a list, nil inside", d["def initialize\n  @l = [-> { nil }]\nend\ndef l = @l"], d["@l: Array[(^() -> Integer)]\ndef l: () -> Array[(^() -> Integer)]"], L, "Desk.new.l[0].call.nil?"],
  ["proc or nil", d["def initialize\n  @l = [-> { rand > 2 ? 1 : nil }]\nend\ndef l = @l"], d["@l: Array[(^() -> Integer)?]\ndef l: () -> Array[(^() -> Integer)?]"], L, "Desk.new.l[0].call.nil?"],
  ["proc or nil by |", d["def initialize\n  @l = [-> { rand > 2 ? 1 : nil }]\nend\ndef l = @l"], d["@l: Array[(^() -> Integer) | nil]\ndef l: () -> Array[(^() -> Integer) | nil]"], L, "Desk.new.l[0].call.nil?"],
  ["tuple of union", d["def initialize\n  @l = [[1, rand > 2 ? 1 : \"s\"]]\nend\ndef l = @l"], d["@l: Array[[Integer, Integer]]\ndef l: () -> Array[[Integer, Integer]]"], L, "Desk.new.l[0].any?(String)"],
  ["hash union value", d["def initialize\n  @h = { a: 1, b: \"s\" }\nend\ndef h = @h"], d["@h: Hash[Symbol, Integer]\ndef h: () -> Hash[Symbol, Integer]"], "@h of Desk", "Desk.new.h.values.any?(String)"]
].freeze
