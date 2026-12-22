# frozen_string_literal: true

# Run with bin/probe. The control returns "a". A replacement of the
# visibility directive keeps loud public, so the external call writes 5.
CASES = [
  ["control", "", "", ""],
  ["shadow", "", "def self.private_class_method(*) = nil", "Run.go(c)"],
  ["inherited", "class Base; def self.private_class_method(*) = nil; end", "", "Run.go(c)"],
  ["extension", "module Flags; def private_class_method(*) = nil; end", "extend Flags", "Run.go(c)"]
].map do |name, pre, extra, call|
  src = <<~SRC
    #{pre}
    class Cart #{'< Base' if name == "inherited"}
      #{extra}
      def self.show = loud("a")
      def self.title = @title
      def self.loud(text) = @title = text
      private_class_method :loud
    end
    class Run
      def self.go(k) = k.loud(5)
    end
  SRC
  [name, src, "c = Cart; c.show; #{call}; c.title", "Cart.loud"]
end
