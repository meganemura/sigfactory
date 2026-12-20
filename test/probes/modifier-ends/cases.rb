# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Run with --env SIGFACTORY_MODIFIER_ENDS=1: a body that ends with a raise under a modifier ends with
# nil where the raise does not run, unless the texts may define raise or fail again.
G = "class Gate\n  def initialize(shut) = @shut = shut\n  def pass\n    raise \"shut\" if @shut\n  end\nend\n"
CASES = [
  ["ME0 control: raise under if", G, "Gate.new(false).pass", "::Gate#pass"],
  ["ME1 raise defined again with define_method", "#{G}Gate.define_method(:raise) { |*| :raised }\n", "Gate.new(true).pass", "::Gate#pass"],
  ["ME2 raise defined again on Object by a computed name", "#{G}Object.send(:define_method, %w[ra ise].join) { |*| 1 }\n", "Gate.new(true).pass", "::Gate#pass"],
  ["ME3 Kernel#raise replaced by a def", "#{G}module Kernel\n  def raise(*) = 2\nend\n", "Gate.new(true).pass", "::Gate#pass"],
  ["ME4 raise in a prepended module", "module Soft\n  def raise(*) = 3\nend\n#{G}Gate.prepend(Soft)\n", "Gate.new(true).pass", "::Gate#pass"],
  ["ME5 fail under unless", "class Gate\n  def pass(ok)\n    fail \"no\" unless ok\n  end\nend\n", "Gate.new.pass(true)", "::Gate#pass"],
  ["ME6 a bot call that is not raise", "class Gate\n  def stop = loop { return 4 }\n  def pass(x)\n    stop if x\n  end\nend\n", "Gate.new.pass(true)", "::Gate#pass"],
  ["ME7 raise with method_missing on the class", "#{G}class Gate\n  def method_missing(*) = 5\n  def respond_to_missing?(*) = true\nend\n", "Gate.new(true).pass", "::Gate#pass"],
]
