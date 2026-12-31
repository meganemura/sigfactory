# frozen_string_literal: true

require_relative "census"

source = <<~SOURCE
  module Box
    def a(x) = x
    module_function :a, :missing
    module_function def b(x) = x ? 1 : nil
    module_function
    def c(x) = value
    def d(x) = x.to_s
    def e(x, y = nil) = x
    def f(x) = (@v = x)
    def self.g(x) = x
    private
    def h(x) = x
  end
SOURCE
scan = Census.new
result = Prism.parse(source)
abort result.errors.inspect unless result.success?
scan.visit(result.value)
expected = { named: 1, inline: 1, mode: 4, unresolved: 1, one_required: 5, simple: 2,
             last_call: 2, implicit_receiver: 1, receiver_named_like_arg: 1 }
abort scan.counts.inspect unless scan.counts == expected
