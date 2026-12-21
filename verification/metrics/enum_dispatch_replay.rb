# frozen_string_literal: true

# Run in a fresh process from the target checkout with ruby -Ilib.
# The optional reproduction flag requires the known discrepancy.
require "bundler"
require "active_record"
require "sigfactory"
require "sigfactory/reflect"
require "./test/test_helper"

module EnumDispatchReplay
  Reflect = Sigfactory::Reflect
  Flag = "SIGFACTORY_ENUM_DEPENDENCIES"
  ENV[Flag] = "1"
  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Base.connection.create_table(:enum_trials) { |t| t.integer :status }
  ActiveRecord::Base.singleton_class.prepend(Reflect::ScopeRecorder)
  ActiveRecord::Base.singleton_class.prepend(Reflect::EnumRecorder)

  module ChangeWhere
    def where(*) = "replacement"
  end

  module ChangeActive
    def active = "replacement"
  end
end

class EnumTrial < ActiveRecord::Base
  enum :status, {active: 0, inactive: 1}
  scope :visible, -> { active }
  default_scope { extending(EnumDispatchReplay::ChangeWhere) }
end

class EnumControl < ActiveRecord::Base
  self.table_name = "enum_trials"
  enum :status, {active: 0, inactive: 1}
  scope :visible, -> { active }
  def self.where(*) = "replacement"
end

module EnumDispatchReplay
  def self.signature(enabled)
    ENV[Flag] = enabled ? "1" : "0"
    Reflect::SHOWN.clear
    data = JSON.parse(Shop.facts.to_json)
    data.fetch("models") << Reflect.model(EnumTrial, __dir__, ["EnumTrial"], [EnumTrial], [__dir__])
    facts = Sigfactory::Facts.parse(JSON.generate(data))
    files = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, [])
    decls = RBS::Parser.parse_signature(files.fetch("enum_trial.rbs")).last
    owner = decls.find { |d| d.name.to_s == "::EnumTrial" }
    entry = owner.members.grep(RBS::AST::Members::MethodDefinition).find do |m|
      m.kind == :singleton && m.name == :visible
    end
    raise unless entry.overloads.one?
    entry.overloads.first.method_type.type.return_type.to_s
  end

  def self.run
    raise unless EnumTrial.visible == "replacement"
    raise unless EnumControl.visible.is_a?(ActiveRecord::Relation)
    [ChangeActive, ChangeWhere].each do |mod|
      raise unless EnumControl.all.extending(mod).visible == "replacement"
    end
    off, on = [false, true].map { signature(_1) }
    puts "visible returns String, off=#{off}, on=#{on}"
    raise unless off == "untyped"
    if Reflect.respond_to?(:enum_relation?)
      root = Gem.loaded_specs.fetch("activerecord").full_gem_path
      EnumControl.define_singleton_method(:active) { "replacement" }
      raise unless EnumControl.visible == "replacement"
      raise if Reflect.enum_relation?(EnumControl, "active", root)
    end
    if ARGV.delete("--reproduce")
      raise unless on.include?("ActiveRecord_Relation") && !on.include?("String")
    else
      raise "extended relation must remain untyped" unless on == "untyped"
    end
  end
end

EnumDispatchReplay.run
