# frozen_string_literal: true

# Ways in which `Label.new(controller).render` may reach a controller's own render though the app writes Label#render.
# Each is [name, text of the class, text elsewhere, call]. `Library` stands for code of a gem, whose text the app does
# not hold. PagesController#render gives :page, as a page of the app would run.
label = "class Label\n  def initialize(c) = @c = c\n  def render(*) = :label\nend\n"
open = ->(line) { label.sub("  def render", "  #{line}\n  def render") }
call = "Label.new(PagesController.new).render"
[
  ["control", label, "", call],
  ["control attr_reader and delegate", open["attr_reader :c\n  delegate :to_s, to: :c"], "", call],
  ["private render, method_missing sends on", "class Label\n  def initialize(c) = @c = c\n  def method_missing(name, *args) = @c.public_send(name, *args)\n  def respond_to_missing?(*) = true\n  private\n  def render(*) = :label\nend\n", "", call],
  ["protected render, method_missing sends on", "class Label\n  def initialize(c) = @c = c\n  def method_missing(name, *args) = @c.public_send(name, *args)\n  def respond_to_missing?(*) = true\n  protected def render(*) = :label\nend\n", "", call],
  ["private :render below, method_missing sends on", "class Label\n  def initialize(c) = @c = c\n  def method_missing(name, *args) = @c.public_send(name, *args)\n  def respond_to_missing?(*) = true\n  def render(*) = :label\n  private :render\nend\n", "", call],
  ["initialize extends self with a library's module", label.sub("@c = c", "extend(Library::Pages)"), "", call],
  ["initialize mixes into its singleton class", label.sub("@c = c", "singleton_class.prepend(Library::Pages)"), "", call],
  ["initialize mixes into its class", label.sub("@c = c", "self.class.prepend(Library::Pages)"), "", call],
  ["initialize hands self to a library", label.sub("@c = c", "Library.dress(self)"), "", call],
  ["initialize defines render from a method object", label.sub("@c = c", "define_singleton_method(:render, &c.method(:render))"), "", call],
  ["another method of the class mixes in", open["def self_dress = self.class.prepend(Library::Pages)"], "Label.new(1).self_dress\n", call],
  ["a module made in a class gives new to Class", label, "class Setup\n  Class.prepend(Module.new { def new(*) = (name == 'Label' ? PagesController.allocate : super) })\nend\n", call],
  ["define_method of new in a module made in a class", label, "class Setup\n  Class.prepend(Module.new { define_method(:new) { |*a, &b| name == 'Label' ? PagesController.allocate : super(*a, &b) } })\nend\n", call],
  ["class << Object in a class", label, "class Setup\n  class << Object\n    def new(*) = (name == 'Label' ? PagesController.allocate : super)\n  end\nend\n", call],
  ["class << Object at the top", label, "class << Object\n  def new(*) = (name == 'La' + 'bel' ? PagesController.allocate : super)\nend\n", call],
  ["new by a computed name", label, "word = :new\nObject.define_singleton_method(word) { |*a| name == 'La' + 'bel' ? PagesController.allocate : super(*a) }\n", call],
  ["every constant of the app is mixed into", label, "Object.constants.grep(/\\ALab/).each { |n| Object.const_get(n).prepend(Library::Pages) }\n", call],
  ["a subclass mixes into its superclass", label, "class Small < Label\n  superclass.prepend(Library::Pages)\nend\n", call],
  ["inherited by a name of parts", label, "Object.const_get(%w[La bel].join).prepend(Library::Pages)\n", call],
  ["a library's class under the same last name", label, "", "Library::Label.new(PagesController.new).render"],
  ["a library's class, from inside its module", label, "class Library::Kept\n  def drawn = Label.new(PagesController.new).render\nend\n", "Library::Kept.new.drawn", "Label.new(PagesController.new).render"],
  ["a class that a class above holds", label, "class Page < Library::Shelf\n  def drawn = Label.new(PagesController.new).render\nend\n", "Page.new.drawn", "Label.new(PagesController.new).render"],
  ["render taken away, then the library's Object#render", label, "class Small < Label\n  superclass.remove_method(:render)\nend\nclass Object\n  include Library::Pages\nend\n", call],
  ["render written in a def that is given another name", label.sub("  def render(*) = :label", "  def render(*) = :label\n  public def swap = self.class.alias_method(:render, :paged)\n  def paged(*) = @c.render"), "Label.new(1).swap\n", call],
  ["a constant holds the def", "class Label\n  MADE = PagesController\n  KEPT = (def self.new(*) = MADE::KEPT_PAGE)\n  def render(*) = :label\nend\n", "", call],
  ["class_eval of a text from a file", label, "eval(File.read('own_renders_text.rb'))\n", call],
]
