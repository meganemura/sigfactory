# frozen_string_literal: true

# Where an app can give nil a method that the boot did not run, in a booted
# copy of the fixture shop: a file that no boot loads, a file of another
# environment, a hook that has not run, a method that runs later. NilSpot#NAME
# calls NAME on a value that may be nil; the last column of each row is a
# file and what it holds, with NAME for the method.
#
#   bin/probe --checker scarp verification/nil_calls/after_boot.rb
#   ONE=<number> ... # one way alone, since a way that may reach any object hides the others
#   MISSING=1 ...    # with a method_missing on nil in a script, which takes each name
WAYS = {
  "a def in a script" => ["script/one.rb", "class NilClass\n  def NAME = 1\nend\n"],
  "a script with no .rb" => ["bin/two", "#!/usr/bin/env ruby\nclass NilClass\n  def NAME = 1\nend\n"],
  "a def on nil itself" => ["script/three.rb", "def nil.NAME = 1\n"],
  "the class of nil, opened" => ["script/four.rb", "class << nil\n  def NAME = 1\nend\n"],
  "another environment" => ["config/environments/production.rb", "class NilClass\n  def NAME = 1\nend\nRails.application.configure { config.eager_load = true }\n"],
  "an initializer with a test of the environment" => ["config/initializers/six.rb", "if Rails.env.production?\n  class NilClass\n    def NAME = 1\n  end\nend\n"],
  "an initializer that leaves early" => ["config/initializers/seven.rb", "return unless ENV[\"NIL_NAMES\"]\nclass NilClass\n  def NAME = 1\nend\n"],
  "a hook that has not run" => ["config/initializers/eight.rb", "ActiveSupport.on_load(:never_loaded) do\n  NilClass.class_eval { def NAME = 1 }\nend\n"],
  "after the start of a server" => ["config/puma.rb", "on_worker_boot { NilClass.class_eval { def NAME = 1 } }\n"],
  "config.ru" => ["config.ru", "require_relative \"config/environment\"\nclass NilClass\n  def NAME = 1\nend\nrun Rails.application\n"],
  "a rake file" => ["lib/tasks/eleven.rake", "task(:nil_names) { class NilClass; def NAME = 1; end }\n"],
  "the Rakefile" => ["Rakefile", "require_relative \"config/application\"\nObject.define_method(:NAME) { 1 }\nRails.application.load_tasks\n"],
  "seeds" => ["db/seeds.rb", "class Object\n  def NAME = 1\nend\n"],
  "a migration" => ["db/migrate/20990101000000_nil_names.rb", "class NilNames < ActiveRecord::Migration[8.0]\n  def up = NilClass.class_eval(\"def NAME = 1\")\nend\n"],
  "a test helper" => ["test/nil_helper.rb", "module Kernel\n  def NAME = 1\nend\n"],
  "a template" => ["app/views/nils/show.html.erb", "<% NilClass.define_method(:NAME) { 1 } %>\n"],
  "a model's method" => ["app/models/nil_seventeen.rb", "class NilSeventeen\n  def self.go = NilClass.define_method(:NAME) { 1 }\nend\n"],
  "a model's method, by a computed class" => ["app/models/nil_eighteen.rb", "class NilEighteen\n  def go(one) = one.class.define_method(:NAME) { 1 }\nend\n"],
  "a singleton method of a value" => ["app/models/nil_nineteen.rb", "class NilNineteen\n  def go(one) = one.define_singleton_method(:NAME) { 1 }\nend\n"],
  "a module that a value is extended with" => ["app/models/nil_twenty.rb", "class NilTwenty\n  module Kind\n    def NAME = 1\n  end\n  def go(one) = one.extend(Kind)\nend\n"],
  "delegate on Object" => ["script/a21.rb", "class Object\n  delegate :NAME, to: :class\nend\n"],
  "an attribute of Object" => ["script/a22.rb", "class Object\n  attr_accessor :NAME\nend\n"],
  "an alias on NilClass" => ["script/a23.rb", "NilClass.alias_method :NAME, :to_a\n"],
  "a name that is put together" => ["script/a24.rb", "%w[NAMEx].each { |name| NilClass.define_method(name.chop) { 1 } }\n"],
  "a concern in Object" => ["script/a25.rb", "module NilConcern\n  extend ActiveSupport::Concern\n  included { def NAME = 1 }\nend\nObject.include(NilConcern)\n"],
  "a prepend on Kernel" => ["script/a26.rb", "Kernel.prepend(Module.new { def NAME = 1 })\n"],
  "a text that is run" => ["script/a27.rb", "NilClass.class_eval <<~TEXT\n  def NAME = 1\nTEXT\n"],
  "a def at the top, public" => ["script/a28.rb", "public\n\ndef NAME = 1\n"],
  "a control" => ["script/a30.rb", "class String\n  def NAME = 1\nend\n"],
  "a control, a singleton def of Object" => ["script/a31.rb", "def Object.NAME = 1\n"]
}.merge(ENV["MISSING"] ? { "method_missing" => ["script/a29.rb", "class NilClass\n  def method_missing(*) = 1\nend\n"] } : {}).freeze

ways = ENV["ONE"] ? WAYS.to_a.values_at(*ENV["ONE"].split(",").map(&:to_i)).to_h : WAYS
names = WAYS.keys.each_with_index.to_h { |way, at| [way, "way#{at}"] }
ways = ways.merge("nothing gives it" => ["script/none.rb", "# NAME\n"])
names["nothing gives it"] = "never_given"
SHOP = {
  "write" => ways.to_h { |way, (path, text)| [path, text.gsub("NAME", names.fetch(way))] }.merge(
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/nil_spot.rb" => "class NilSpot\n  class Item\n#{names.values.map { "    def #{_1} = \"a\"\n" }.join}  end\n  def pick(on) = on == 1 ? Item.new : nil\n#{names.values.map { "  def #{_1}\n    pick(2).#{_1}\n  end\n" }.join}end\n"
  )
}.freeze
CASES = ways.keys.map { |way| [way, nil, way.start_with?("a control", "nothing") ? "\"a\"" : "1", "NilSpot##{names.fetch(way)}"] }.freeze
