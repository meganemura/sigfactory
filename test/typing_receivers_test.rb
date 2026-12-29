# frozen_string_literal: true

require "test_helper"
require_relative "../verification/targets/typing_receivers"

class TypingReceiversTest < Minitest::Test
  def call(name, type)
    { "method_name" => name, "kind" => type ? "typed" : "untyped", "receiver_type" => type,
      "start" => { "line" => 1, "column" => 0 }, "end" => { "line" => 1, "column" => 8 } }
  end

  def file(path, *calls)
    { "path" => path, "kind" => "ruby", "status" => "typed", "calls" => calls }
  end

  def test_tracks_reversals_and_ambiguous_calls_separately
    path = "spec/use.rb"
    read = call("read", "::Book")
    before = file(path, read, call("title", nil), call("print", nil))
    after = file(path, call("title", "::Book"), call("read", "::Sigfactory::_Needs_read"), read, call("print", nil))
    result = TypingReceivers.compare({ path => before }, { path => after })
    assert_nil result[:application]
    assert_equal [2, 1, 0], result[:tests].values_at(:matched, :gained, :lost)
    assert_equal({ typed: 1, total: 3, unpaired: 1 }, result[:tests][:before])
    assert_equal({ typed: 2, total: 4, unpaired: 2 }, result[:tests][:after])
    after["calls"].delete(read)
    assert_equal 1, TypingReceivers.group([before], [after])[:lost]
    assert_raises(ArgumentError) { TypingReceivers.compare({ path => before }, {}) }
  end

  def test_requires_test_preparation_and_every_source_when_roots_are_given
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/.sigfactory")
      Dir.mkdir("#{root}/test")
      File.write("#{root}/test/use.rb", "")
      facts = "#{root}/.sigfactory/facts.json"
      files = { "test/use.rb" => file("test/use.rb") }
      refute TypingReceivers.compare(files, files)[:test_inputs_checked]
      check = -> { TypingReceivers.compare(files, files, roots: [root, root]) }
      File.write(facts, JSON.generate(check_tests: false))
      assert_raises(ArgumentError) { check.call }
      File.write(facts, JSON.generate(check_tests: true, infer_types: false, check_templates: true))
      assert check.call[:test_inputs_checked]
      Dir.mkdir("#{root}/test/archive.rb")
      assert check.call[:test_inputs_checked]
      Dir.mkdir("#{root}/test/.hidden")
      %w[test/.extra.rb test/.hidden/extra.rb].each do |path|
        File.write("#{root}/#{path}", "")
        assert_raises(ArgumentError) { check.call }
        files[path] = file(path)
        assert check.call[:test_inputs_checked]
      end
      Dir.mkdir("#{root}/shared")
      File.write("#{root}/shared/extra.rb", "")
      File.symlink("../shared", "#{root}/test/models")
      assert_raises(ArgumentError) { check.call }
      File.unlink("#{root}/test/models")
      File.write("#{root}/test/another.rb", "")
      assert_raises(ArgumentError) { check.call }
    end
  end

  def test_unread_files_never_improve_the_score
    Dir.mktmpdir do |dir|
      path = File.join(dir, "calls.json")
      app = file("app/use.rb", call("read", "::Book"))
      File.write(path, JSON.generate(files: [app]))
      assert_equal [app], TypingReceivers.read(path).values
      incomplete = file("app/use.rb", call("read", nil).except("start"))
      assert_raises(ArgumentError) { TypingReceivers.index([incomplete]) }
      [[], [app, app], [app.merge("status" => "no_data")]].each do |files|
        File.write(path, JSON.generate(files: files))
        assert_raises(ArgumentError) { TypingReceivers.read(path) }
      end
    end
  end
end
