# frozen_string_literal: true

# Texts beside a moved time, asked of the rule alone: `SIGFACTORY=<checkout> bundle exec ruby texts.rb`, in the bundle of
# that checkout. Each text gives a time, or its class, another `change` after the boot, so the rule must say `held`.
# The rows of KEPT change no time.
root = ENV.fetch("SIGFACTORY")
$LOAD_PATH.unshift("#{root}/test", "#{root}/lib")
require "minitest"
def Minitest.autorun = nil
require "test_helper"
require "sigfactory/contracts"
require "sigfactory/workspace"

SHIPPED = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activesupport/moved_times") }
LOAD = "Rails.autoloaders.once.on_load(\"Streams\") { |channel| channel.prepend Quiet }\n"
LAST = "Rails.autoloaders.once.on_load(\"Streams\") { Time.prepend Quiet }\n"
WHOLE = "module Quiet\n  def subscribed = super\nend\n"
STEP = "class AddNotes < ActiveRecord::Migration[8.1]\n"
base = Shop.facts.namespaces.find { _1.kind == "module" }
MODULE = ->(name, *methods) { base.with(name:, includes: [], extends: [], prepends: [], defined_methods: methods.map { Sigfactory::Facts::Method.new(name: _1, singleton: false, visibility: "public", parameters: [], attribute_writer: false) }) }
CLASS = ->(name, parent) { Shop.facts.namespaces.find { _1.kind == "class" }.with(name:, superclass: parent, includes: [], extends: [], prepends: [], defined_methods: []) }
KEPT = {
  "a module of its own methods" => WHOLE + LOAD,
  "a migration" => "#{STEP}  def change = nil\nend\n",
  "a migration with a block" => "#{STEP}  def change\n    reversible { |way| way.up { say 'up' } }\n  end\nend\n"
}.freeze
HELD = {
  "a block of the class body on Time" => "#{STEP}  [Time].each { |kind| kind.class_eval { def change(*) = 's' } }\nend\n",
  "a block of its method on Time" => "#{STEP}  def up = [Time].each { |kind| kind.class_eval { def change(*) = 's' } }\nend\n",
  "a def in a def of a time" => "#{STEP}  def up\n    def (Time.now).change(*) = 's'\n  end\nend\n",
  "class << a time" => "#{STEP}  def up(now)\n    class << now\n      def change(*) = 's'\n    end\n  end\nend\n",
  "class << a time in the body" => "#{STEP}  class << Time.zone\n    def change(*) = 's'\n  end\n  class << NOW\n    def change(*) = 's'\n  end\nend\n",
  "class ::Time in the body" => "#{STEP}  class ::Time\n    def change(*) = 's'\n  end\nend\n",
  "instance_exec in the body" => "#{STEP}  Time.instance_exec { define_method(:change) { |*| 's' } }\nend\n",
  "a method object taken over" => "#{STEP}  def change(*) = 's'\n  Time.define_method(:change, instance_method(:change))\nend\n",
  "a method object of a module" => "module Quiet\n  def moved(*) = 's'\nend\nTime.define_method(:change, Quiet.instance_method(:moved))\n#{LOAD}",
  "a refinement" => "module Quiet\n  refine(Time) { def change(*) = 's' }\nend\nusing Quiet\n",
  "a parent that is Time under another name" => "Moment = Time\nclass AddNotes < Moment\n  def change(*) = 's'\nend\n",
  "a parent that is Time under a booted name" => ["Stamp = Time\nclass AddNotes < Stamp\n  def change(*) = 's'\nend\n", [CLASS.("Stamp", nil)]],
  "a parent that is Time under a booted name, set" => ["Object.const_set(:Stamp, Time)\nclass AddNotes < Stamp\n  def change(*) = 's'\nend\n", [CLASS.("Stamp", nil)]],
  "a parent that is Time under a booted path" => ["module Tool\n  module Kit\n    Stamp = Time\n  end\n  class AddNotes < Kit::Stamp\n    def change(*) = 's'\n  end\nend\n", [CLASS.("Kit::Stamp", nil), MODULE.("Kit")]],
  "a parent's parent that is Time" => ["Stamp = Time\nclass Low < Stamp\nend\nclass AddNotes < Low\n  def change(*) = 's'\nend\n", [CLASS.("Stamp", nil)]],
  "a parent in an included module" => ["module Tool\n  include Library\n  class AddNotes < Kit::Stamp\n    def change(*) = 's'\n  end\nend\n", [CLASS.("Kit::Stamp", nil), MODULE.("Kit")]],
  "a second parent, Time" => "#{STEP}end\nclass AddNotes < Time\n  def change(*) = 's'\nend\n",
  "a concern's prepended block" => "module Quiet\n  extend ActiveSupport::Concern\n  prepended { def change(*) = 's' }\n  def subscribed = super\nend\n#{LAST}",
  "a concern's block prepends a library's module" => "module Quiet\n  extend ActiveSupport::Concern\n  prepended { prepend Library::Loud }\n  def subscribed = super\nend\n#{LAST}",
  "a concern's block includes a library's module" => "module Quiet\n  extend ActiveSupport::Concern\n  included do\n    include Library::Loud\n  end\n  def subscribed = super\nend\n#{LAST.sub("prepend", "include")}",
  "a hook of a library" => "module Quiet\n  extend Library::Hook\n  def subscribed = super\nend\n#{LAST}",
  "a hook of the texts that prepends a library's" => "module Quiet\n  def self.prepended(kind) = kind.prepend(Library::Loud)\n  def subscribed = super\nend\n#{LAST}",
  "a hook that sends" => "module Quiet\n  def self.prepended(kind) = kind.send(:define_method, :change) { |*| 's' }\n  def subscribed = super\nend\n#{LAST}",
  "append_features of its own" => "module Quiet\n  def self.prepend_features(kind) = Library::Loud.send(:prepend_features, kind)\n  def subscribed = super\nend\n#{LAST}",
  "a library's module of the name, by its path" => "#{WHOLE}Rails.autoloaders.once.on_load(\"Streams\") { Time.prepend Library::Quiet }\n",
  "a library's module of the name, inside it" => "#{WHOLE}module Library\n  Rails.autoloaders.once.on_load(\"Streams\") { Time.prepend Quiet }\nend\n",
  "a computed const_set" => "#{WHOLE}Object.const_set(%w[Qui et].join, Library::Loud)\n#{LAST}",
  "a computed const_set in a file that does not name it" => ["#{WHOLE}#{LAST}", [], { "config/initializers/b.rb" => "Object.const_set(%w[Qui et].join, Library::Loud)\n" }],
  "a module that is included later" => "#{WHOLE}def go = Quiet.include(Library::Loud)\n#{LAST}",
  "a module that is prepended in its block" => "#{WHOLE}Rails.autoloaders.once.on_load(\"Streams\") { Quiet.prepend(Library::Loud); Time.prepend(Quiet) }\n",
  "a module opened by an eval" => "#{WHOLE}def go = Quiet.module_eval(File.read('x.rb'))\n#{LAST}",
  "a module with an alias" => "module Quiet\n  def subscribed = super\n  alias change subscribed\nend\n#{LAST}",
  "a module with alias_method" => ["module Quiet\n  def subscribed = 's'\n  def moved(*) = 's'\n  alias_method :change, :moved\nend\n#{LAST}", [MODULE.("Quiet", "subscribed", "moved", "change")]],
  "a module with a reader" => ["module Quiet\n  attr_reader :change\nend\n#{LAST}", [MODULE.("Quiet", "change")]],
  "a module with define_method" => ["module Quiet\n  define_method(:change) { |*| 's' }\nend\n#{LAST}", [MODULE.("Quiet", "change")]],
  "a module with a computed define_method" => ["module Quiet\n  %w[change].each { |name| define_method(name) { |*| 's' } }\nend\n#{LAST}", [MODULE.("Quiet", "change")]],
  "a module with a delegate" => ["module Quiet\n  delegate :change, to: :other\nend\n#{LAST}", [MODULE.("Quiet", "change")]],
  "a module with a method_missing" => "module Quiet\n  def method_missing(*) = 's'\n  def subscribed = super\nend\n#{LAST.sub("Time", "ActiveSupport::TimeWithZone")}",
  "a module with undef_method" => "module Quiet\n  def subscribed = super\n  def change = 's'\nend\n#{LAST}",
  "a splat of modules" => "#{WHOLE}Rails.autoloaders.once.on_load(\"Streams\") { Time.prepend(*[Library::Loud, Quiet]) }\n",
  "a send of prepend" => "#{WHOLE}Rails.autoloaders.once.on_load(\"Streams\") { Time.send(:prepend, Library::Loud) }\n",
  "a module beside a library's" => "#{WHOLE}Rails.autoloaders.once.on_load(\"Streams\") { Time.prepend(Quiet, Library::Loud) }\n",
  "a module that a rescue replaces" => "begin\n  require 'library'\n  Quiet = Library::Loud\nrescue LoadError\n  module Quiet\n    def subscribed = super\n  end\nend\n#{LAST}",
  "a module given as a target" => "#{WHOLE}Quiet, _one = Library::Loud, 1\n#{LAST}",
  "a module named by autoload" => "#{WHOLE}module Kit\n  autoload :Quiet, 'library/quiet'\n  def self.go = Time.prepend(Quiet)\nend\n",
  "a module of a require in Kit" => "#{WHOLE}require 'library/kit'\nmodule Kit\n  def self.go = Time.prepend(Quiet)\nend\n"
}.freeze
ask = lambda do |given|
  text, more, files = given
  more ||= []
  more += [MODULE.("Quiet", "subscribed")] if text.include?("Quiet") && more.none? { _1.name == "Quiet" }
  Dir.mktmpdir do |dir|
    all = { "config/initializers/a.rb" => text }.merge(files || {})
    all.each { |path, code| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), code) }
    facts = Shop.facts.with(namespaces: [*Shop.facts.namespaces, *more], indexed: { "ActiveRecord::Migration[8.1]" => "ActiveRecord::Migration" })
    places = Sigfactory::Workspace.new(dir, contracts: SHIPPED).send(:written_variables, all.keys, facts)
    places.find { |key, _| key.include?("Time#advance calls change") }&.last
  end
end
KEPT.each { |name, text| (at = ask.(text)) ? puts("held at #{at}: #{name} (a control that should be kept)") : puts("kept: #{name} (right)") }
HELD.each { |name, text| (at = ask.(text)) ? puts("held at #{at}: #{name}") : puts("KEPT, WRONG: #{name}") }
