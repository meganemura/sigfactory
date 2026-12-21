# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/reflect"

class EnumDependencyTest < Minitest::Test
  Reflect = Sigfactory::Reflect
  FLAG = "SIGFACTORY_ENUM_DEPENDENCIES"

  def test_only_the_recorded_positive_enum_body_and_original_wrapper_count
    model = Class.new
    Dir.mktmpdir do |root|
      wrapper = File.join(root, "lib/active_record/scoping/named.rb")
      body = File.join(root, "lib/active_record/enum.rb")
      FileUtils.mkdir_p(File.dirname(wrapper))
      File.write(wrapper, "def self.active = nil")
      File.write(body, "klass.scope value_method_name, -> { where(name => value) }\nother\n")
      model.class_eval(File.read(wrapper), wrapper, 1)
      refute Reflect.enum_relation?(model, "active", root)
      Reflect::SCOPE_METHODS[model] = { "active" => model.public_method(:active) }
      Reflect::SCOPE_BODIES[model] = { "active" => [body, 1] }
      assert Reflect.enum_relation?(model, "active", root)
      refute Reflect.enum_relation?(Class.new(model), "active", root)
      Reflect::SCOPE_EXTENSIONS[model] = { "active" => Module.new }
      refute Reflect.enum_relation?(model, "active", root)
      Reflect::SCOPE_EXTENSIONS.delete(model)
      Reflect::SCOPE_BODIES[model]["active"] = [body, 2]
      refute Reflect.enum_relation?(model, "active", root)
      Reflect::SCOPE_BODIES[model]["active"] = [body, 1]
      model.class_eval("def self.other = 42", wrapper, 1)
      model.singleton_class.alias_method(:active, :other)
      refute Reflect.enum_relation?(model, "active", root)
      model.define_singleton_method(:active) { 42 }
      refute Reflect.enum_relation?(model, "active", root)
    end
  ensure
    Reflect::SCOPE_METHODS.delete(model)
    Reflect::SCOPE_BODIES.delete(model)
    Reflect::SCOPE_EXTENSIONS.delete(model)
  end

  def test_default_scope_blocks_dependency_without_invoking_application_code
    model = Class.new do
      def self.default_scopes = [-> { raise "do not execute a default scope" }]
      def self.all = raise("do not query")
      def self.relation_delegate_class(*) = raise("the default already rules it out")
    end
    refute Reflect.enum_dispatch?(model, "/missing")
  end

  def test_facts_and_results_are_isolated_in_both_directions
    before = ENV[FLAG]
    Dir.mktmpdir do |root|
      workspace = Sigfactory::Workspace.new(root, contracts: [])
      ENV.delete(FLAG)
      ordinary = workspace.facts_path
      assert_equal File.join(root, Sigfactory::Workspace::FACTS), ordinary
      FileUtils.mkdir_p(File.dirname(ordinary))
      File.write(ordinary, Shop.facts.to_json)
      ENV[FLAG] = "1"
      assert_nil workspace.facts
      refute_equal ordinary, workspace.facts_path
      File.write(workspace.facts_path, Shop.facts.with(rails: "experiment").to_json)
      assert_equal "experiment", workspace.facts.rails
      ENV.delete(FLAG)
      assert_equal Shop.facts.rails, workspace.facts.rails
      assert_includes Sigfactory::Workspace::KEYED_SWITCHES, FLAG
    end
  ensure
    ENV[FLAG] = before
  end
end
