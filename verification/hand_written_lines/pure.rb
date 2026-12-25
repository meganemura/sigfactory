# frozen_string_literal: true

# Texts that give another body of a method whose module a signature line
# types, asked of Overrides#anywhere with that module as the one the checker
# read. A form that answers nil is one the rule takes for the method itself,
# so it has to run in an app next. Run it in the bundle of a checkout:
#   bundle exec ruby -I CHECKOUT/lib pure.rb
require "sigfactory"
require "sigfactory/overrides"
BASE = "module Stamped\n  def code = 'a'\n  def shown = code\nend\n"
FORMS = {
  "itself" => "",
  "class_eval" => "Stamped.class_eval { def code = nil }",
  "class_eval_text" => "Stamped.class_eval('def code = nil')",
  "define_method" => "Stamped.define_method(:code) { nil }",
  "send_define" => "Stamped.send(:define_method, :code) { nil }",
  "alias_method" => "Stamped.alias_method(:code, :nothing)",
  "reopened" => "module Stamped\n def code = nil\nend",
  "attr" => "Stamped.attr_accessor :code",
  "remove" => "Stamped.remove_method(:code)",
  "undef" => "Stamped.undef_method(:code)",
  "refine" => "module Quiet\n refine Stamped do\n def code = nil\n end\nend",
  "import" => "module Quiet\n refine(Stamped) { import_methods Silent }\nend",
  "nested_name" => "module Admin\n module Stamped\n end\n Stamped.class_eval { def code = nil }\nend",
  "nested_open" => "module Admin\n module Stamped\n def code = nil\n end\nend",
  "nested_const" => "module Admin\n Stamped = Module.new\n Stamped.class_eval { def code = nil }\nend",
  "nested_new" => "module Admin\n Stamped = Module.new { def code = nil }\nend",
  "class_self" => "module Admin\n class << self\n  Stamped = Module.new { def code = nil }\n end\nend",
  "nested_define" => "module Admin\n module Stamped; end\n Stamped.define_method(:code) { nil }\nend",
  "dup" => "Copy = Stamped.dup\nCopy.class_eval { def code = nil }",
  "dup_chain" => "Copy = Stamped.dup.class_eval { def code = nil; self }",
  "clone_tap" => "Copy = Stamped.clone.tap { |m| m.define_method(:code) { nil } }",
  "alias_const" => "Again = Stamped\nAgain.class_eval { def code = nil }",
  "local" => "Stamped = 1\nmodule Admin\n Stamped = Class.new { def code = nil }\nend",
  "def_in_def" => "module Stamped\n def quiet\n  def code = nil\n end\nend",
  "singleton_in_def" => "module Stamped\n def quiet\n  def self.code = nil\n end\nend",
  "singleton_method" => "module Stamped\n def quiet = define_singleton_method(:code) { nil }\nend",
  "singleton_class" => "module Stamped\n def quiet = singleton_class.class_eval { def code = nil }\nend",
  "singleton_open" => "module Stamped\n def quiet\n  class << self\n   def code = nil\n  end\n end\nend",
  "instance_eval" => "module Stamped\n def quiet = instance_eval { def code = nil }\nend",
  "instance_exec_text" => "module Stamped\n def quiet = instance_eval('def code = nil')\nend",
  "singleton_attr" => "module Stamped\n def quiet = singleton_class.attr_reader(:code)\nend",
  "included_hook" => "module Stamped\n def self.included(base)\n  base.define_method(:code) { nil }\n end\nend",
  "included_eval" => "module Stamped\n def self.included(base)\n  base.class_eval { def code = nil }\n end\nend",
  "included_block" => "module Stamped\n extend ActiveSupport::Concern\n included do\n  def code = nil\n end\nend",
  "included_define" => "module Stamped\n extend ActiveSupport::Concern\n included do\n  define_method(:code) { nil }\n end\nend",
  "included_delegate" => "module Stamped\n extend ActiveSupport::Concern\n included do\n  delegate :code, to: :x\n end\nend",
  "included_attribute" => "module Stamped\n extend ActiveSupport::Concern\n included do\n  attribute :code\n end\nend",
  "included_scope" => "module Stamped\n extend ActiveSupport::Concern\n included do\n  attr_accessor :code\n end\nend",
  "class_methods" => "module Stamped\n class_methods do\n  def make = define_method(:code) { nil }\n end\nend",
  "prepended_block" => "module Stamped\n prepended do\n  def code = nil\n end\nend",
  "own_macro" => "module Stamped\n def self.quiet(on) = on.define_method(:code) { nil }\nend",
  "own_macro_eval" => "module Stamped\n def self.quiet(on) = on.class_eval { def code = nil }\nend",
  "extended" => "module Stamped\n def self.extended(one)\n  one.define_singleton_method(:code) { nil }\n end\nend",
  "extended_open" => "module Stamped\n def self.extended(one)\n  class << one\n   def code = nil\n  end\n end\nend",
  "def_on" => "module Stamped\n def self.quiet(one)\n  def one.code = nil\n end\nend",
  "nested_class" => "module Stamped\n class Page\n  def code = nil\n end\nend",
  "nested_module_new" => "module Stamped\n Quiet = Module.new { def code = nil }\nend",
  "nested_class_new" => "module Stamped\n def quiet = Class.new { def code = nil }.new\nend",
  "nested_struct" => "module Stamped\n Row = Struct.new(:code)\nend",
  "struct_block" => "module Stamped\n Row = Struct.new(:x) { def code = nil }\nend",
  "data_block" => "module Stamped\n Row = Data.define(:x) do\n def code = nil\n end\nend",
  "module_function" => "module Stamped\n module_function def code = nil\nend",
  "self_def" => "module Stamped\n def self.code = nil\nend",
  "openstruct" => "module Stamped\n def quiet = OpenStruct.new(code: nil)\nend",
  "any_block" => "module Stamped\n with_options(a: 1) do\n  def code = nil\n end\nend",
  "helper_block" => "module Stamped\n Order.class_eval do\n  def code = nil\n end\nend",
  "on_load" => "module Stamped\n ActiveSupport.on_load(:active_record) do\n  def code = nil\n end\nend",
  "on_each" => "module Stamped\n [Order].each { |c| c.class_eval { def code = nil } }\nend",
  "own_block" => "module Stamped\n Quiet.build do\n  def code = nil\n end\nend"
}.freeze
read = Set[["Stamped", false]]
FORMS.each do |name, text|
  texts = { "a.rb" => BASE, "b.rb" => text }
  outlines = texts.values.flat_map { Sigfactory::Outline.of(_1, hooks: []) }
  o = Sigfactory::Overrides.new(texts, outlines, Set.new)
  without = o.anywhere("code")
  with = o.method(:anywhere).parameters.any? { _1.last == :read } ? o.anywhere("code", read:) : "-"
  d = Sigfactory::Redefined.definitions(texts).select { Sigfactory::ClosedWorld.gives?(_1, "code") && _1.path == "b.rb" }.map { "#{_1.label} #{_1.owners.to_a} #{_1.singleton.inspect}" }
  puts "#{with ? "seen" : "NIL "} #{name.ljust(20)} #{with.inspect} | #{d.join("; ")}"
end
