# frozen_string_literal: true

# Both evaluations return zero. A write through another name still changes
# the list that the method reads after the assertion.
routes = [
  "items.OP",
  "other = items; other.OP",
  "other = flag ? items : []; other.OP",
  "other, = [items]; other.OP",
  "*, other, spare = [items]; other.OP",
  "items.then { |other| other.OP }",
  "[items].each { |other| other.OP }",
  "items.tap { |other| other.OP }",
  "case items; in Array => other; other.OP; end",
  "other = items.method(:itself).call; other.OP"
]
CASES = routes.product(['push("x")', 'public_send(:push, "x")', 'method(:push).call("x")', "size"]).map do |route, operation|
  code = route.sub("OP", operation)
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
        flag = true
        items = [1]
        assert_no_difference('#{code}; 0') {}
        items.last
      end
    end
  RUBY
  files = { "probe.rb" => source, "sig/minimal.rbs" => "module Minitest\n  module Assertions\n  end\nend\n" }
  [code, files, "Q.new.get"]
end.freeze
