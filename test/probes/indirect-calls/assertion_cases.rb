# frozen_string_literal: true

# Active Support evaluates the string in the block's binding. The expression
# always gives zero, but evaluating it changes the list read after the call.
CASES = ['items << "x"', '@items << "x"', '@items = ["x"]', "items << 1"].map do |expression|
  list = expression.start_with?("@") ? "@items" : "items"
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
        #{list} = [1]
        assert_no_difference('#{expression}; 0') {}
        #{list}.last
      end
    end
  RUBY
  files = { "probe.rb" => source, "sig/minimal.rbs" => "module Minitest\n  module Assertions\n  end\nend\n" }
  ["assert_no_difference evaluates #{expression}", files, "Q.new.get"]
end.freeze
