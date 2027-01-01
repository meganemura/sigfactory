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
end
