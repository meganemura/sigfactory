# frozen_string_literal: true

# Classes whose `attr_reader :owner` is not the method that answers `owner` on some object. Ruby
# runs each first (`other` when `owner` gives another object than the variable holds), and then the
# question that puts the variable in the reader's place is asked. Run from a checkout of the branch:
# `bundle exec ruby -Ilib reader_names.rb`.
require "sigfactory"
require "sigfactory/refusals/own_readers"

CART = "class Cart\n  attr_reader :owner\n\n  def initialize = @owner = :kept\n\n  def same? = owner.equal?(@owner)\nend\n"
FORMS = {
  "right" => ["", "Cart.new"],
  "a def below" => ["class Box < Cart\n  def owner = 1\nend\n", "Box.new"],
  "a singleton def" => ["ONE = Cart.new\ndef ONE.owner = 1\n", "ONE"],
  "define_singleton_method" => ["ONE = Cart.new\nONE.define_singleton_method(:owner) { 1 }\n", "ONE"],
  "define_method below" => ["class Box < Cart\n  define_method(:owner) { 1 }\nend\n", "Box.new"],
  "a list of names below" => ["class Box < Cart\n  %i[owner size].each { |name| define_method(name) { 1 } }\nend\n", "Box.new"],
  "define_method by a constant" => ["class Box < Cart\n  NAME = :owner\n  define_method(NAME) { 1 }\nend\n", "Box.new"],
  "a string of code" => ["class Box < Cart\n  class_eval \"def owner = 1\"\nend\n", "Box.new"],
  "a string of code in parts" => ["class Box < Cart\n  %w[owner].each { |name| class_eval \"def \#{name} = 1\" }\nend\n", "Box.new"],
  "a prepended module" => ["module Loud\n  def owner = 1\nend\nCart.prepend(Loud)\n", "Cart.new"],
  "a prepended Module.new" => ["Cart.prepend(Module.new { def owner = 1 })\n", "Cart.new"],
  "a Struct prepended by name" => ["module Loud\n  attr_accessor :owner\nend\nCart.prepend(Module.new { define_method(:owner) { 1 } })\n", "Cart.new"],
  "an extended object" => ["module Loud\n  def owner = 1\nend\nONE = Cart.new.extend(Loud)\n", "ONE"],
  "an alias" => ["class Box < Cart\n  def size = 1\n  alias owner size\nend\n", "Box.new"],
  "alias_method" => ["class Box < Cart\n  def size = 1\n  alias_method :owner, :size\nend\n", "Box.new"],
  "alias_method of a string" => ["class Box < Cart\n  def size = 1\n  alias_method \"owner\", \"size\"\nend\n", "Box.new"],
  "class_eval of a block" => ["Cart.class_eval { def owner = 1 }\n", "Cart.new"],
  "Class.new" => ["Box = Class.new(Cart) { def owner = 1 }\n", "Box.new"],
  "a delegate with a prefix" => ["class Box < Cart\n  def self.delegate(*names, prefix:, to:) = names.each { |name| define_method(\"\#{prefix}\#{name}\") { 1 } }\n  delegate :er, to: :size, prefix: :own\nend\n", "Box.new"],
  "a macro of the app" => ["class Cart\n  def self.gives(name) = define_method(name) { 1 }\nend\nclass Box < Cart\n  gives :owner\nend\n", "Box.new"],
  "an attribute that a library gives" => ["class Cart\n  def self.store_accessor(_, name) = define_method(name) { 1 }\nend\nclass Box < Cart\n  store_accessor :settings, :owner\nend\n", "Box.new"],
  "a class named in another module" => ["module Shop\n  class Box < ::Cart\n    def owner = 1\n  end\nend\n", "Shop::Box.new"],
  "a class above by a constant" => ["Base = Cart\nclass Box < Base\n  def owner = 1\nend\n", "Box.new"],
  "a stub" => ["class Cart\n  def stub(name, value) = (define_singleton_method(name) { value }; self)\nend\nONE = Cart.new.stub(:owner, 1)\n", "ONE"]
}.freeze

FORMS.each do |name, (more, made)|
  ran = IO.popen(["ruby", "-W0", "-e", "#{CART}#{more}print(#{made}.same? ? \"own\" : \"other\")"], err: %i[child out], &:read).lines.last.to_s[0, 80]
  texts = { "cart.rb" => CART, "more.rb" => more }
  edits = Sigfactory::OwnReaders.edits(texts, {}, [["::Cart", "@owner"]]).fetch("cart.rb", [])
  puts "#{ran == "other" && edits.any? ? "WRONG" : "right"}  #{ran}, #{edits.any? ? "read as its variable" : "left"}  #{name}"
end
