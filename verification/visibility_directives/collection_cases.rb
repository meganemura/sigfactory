# frozen_string_literal: true

# Compare bin/probe with --env SIGFACTORY_COLLECTION_WRITES=0 and =1.
# Run with bin/probe. The control returns "a". A replacement of the
# visibility directive keeps loud public, so the external call writes 5.
CASES = [
  ["control", "", "", ""],
  ["shadow", "", "def self.private(*) = nil", "Run.go(c)"],
  ["inherited", "class Base; def self.private(*) = nil; end", "", "Run.go(c)"],
  ["extension", "module Flags; def private(*) = nil; end", "extend Flags", "Run.go(c)"]
].map do |name, pre, extra, call|
  src = <<~SRC
    #{pre}
    class Cart #{'< Base' if name == "inherited"}
      #{extra}
      def add(x) = @seen << x
      def show = loud("a")
      def title = @title
      private def loud(text)
        @seen = [1]
        @title = text
      end
    end
    class Run
      def self.go(k) = k.loud(5)
    end
  SRC
  [name, src, "c = Cart.new; c.show; #{call}; c.title", "Cart#title"]
end
