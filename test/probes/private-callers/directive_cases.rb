# frozen_string_literal: true

# `private` is a call of the class. Where the app answers it in place of
# Ruby's Module#private, the method stays public, and a call the checker does
# not type hands it another value than its calls on self do.
CASES = [
  ["PD0 control", "", "", "", "c = Cart.new; c.show; c.title"],
  ["PD1 a method of the class", "", "def self.private(*) = nil", "", nil],
  ["PD2 a method of the superclass", "class Base\n  def self.private(*) = nil\nend", "", " < Base", nil],
  ["PD3 an extended module", "module Flags\n  def private(*) = nil\nend", "extend Flags", "", nil],
  ["PD4 Module itself", "class Module\n  alias_method :ruby_private, :private\n  def private(*names) = name == \"Cart\" ? nil : ruby_private(*names)\nend", "", "", nil],
  ["PD5 an alias in the singleton class", "", "class << self\n  def quiet(*) = nil\n  alias private quiet\nend", "", nil],
  ["PD6 define_singleton_method", "", "define_singleton_method(:private) { |*| nil }", "", nil],
  ["PD7 define_method of a computed name", "", "class << self\n  define_method([\"pri\", \"vate\"].join) { |*| nil }\nend", "", nil],
  ["PD8 a string of code", "", "instance_eval(\"def private(*) = nil\")", "", nil],
  ["PD9 a prepended module", "module Flags\n  def private(*) = nil\nend\nclass Cart; end\nCart.singleton_class.prepend(Flags)", "", "", nil],
  ["PD10 a refinement", "module Flags\n  refine Module do\n    def private(*) = nil\n  end\nend\nusing Flags", "", "", nil]
].map do |name, before, inside, parent, run|
  source = <<~RUBY
    #{before}
    class Cart#{parent}
      #{inside}
      def show = loud("a")
      def title = @title
      private def loud(text) = @title = text
    end
    class Run
      def self.go(cart) = cart.loud(5)
    end
  RUBY
  [name, source, run || "c = Cart.new; c.show; Run.go(c); c.title", "Cart#title"]
end
