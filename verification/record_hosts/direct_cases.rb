# frozen_string_literal: true

CASES = %w[extend prepend include].product(%w[read forward]).map do |op, target|
  singleton = op == "extend"
  prefix = singleton ? "self." : ""
  source = <<~SRC
    module Replacement
      def answer = "changed"
    end
    class Base
      def #{prefix}answer = 1
    end
    class Child < Base
      def #{prefix}read
        Child.#{op}(Replacement)
        answer
      end
      def #{prefix}forward = read
    end
  SRC
  ["#{op} #{target}", source, "#{singleton ? 'Child' : 'Child.new'}.#{target}", "Child#{singleton ? '.' : '#'}#{target}"]
end
