# frozen_string_literal: true

# Random small gems with checks: at the head of a method, right before a
# call, two on one line, over several lines, with defaults, keywords, blocks,
# and a second definition by each way that at_random.rb has not. Like there,
# compare the rows of two checkouts. RSEED and RN as in at_random.rb.
SEED = (ENV["RSEED"] || 1).to_i
R = Random.new(SEED)
FORMS = (1..(ENV["RN"] || 40).to_i).map do |i|
  s = ->(*a) { a.sample(random: R) }
  classes = %w[Desk Box Crate]
  names = %w[take pack fill]
  types = { "String" => '"a"', "Integer" => "1", "::Desk" => "Desk.new" }
  code = +"require \"json\"\n"
  sig = +""
  text = ["require \"json\"\n"]
  classes.each_with_index do |k, n|
    text << "class #{k}#{" < Desk" if n > 0 && R.rand(4) == 0}\n"
    sig << "class #{k}\n"
    if R.rand(2) == 0
      type = s.(*types.keys)
      text << s.("  def initialize(one)\n    raise TypeError unless #{type} === one\n    @one = one\n  end\n", "  def initialize(one) = @one = one\n")
      sig << "  @one: #{type}\n  def initialize: (#{type} one) -> void\n"
    else
      text << "  def initialize(one = nil); end\n"
    end
    names.sample(R.rand(2..3), random: R).each do |m|
      type = s.(*types.keys)
      key = R.rand(3) == 0
      head = s.("raise unless #{type} === item", "raise TypeError unless #{type} === item", "raise TypeError, \"no\" unless #{type} === item", "item", "raise unless item.is_a?(#{type.delete_prefix("::")})", "return item unless #{type} === item")
      given = key ? s.("item:", "item: JSON.parse(\"1\")") : s.("item", "item = JSON.parse(\"1\")", "item = 1")
      yields = s.("", "", "yield item\n    ", "yield 1; yield item\n    ", "[1].each(&block)\n    ")
      block = yields.include?("&block") ? ", &block" : ""
      text << "  def #{m}(#{given}#{block})\n    #{head}\n    #{yields}item\n  end\n"
      text << "  def #{m}(#{given}); item; end; def #{m}(#{given}); raise unless #{type} === item; item; end\n" if R.rand(10) == 0
      opt = given.include?("=") || given.include?("JSON")
      sig << "  def #{m}: (#{key ? "#{"?" if opt}item: #{type}" : "#{"?" if opt}#{type} item"})#{" ?{ (#{type}) -> void }" unless yields.empty?} -> #{s.(type, "untyped")}\n"
    end
    call = lambda do |v|
      s.("one.#{s.(*names)}(#{v})", "one.#{s.(*names)}(item: #{v})", "one.\n      #{s.(*names)}(#{v})", "one.#{s.(*names)}(#{v}) or return", "a = one.#{s.(*names)}(#{v})", "one.#{s.(*names)}(#{v}); one.#{s.(*names)}(#{v})", "one.#{s.(*names)}(\n      #{v}\n    )", "#{s.(*classes)}.new(#{v})", "if one.#{s.(*names)}(#{v}) then 1 end")
    end
    text << "  def go#{n}(t)\n    one = #{s.(*classes)}.new(1)\n"
    R.rand(2..5).times do
      type = s.(*types.keys)
      text << "    v = #{s.("JSON.parse(t)", types[type], "t")}\n" << "    #{s.("raise unless #{type} === v", "raise unless #{type} === v", "raise TypeError unless #{type} === v", "raise unless #{type} === v; ", "p v")}\n" << "    #{call.("v")}\n"
    end
    text << "  end\nend\n"
    sig << "  def go#{n}: (String t) -> untyped\nend\n"
  end
  text << s.("", "", "Desk.define_method(:take) { |item| item }\n", "class Desk\n  %w[take pack].each { |n| define_method(\"\#{n}\") { |item = nil| item } }\nend\n", "class Desk\n  %w[ta pa].each { |n| define_method(\"\#{n}ke\") { |item = nil| item } }\nend\n", "module Loud\n  def fill(item = nil) = item\nend\nBox.prepend(Loud)\n", "class Box\n  def pack(item = nil) = item\nend\n", "class Crate\n  alias take fill\nend\n")
  # One file a class, since an answer kept from one file must not serve the next.
  parts = text.join.split(/^(?=class (?:Desk|Box|Crate)\b.*\n  def initialize)/)
  files = parts.each_with_index.to_h { |part, n| ["lib/#{%w[json_first desk box crate][n]}.rb", part] }
  tail = files.fetch("lib/crate.rb")
  files["lib/desk.rb"] = "require \"json\"\n" + files["lib/desk.rb"]
  files["lib/crate.rb"] = "require \"desk\"\nrequire \"box\"\n" + tail
  files["lib/box.rb"] = "require \"desk\"\n" + files["lib/box.rb"]
  ["g#{SEED}-#{i}", files, sig, "", "true"]
end
