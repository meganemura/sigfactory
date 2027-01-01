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
    assert_equal ["Tool"], RenameModules.called_classes(source)
    assert_empty RenameModules.called_classes("class Tool; end; Tool.run(")
    assert_empty RenameModules.called_classes("class Tool; end; def run; Tool.run; end")
    Dir.mktmpdir do |dir|
      files = { "tool.rbs" => "class ::Tool\n  def self.run: () -> untyped\nend\n" }
      assert_equal files.values, RenameModules.additional(["Tool"], files, dir, RBS::AST::Declarations::Class)
      assert_empty RenameModules.additional(["Tool"], files, dir)
    end
  end
end
