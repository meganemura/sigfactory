# frozen_string_literal: true

# All four replacements leave loud public. A call from outside Cart
# overwrites the string stored by show.
CASES = [
  ["alias", "class << self; def silent(*) = nil; alias private silent; end"],
  ["singleton", "singleton_class.define_method(:private) { |*| nil }"],
  ["prepend", "module M; def private(*) = nil; end; singleton_class.prepend(M)"],
  ["included", "module M; def private(*) = nil; end; class << self; include M; end"]
].map do |name, extra|
  src = <<~SRC
    class Cart
      #{extra}
      def show = loud("a")
      def title = @title
      def label = title
      def caption = label
      private def loud(text) = @title = text
    end
    class Run
      def self.go(k) = k.loud(5)
    end
  SRC
  [name, src, "c = Cart.new; c.show; Run.go(c); c.caption", "Cart#caption"]
end
