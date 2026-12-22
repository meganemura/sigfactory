# frozen_string_literal: true

# Run bin/probe on this file. Only untouched returns 1.
# With both initial value and method name, inject ignores the block.
pic = <<~'SRC'
  class Pic
    def size = 1
    def self.mk(name)
      class_eval("def #{name} = 'x'")
    end
    mk(:other)
  end
SRC
CASES = {
 "fold" => "[Pic, named].reduce(op)",
 "nil block" => "[Pic, named].reduce(op, &nil)",
 "ignored block" => "[named].inject(Pic, op) { |a, b| a }",
 "deferred" => "Pic.enum_for(op, named).each {}",
 "alias splat" => "Pic.singleton_class.send(:alias_method, *[:relay, op]); Pic.relay(named)",
 "untouched" => "nil"
}.map do |label, line|
  src = pic + "class Go\n  def self.go\n    op = %w[m k].join.to_sym\n    named = %w[si ze].join\n    #{line}\n  end\nend\n"
  [label, src, "Go.go; Pic.new.size", "Pic#size"]
end
