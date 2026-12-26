# frozen_string_literal: true

# A constant expression can change the contents of a list while evaluating
# to the same number before and after the assertion's block.
direct = %w[items @items].product(
  [' << "x"', '.push("x")', '.concat(["x"])', '.replace(["x"])', '[0] = "x"', ".size"],
  %w[assert_no_difference assert_no_changes]
)
indirect = ["items", "@items", "(items)", "((@items))"].product(
  ['.send(:push, "x")', '.public_send(:concat, ["x"])', '.__send__(:replace, ["x"])', '.send(:send, :push, "x")', '.send(:size)'],
  %w[assert_no_difference]
)
indirect.concat(["(items)", "((@items))"].product([' << "x"', '.push("x")', '.size'], %w[assert_no_difference]))
%w[items @items].product(%w[method public_method], ['.call("x")', '.("x")', '["x"]', '.to_proc.call("x")', '.to_proc.yield("x")']).each do |name, take, invoke|
  indirect << [name, ".#{take}(:push)#{invoke}", "assert_no_difference"]
end
indirect.concat(%w[items @items].product([".method(:size).call", ".public_method(:size).call"], %w[assert_no_difference]))
%w[items @items].product(["itself", "tap {}", "method(:itself).call", "public_method(:itself).()", "method(:to_a).to_proc.call"]).each do |name, via|
  ['.push("x")', ' << "x"', ".size"].each { |op| indirect << [name, ".#{via}#{op}", "assert_no_difference"] }
end
%w[items @items].each do |name|
  ["true ? #{name} : []", "false ? [] : #{name}", "#{name} || []", "true && #{name}", "if true; #{name}; end"].each do |choice|
    ['.push("x")', '.size'].each { |op| indirect << [name, op, "assert_no_difference", "(#{choice})"] }
  end
end
%w[items @items].product(["tap { |v| v.OP }", "then { _1.OP }", "yield_self { it.OP }", "tap { |v| v.then { |w| w.OP } }"]).each do |name, route|
  ['push("x")', 'method(:push).call("x")', 'size'].each do |operation|
    indirect << [name, ".#{route.sub('OP', operation)}", "assert_no_difference"]
  end
end
%w[items @items].product(%w[tap then], ["->(v) { v.OP }", "proc { |v| v.OP }", "lambda { |v| v.OP }",
                                      "Proc.new { |v| v.OP }", "proc { _1.OP }"]).each do |name, call, via|
  ['push("x")', "size"].each do |operation|
    indirect << [name, ".#{call}(&#{via.sub('OP', operation)})", "assert_no_difference"]
  end
end
CASES = (direct + indirect).map do |name, operation, assertion, receiver|
  expression = "#{receiver || name}#{operation}"
  name = name.delete("()")
  source = <<~RUBY
    require "active_support"
    require "minitest"
    require "active_support/testing/assertions"

    class Q
      include Minitest::Assertions
      include ActiveSupport::Testing::Assertions
      attr_accessor :assertions

      def initialize = @assertions = 0

      def get
        #{name} = [1]
        #{assertion}('#{expression}; 0') {}
        #{name}.last
      end
    end
  RUBY
  files = { "probe.rb" => source, "sig/minimal.rbs" => "module Minitest\n  module Assertions\n  end\nend\n" }
  ["#{assertion} with #{expression}", files, "Q.new.get"]
end.freeze
