# frozen_string_literal: true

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
  "direct" => "Pic.send(:public_send, op, named)",
  "through reduce" => "[Pic, named].public_send(:reduce, op)",
  "super" => "child = Child; child.define_singleton_method(op) { super(named) }; child.send(op)",
  "sent super" => "child = Child; child.send(:define_singleton_method, op) { super(named) }; child.send(op)",
  "packed" => "Pic.public_send(*[op, named])",
  "control" => "nil"
}.map do |label, line|
  src = pic + "class Child < Pic; end\nclass Go\n  def self.go\n    op = %w[m k].join.to_sym\n    named = %w[si ze].join\n    #{line}\n  end\nend\n"
  [label, src, "Go.go; Child.new.size", "Pic#size"]
end
