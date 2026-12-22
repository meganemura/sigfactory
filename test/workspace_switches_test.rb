# frozen_string_literal: true

# The decisions kept in .sigfactory/results.json are read back while their
# key holds, so every switch that changes what the rounds decide has to
# change the key, or a run reads back what the other setting decided.
require "test_helper"
require "tmpdir"

class WorkspaceSwitchesTest < Minitest::Test
  def test_every_switch_lib_reads_keys_the_decisions
    read = Dir.glob(File.expand_path("../lib/**/*.rb", __dir__)).flat_map { File.read(_1).scan(/ENV\["(SIGFACTORY_[A-Z_]+)"\]/).flatten }.uniq.sort
    assert_equal read, Sigfactory::Workspace::KEYED_SWITCHES.sort
  end

  def test_reader_safety_keys_unchecked_initializers_and_switch_order
    saved = ENV.delete("SIGFACTORY_READER_SAFETY")
    Dir.mktmpdir do |dir|
      key = -> { Sigfactory::Workspace.new(dir).send(:results_key, Shop.facts, []) }
      plain = key.call
      ENV["SIGFACTORY_READER_SAFETY"] = "1"
      active = key.call
      refute_equal plain, active
      FileUtils.mkdir_p(File.join(dir, "config/initializers"))
      path = File.join(dir, "config/initializers/a.rb")
      File.write(path, "attr_writer :other")
      before = key.call
      refute_equal active, before
      File.write(path, "attr_writer :_request")
      refute_equal before, key.call
      File.delete(path)
      assert_equal active, key.call
      ENV.delete("SIGFACTORY_READER_SAFETY")
      assert_equal plain, key.call
    end
  ensure
    ENV["SIGFACTORY_READER_SAFETY"] = saved
  end

  def test_each_switch_and_the_file_it_names_change_the_key
    Dir.mktmpdir do |dir|
      key = -> { Sigfactory::Workspace.new(dir).send(:results_key, Shop.facts, []) }
      saved = Sigfactory::Workspace::KEYED_SWITCHES.to_h { [_1, ENV.delete(_1)] }
      begin
        plain = key.call
        keys = Sigfactory::Workspace::KEYED_SWITCHES.map do |name|
          ENV[name] = "1"
          key.call.tap { ENV.delete(name) }
        end
        assert_equal keys.size + 1, [plain, *keys].uniq.size
        assert_equal plain, key.call
        named = File.join(dir, "foreign.json")
        File.write(named, %({"names":{}}))
        ENV["SIGFACTORY_FOREIGN_IVARS"] = named
        first = key.call
        File.write(named, %({"names":{"@x":"ext.c:1"}}))
        refute_equal first, key.call
      ensure
        saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
      end
    end
  end
end
