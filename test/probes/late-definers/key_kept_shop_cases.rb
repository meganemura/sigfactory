# frozen_string_literal: true

# Controls: a helper that puts other methods in the place of a module's by
# keys its callers write out, a string put in front of another, and an
# object of Object.new that takes a module. None reaches Kept, whose label
# stays ::String.
SHOP = { "write" => {
  "app/models/kept.rb" => "class Kept\n  def title = \"t\"\n  def label = title\nend\n",
  "app/models/files.rb" => "module Files\n  def self.path = \"a\"\n  def self.link(text)\n    tag = %(<b>\#{path}</b>)\n    text.dup.prepend(tag)\n  end\nend\n",
  "app/models/kept_helper.rb" => "module KeptHelper\n  def other = 1\nend\n",
  "test/models/files_test.rb" => <<~'RUBY'
    require "test_helper"

    class FilesTest < ActiveSupport::TestCase
      def test_path
        with_files(path: "b") { assert_equal "b", Files.path }
        assert_equal "a", Files.path
      end

      def test_runner
        runner = lambda { |*| "c" }
        original = Files.method(:path)
        Files.define_singleton_method(:path, runner)
        assert_equal "c", Files.path
      ensure
        Files.define_singleton_method(:path, original)
      end

      def test_helper = assert_equal(1, Object.new.extend(KeptHelper).other)

      private

      def with_files(replacements)
        kept = replacements.to_h { |name, _value| [name, Files.method(name)] }
        replacements.each { |name, value| Files.define_singleton_method(name) { |*| value } }
        yield
      ensure
        kept&.each { |name, implementation| Files.define_singleton_method(name, implementation) }
      end
    end
  RUBY
} }.freeze
CASES = [["Kept", nil, "\"t\"", "Kept#label"]].freeze
