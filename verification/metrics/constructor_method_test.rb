# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "constructor_method"

class ConstructorMethodTest < Minitest::Test
  SIGNATURE = "(username: ::String | nil, doc_path: ::String | nil) ?{ (?) -> untyped } -> void"
  ROWS = %w[username doc_path].map { { "parameter" => _1, "type" => "::String | nil" } }
  ROUNDS = { "equal" => true, "parameters" => [ROWS, ROWS] }

  def compare(definitions, rounds = ROUNDS)
    ConstructorMethod.evidence({ "rounds" => rounds }, ROWS, definitions, SIGNATURE)
  end

  def test_rejects_partial_or_altered_method
    assert_includes compare([[SIGNATURE]]), SIGNATURE
    [[], [[]], [[SIGNATURE, SIGNATURE]], [[SIGNATURE.sub("void", "nil")]],
     [[SIGNATURE.sub("?{", "{")]], [[SIGNATURE.sub(" | nil", "")]]].each do |bad|
      assert_raises(RuntimeError) { compare(bad) }
    end
  end

  def test_rejects_unsettled_or_different_rounds
    assert_raises(RuntimeError) { compare([[SIGNATURE]], ROUNDS.merge("equal" => false)) }
    assert_raises(RuntimeError) { compare([[SIGNATURE]], ROUNDS.merge("parameters" => [[], ROWS])) }
  end

  def test_reopened_class_in_another_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sig/sigfactory")
      FileUtils.mkdir_p(path)
      two = "class ::GitBranchnameGenerator\n  def initialize: #{SIGNATURE}\nend\n"
      File.write(File.join(path, "one.rbs"), two)
      File.write(File.join(path, "two.rbs"), two)
      all, = ConstructorMethod.inventory(dir)
      assert_equal 2, all.fetch(ConstructorMethod::KEY).size
      assert_raises(RuntimeError) { compare(all.fetch(ConstructorMethod::KEY)) }
    end
  end
end
