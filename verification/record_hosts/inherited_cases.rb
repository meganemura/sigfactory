# frozen_string_literal: true

CASES = %w[extend prepend include].product(%w[Base Child Sibling]).map do |op, target|
  singleton = op == "extend"
  prefix = singleton ? "self." : ""
  source = <<~SRC
    module Replacement
      def answer = "changed"
    end
    class Base
      def #{prefix}answer = 1
      def #{prefix}read = answer
      def #{prefix}forward = read
    end
    class Child < Base
    end
    class Sibling < Base
      def #{prefix}independent = answer
    end
    class Installer
      def self.run
        Child.#{op}(Replacement)
      end
    end
  SRC
  name = target == "Sibling" ? "independent" : "forward"
  receiver = singleton ? target : "#{target}.new"
  owner = target == "Sibling" ? target : "Base"
  ["#{op} #{target}", source, "Installer.run; #{receiver}.#{name}", "#{owner}#{singleton ? '.' : '#'}#{name}"]
end
