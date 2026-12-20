# frozen_string_literal: true

require "minitest/autorun"
require_relative "changes"

class BangTest < Minitest::Test
  def test_one_message_token_only
    Dir.mktmpdir do |dir|
      file = File.join(dir, Changes::GENERATOR)
      FileUtils.mkdir_p(File.dirname(file))
      source = <<~'CODE'
        # 日本語 .gsub()
        class GitBranchnameGenerator
          def branchname
            "#{@username}-update-docs-#{@doc_path}-for-pr".gsub(/[^a-zA-Z0-9_]/, "-")
          end
        end
      CODE
      File.write(file, source)
      methods = Changes.methods_for(dir)
      expected = Changes.bang_snapshot(dir, methods)
      refute_equal expected, Changes.snapshot(dir)
      updated = source.sub(".gsub(/", ".gsub!(/")
      File.write(file, updated)
      assert_equal expected, Changes.snapshot(dir)
      File.write(file, updated.sub("0-9_", "0-9_-"))
      refute_equal expected, Changes.snapshot(dir)
      File.write(file, updated)
      File.write(File.join(dir, "app", "extra.rb"), "# new file")
      refute_equal expected, Changes.snapshot(dir)
    end
  end

  def test_fresh_receiver
    inputs = [nil, "", "a", "-", "資料", "a/b", "x\ny"]
    inputs.repeated_permutation(2) do |a, b|
      buffer = "#{a}-update-docs-#{b}-for-pr"
      refute_predicate buffer, :frozen?
      refute_same a, buffer unless a.nil?
      refute_same b, buffer unless b.nil?
      expected = buffer.gsub(/[^a-zA-Z0-9_]/, "-")
      actual = buffer.gsub!(/[^a-zA-Z0-9_]/, "-")
      assert_same buffer, actual
      assert_equal expected, actual
    end
    assert_raises(FrozenError) { "-".gsub!(/[^a-zA-Z0-9_]/, "-") }
    assert_nil (+"abc").gsub!(/[^a-zA-Z0-9_]/, "-")
  end

  def test_lean
    Constructor.verify("import Bang\n#print axioms Bang.verified_change\n",
                       models: Constructor::MODELS + %w[Fields Lifetime Branch Show Columns Substitution Bang])
  end
end
