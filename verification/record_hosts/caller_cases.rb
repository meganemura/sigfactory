# frozen_string_literal: true

CASES = %w[extend prepend include].product(%w[none direct alias alias_method]).map do |op, form|
  singleton = op == "extend"
  setup = case form
          when "alias" then "alias attach #{op}"
          when "alias_method" then "alias_method :attach, :#{op}"
          end
  prefix = singleton ? "self." : ""
  receiver = singleton ? "Child" : "Child.new"
  call = form == "none" ? "" : "Child.#{setup ? 'attach' : op}(Replacement)"
  source = <<~SRC
    module Replacement
      def answer = "changed"
    end
    class Base
      def #{prefix}answer = 1
    end
    class Child < Base
      class << self
        #{setup}
      end
      def #{prefix}read = answer
      def #{prefix}forward = read
    end
    class Installer
      def self.run
        #{call}
      end
    end
  SRC
  ["#{op} #{form}", source, "Installer.run; #{receiver}.forward", "Child#{singleton ? '.' : '#'}forward"]
end
