# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "sigfactory"
require "sigfactory/cli"
require_relative "rename_modules"

class RenameModulesTest < Minitest::Test
  def test_only_a_local_module_named_by_a_prepend
    source = <<~RUBY
      module Hook
      end
      class Record
      end
      module Other
      end
      on_load { Adapter.prepend Hook }
      Adapter.singleton_class.prepend(Hook)
      Adapter.prepend Record
      Adapter.prepend External
      Adapter.prepend lookup(:Other)
    RUBY
    assert_equal ["Hook"], RenameModules.names(source)
    assert_empty RenameModules.names("module Hook; end; Adapter.include Hook")
    assert_empty RenameModules.names("module Hook; end; Adapter.prepend Hook; (")
  end

  def test_only_the_missing_declaration_of_the_same_module
    Dir.mktmpdir do |dir|
      files = { "hook.rbs" => "module ::Hook\nend\n" }
      assert_equal files.values, RenameModules.additional(%w[Hook Other], files, dir)
      ["class Hook\nend", "module HOOK\nend", "module Hook\nend\nmodule Other\nend"].each do |other|
        assert_empty RenameModules.additional(["Hook"], { "hook.rbs" => other }, dir)
      end
      File.write(File.join(dir, "hook.rbs"), "module Hook\nend")
      assert_empty RenameModules.additional(["Hook"], files, dir)
    end
  end

  def test_a_command_calls_its_own_class_after_defining_it
    source = <<~RUBY
      Old.run
      class Old; end
      class Tool; end
      class Child < Tool; end
      class Tool::Nested; end
      Tool.run
      Tool.run
      Child.run
      Tool::Nested.run
      External.run
    RUBY
    assert_empty RenameModules.called_classes(source)
    direct = "class Tool; def self.run = 7; end"
    assert_equal ["Tool"], RenameModules.called_classes("#{direct}; Tool.run")
    assert_equal ["Tool"], RenameModules.called_classes(<<~RUBY)
      require File.expand_path("../config/environment", File.dirname(__FILE__))
      class Tool
        class << self
          def run = prepare
          private
          def prepare = 7
        end
      end
      Tool.run
    RUBY
    [
      "#{direct}; load 'script/switch.ru'; Tool.run(42)",
      "#{direct}; load 'script/switch.ru'; Tool.run",
      "#{direct}; Tool.run(replace)",
      "#{direct}; Tool.run; switch",
      "class Tool; def self.run = 7; change; end; Tool.run",
      "class Tool; class << self; private; def run = 7; end; end; Tool.run",
      "class Tool; def self.run = 7; def self.run(n) = n; end; Tool.run",
      "class Tool; def run = 7; end; Tool.run"
    ].each { |command| assert_empty RenameModules.called_classes(command), command }
    assert_empty RenameModules.called_classes("class Tool; end; Tool.run(")
    assert_empty RenameModules.called_classes("class Tool; end; def run; Tool.run; end")
    Dir.mktmpdir do |dir|
      files = { "tool.rbs" => "class ::Tool\n  def self.run: () -> untyped\nend\n" }
      assert_equal files.values, RenameModules.additional(["Tool"], files, dir, RBS::AST::Declarations::Class)
      assert_empty RenameModules.additional(["Tool"], files, dir)
    end
  end

  def test_other_scripts_may_define_the_name_without_calling_it
    first = "class Tool; end; Tool.run; module Hook; end; Tool.prepend Hook"
    names = %w[Tool Hook]
    remaining = lambda do |second|
      texts = [first, second]
      outlines = texts.flat_map { Sigfactory::Outline.of(_1) }
      RenameModules.unambiguous(names, outlines, texts)
    end
    assert_equal %w[Tool Hook], remaining.call("class Other; end; Tool.run")
    assert_equal %w[Hook], remaining.call("class ::Tool; def self.run; end; end")
    assert_equal %w[Hook], remaining.call("class Tool; end; Tool.run")
    assert_equal %w[Hook], remaining.call("Tool = Class.new")
    assert_equal %w[Tool], remaining.call("module Hook; end")
    assert_empty remaining.call("Object.const_set(dynamic_name, Class.new)")
    assert_equal %w[Tool Hook], remaining.call("Other.send(:private, :run)")
    assert_equal %w[Tool Hook], remaining.call("Other.class_eval { include Mix }")
  end
  def test_an_indirect_writer_can_replace_a_script_class
    script = "class Tool; def self.run = 7; end; key = Tool.name; replacement = Class.new"
    [
      "Object.public_send(:const_set, key, replacement)",
      "Object.send(:const_set, key, replacement)",
      "Object.__send__(selector, key, replacement)",
      "Object.public_send(*arguments)",
      "Object.method(:const_set).call(key, replacement)",
      "Object.public_method(selector)[key, replacement]",
      "Module.instance_method(:const_set).bind_call(Object, key, replacement)",
      "Object.const_set(*arguments)",
      "Object.then(&:method)",
      'swap(Object, key, replacement, &"const_set".to_sym)',
      'swap(Object, key, replacement, &writer)',
      "Object.class_eval { public_send(selector, key, replacement) }",
      "Object.class_eval(source)",
      "class Module; alias swap const_set; end"
    ].each do |write|
      texts = [script, write, "Tool.run(42)"]
      assert_empty RenameModules.unambiguous(["Tool"], texts.flat_map { Sigfactory::Outline.of(_1) }, texts), write
    end
  end

  def test_only_fixed_calls_without_arguments_or_a_block_are_like_direct_calls
    %w[send __send__ public_send].each do |dispatch|
      refute RenameModules.indirect?("other.#{dispatch}(:ready?)")
      %w[selector :const_set :send :method :eval :remove_const].each do |selector|
        assert RenameModules.indirect?("other.#{dispatch}(#{selector})")
      end
      assert RenameModules.indirect?("other.#{dispatch}(:run, *args)")
      assert RenameModules.indirect?("other.#{dispatch}(:run) { |x| x }")
      assert RenameModules.indirect?("other.#{dispatch}(:run, &block)")
    end
  end

end
