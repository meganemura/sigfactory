# frozen_string_literal: true

require "test_helper"
require "sigfactory/results"
require "json"
require "tmpdir"
require "fileutils"

# A method that gives a hash whose keys the checker does not keep.
class LostKeysTest < Minitest::Test
  R = Sigfactory::Results

  def test_the_type
    assert_equal "::Hash[untyped, untyped]", R.lost_hash(["::Hash[::Symbol, ::Integer]", "::Hash[::Symbol, untyped]"])
    assert_equal "::Hash[untyped, untyped] | nil", R.lost_hash(["::Hash[::Symbol, (::Integer | ::String)]?"])
    assert_equal "::Hash[untyped, untyped] | nil", R.lost_hash(["bot", "nil", "::Hash[::Symbol, ::Integer]"])
    assert_nil R.lost_hash(["::Hash[::Symbol, ::Integer]", "::String"])
    assert_nil R.lost_hash(["::Hash[::Symbol, ::Integer]", "untyped"])
    assert_nil R.lost_hash(["nil"])
    assert_nil R.lost_hash([])
  end

  def test_a_project_with_the_switch_on
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      # A name in a list keeps the record away.
      File.write(File.join(root, "lib/desk.rb"), <<~APP)
        class Desk
          def self.names = [:row, :maybe, :changed, :params, :other]
          def row = { a: 1, b: "x" }
          def use = takes(**row)
          def takes(a:, b:) = [a, b]
          def changed = { a: 1 }
          def changes = changed["b"] = 2

          # The call on it has no answer for nil.
          def maybe(x) = (x ? { a: 1 } : nil)
          def reads = maybe(1)[:a]
        end

        class Base
          def params = { a: 1 }
          def other = { a: 1 }
        end

        class Sub < Base
          def params = { b: "x" }
          def other = eval("1")
        end
      APP
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      types = lambda do
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").select { _1["type"].to_s.include?("Hash") }.to_h { ["#{_1["owner"]}##{_1["name"]}", _1["type"]] }
      end
      assert_empty types.call
      ENV["SIGFACTORY_LOST_KEYS"] = "1"
      hash = "::Hash[untyped, untyped]"
      assert_equal({ "::Desk#row" => hash, "::Desk#changed" => hash, "::Base#params" => hash, "::Sub#params" => hash }, types.call)
    end
  ensure
    ENV.delete("SIGFACTORY_LOST_KEYS")
  end
end
