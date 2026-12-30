# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"
require "open3"

# Ruby allows `def row(_, _)`. What sigfactory knows of a parameter it keeps
# by the name, so the type of one of the two was written on both.
class TwinNamesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_parameters_of_one_name_get_no_type
    Dir.mktmpdir do |dir|
      {
        "twin.gemspec" => "Gem::Specification.new { |s| s.name = \"twin\"; s.version = \"1\" }\n",
        "Steepfile" => "target(:lib) { signature \"sig\"; check \"lib\" }\n",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "lib/twin.rb" => <<~RUBY
          class Twin
            def go = [row(1, "x"), apart(1, "x"), ask("a", 1)]

            def ask(_, _) = _.upcase

            def rest(_a, *_a) = _a

            def block(_a, &_a) = _a

            def flag(_a, full, _a:) = full ? _a.go : nil

            def five(_, _) = 5

            private

            def row(_, _) = _.to_s

            def apart(_a, _b) = _a.to_s
          end
        RUBY
      }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      out, status = Open3.capture2e(RbConfig.ruby, "-I#{ROOT}/lib", "#{ROOT}/exe/sigfactory", "rbs", chdir: dir)
      assert_predicate status, :success?, out
      lines = Dir.glob(File.join(dir, "sig/sigfactory/**/*.rbs")).flat_map { File.readlines(_1) }.grep(/def (?!go|to_s|upcase)|^\s+\|/).map(&:strip)
      assert_equal [
        "def ask: (untyped _, untyped _) ?{ (?) -> untyped } -> untyped",
        "def block: (untyped _a) ?{ (?) -> untyped } -> untyped",
        "def five: (untyped _, untyped _) ?{ (?) -> untyped } -> ::Integer",
        "def flag: (untyped _a, top full, _a: untyped) ?{ (?) -> untyped } -> untyped",
        "def rest: (untyped _a, *untyped _a) ?{ (?) -> untyped } -> untyped",
        "private def apart: (::Integer _a, ::String _b) ?{ (?) -> untyped } -> ::String",
        "private def row: (untyped _, untyped _) ?{ (?) -> untyped } -> untyped"
      ], lines.sort
    end
  end
end
