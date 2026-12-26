# frozen_string_literal: true

# An instance's variable that a def of another class changes.
b = "class Q\n  def initialize = @k = [1]\n  def go = @k.last\n"
e = "q = Q.new; P.new.add(q); q.go"
CASES = [["control", b + "end\nclass P\n  def add(q) = 1\nend\n", e], ["another class's def, instance_eval", b + "end\nclass P\n  def add(q) = q.instance_eval { @k << \"x\" }\nend\n", e], ["another class's def, class_eval", b + "end\nclass P\n  def add(q)\n    q.class.class_eval { def more = @k << \"x\" }\n    q.more\n  end\nend\n", e],
  ["another class's own def", b + "end\nclass P\n  def self.add(q) = q.instance_eval { @k << \"x\" }\nend\n", "q = Q.new; P.add(q); q.go"], ["class << an object", b + "end\nclass P\n  def add(q)\n    class << q\n      def more = @k << \"x\"\n    end\n    q.more\n  end\nend\n", e], ["module's own def", b + "end\nmodule P\n  def self.add(q) = q.instance_exec { @k << \"x\" }\nend\n", "q = Q.new; P.add(q); q.go"]
].map { [*_1, "Q#go"] }.freeze
