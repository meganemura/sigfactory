# frozen_string_literal: true

require "test_helper"
require "sigfactory/parameters"
require "sigfactory/record_ends"
require "hegel"
require "tmpdir"

# Which defs give a new hash with its keys written out, and when the record
# of one stands, as Workspace asks it.
class RecordEndsTest < Minitest::Test
  include Hegel::Syntax::Methods
  R = Sigfactory::RecordEnds
  P = Sigfactory::Parameters
  ROW = "{ :id => ::Integer, :name => ::String }"

  def keys(text) = R.scan(text).to_h { [_1.name, _1.keys] }

  def call(name, receiver_type: ROW, arguments: [], spread: nil, keywords: {})
    P::Call.new(path: "a.rb", line: 2, name: name, kind: "typed", receiver: "lvar", receiver_type: receiver_type, reached: [],
                arguments: arguments, keywords: keywords, spread: spread)
  end

  def changed?(*calls, kept: []) = R.changed?(ROW, calls, kept)

  def test_the_defs_whose_every_exit_is_a_hash_with_the_same_keys
    assert_equal({ "row" => %i[id name], "early" => %i[id name], "maybe" => %i[id], "branches" => %i[id], "odd" => [:"a b", :if] }, keys(<<~RUBY))
      def row = { name: "a", id: 1 }
      def early
        return { id: 1, name: "a" } if done?
        { name: name, id: nil }
      end
      def maybe
        return if done?
        raise "no" unless ready?
        { id: 1 }
      end
      def branches
        if done? then { id: 1 } else { id: 2 } end
      end
      def odd = { "a b": 1, if: 2 }
    RUBY
  end

  def test_any_other_exit_keeps_the_def_out
    assert_empty keys(<<~'RUBY')
      def empty = {}
      def other = done? ? { id: 1 } : { id: 1, name: "a" }
      def spread = { id: 1, **more }
      def text_key = { "id" => 1 }
      def computed = { "a#{b}": 1 }
      def twice = { id: 1, "id": 2 }
      def kept = (@row ||= { id: 1 })
      def frozen = { id: 1 }.freeze
      def list = done? ? [1, 2] : { id: 1 }
      def bare
        return id: 1
      end
      def local
        row = { id: 1 }
        row
      end
      def in_block = [1].each { return [1] }.then { { id: 1 } }
      def unwritable = { 'a#{b}': 1 }
    RUBY
  end

  def test_a_key_is_one_that_rbs_reads_back
    Hegel.test do |tc|
      key = tc.draw(text(max_size: 6)).to_sym
      next unless R.key?(key)

      record = R.spelled({ key => "::Integer" })
      assert_equal({ key => "::Integer" }, R.fields(record))
      assert_equal({ key => "::Integer" }, R.fields(R.as_rbs(record)))
    end
  end

  def test_the_values_of_the_exits_join_key_by_key
    assert_equal ROW, R.joined([ROW], %i[id name], true)
    assert_equal "{ :id => ::Integer | ::String }", R.joined(["{ :id => ::Integer }", "{ :id => ::String }"], %i[id], true)
    assert_equal "#{ROW} | nil", R.joined([ROW, "nil"], %i[id name], false)
    assert_nil R.joined([ROW, "::Hash[::Symbol, ::Integer]"], %i[id name], false)
    assert_nil R.joined([ROW], %i[id], false)
    assert_nil R.joined(["untyped"], %i[id], false)
  end

  def test_a_value_that_may_change_is_untyped
    ["::Array[::String]", "::Hash[::Symbol, ::Integer]", "[::Integer, ::String]", "{ :x => ::Integer }", "::Integer | ::Set[::String]", "untyped"].each do |type|
      assert_equal "{ :id => ::Integer, :more => untyped }", R.joined(["{ :id => ::Integer, :more => #{type} }"], %i[id more], false), type
    end
    assert_nil R.joined(["{ :more => ::Array[::String] }"], %i[more], false)
  end

  def test_a_value_that_can_be_nil_is_untyped_where_the_method_is_called_twice
    row = "{ :id => ::Integer, :name => ::String | nil }"
    assert_equal row, R.joined([row], %i[id name], false)
    assert_equal "{ :id => ::Integer, :name => untyped }", R.joined([row], %i[id name], true)
    assert_nil R.joined([ROW, "nil"], %i[id name], true)
    assert_equal Set["row", "[]"], R.repeated("def a = row[:name] && row[:id]\ndef b = other\ndef c = other")
  end

  def test_only_a_read_of_a_written_key_leaves_the_record_standing
    refute changed?(call("[]", arguments: [["sym", ":id"]]), call("fetch", arguments: [["sym", ":id"], ["nil", "nil"]]), call("size"), call("key?", arguments: [["lvar", "untyped"]]))
    refute changed?(call("[]=", receiver_type: "::Hash[::Symbol, ::Integer]"))
    [
      call("[]", arguments: [["lvar", "::Symbol"]]), call("[]", arguments: [["sym", ":zip"]]), call("[]", arguments: [["send", ":id"]]), call("[]", spread: "::Array[::Symbol]"),
      call("dig", arguments: [["sym", ":id"], ["sym", ":x"]]), call("[]=", arguments: [["sym", ":id"], ["int", "::Integer"]]), call("merge"), call("to_h"), call("each"), call("=="),
      call("takes", receiver_type: "::Q", arguments: [["lvar", ROW]]), call("takes", receiver_type: "::Q", keywords: { "row" => ROW }), call("each", receiver_type: "::Array[#{ROW}]")
    ].each { |use| assert changed?(use), use.inspect }
  end

  def test_the_names_that_code_may_wrap_or_keep
    assert_equal Set["row", "a", "b"], R.named("memoize :row\nhelper(\"a\")\nmemoize def b = 1\nprivate def c = 1")
    assert_equal Set["row", "fill", "desk"], Sigfactory::TupleEnds.stored("$a = desk.row\nLIST[0] ||= fill\n@b = kept\nx = held")
  end

  # The switch writes the record, and a method whose hash a caller changes
  # stays untyped.
  def test_a_project_with_the_switch_on
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), <<~APP)
        class Desk
          def row = { id: 1, name: "a", tags: ["b"], "data-id": 2 }
          def label = row[:name]
          def spoiled = { id: 1 }
          def spoil = spoiled.delete(:id)
          def named = { id: 1 }
          def names = [:named]
        end
      APP
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      types = lambda do
        status, _, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
        JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").to_h { [_1["name"], _1["type"]] }.slice("row", "label", "spoiled", "named")
      end
      assert_equal({ "row" => nil, "label" => nil, "spoiled" => nil, "named" => nil }, types.call)
      ENV["SIGFACTORY_RECORD_RESULTS"] = "1"
      row = "{ :\"data-id\" => ::Integer, id: ::Integer, name: ::String, tags: untyped }"
      assert_equal({ "row" => row, "label" => "::String", "spoiled" => nil, "named" => nil }, types.call)
      assert_includes File.read(File.join(root, "sig/sigfactory/desk.rbs")), "-> #{row}\n"
    end
  ensure
    ENV.delete("SIGFACTORY_RECORD_RESULTS")
  end
end
