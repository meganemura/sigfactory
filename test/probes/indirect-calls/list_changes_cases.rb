# frozen_string_literal: true

# A constant expression can change the contents of a list while evaluating
# to the same number before and after the assertion's block.
CASES = %w[items @items].product(
  [' << "x"', '.push("x")', '.concat(["x"])', '.replace(["x"])', '[0] = "x"', ".size"],
  %w[assert_no_difference assert_no_changes]
).map do |name, operation, assertion|
  expression = "#{name}#{operation}"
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
