# frozen_string_literal: true

require "test_helper"

# Which attribute writers a text may call where the checker shows no call.
class WriterCallsTest < Minitest::Test
  Keyed = Sigfactory::KeyedWriters

  RECORD = %w[ActiveRecord::Base Object].freeze

  # @param rows [path, line, name, receiver, receiver type, argument types]
  def why(text, writer: "size=", above: RECORD, family: ["Box"], rows: [], mixed: Set.new)
    calls = rows.map do |line, name, receiver, type, *given|
      Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: type == "untyped" ? "untyped" : "typed", receiver:, receiver_type: type, reached: [],
                                       arguments: given.map { ["lvar", _1] }, keywords: {}, spread: nil, placed: nil)
    end
    method = Sigfactory::Parameters::Method.new(owner: "::Box", name: writer, parameters: [], callers: [], open: nil, forwarders: [], above: [], unfollowed: {})
    Keyed.new({ "a.rb" => text }, mixed:).opened([method], calls, { ["::Box", writer] => [above, family] }).first.open
  end

  def test_a_key_that_a_text_spells_opens_the_writer_of_a_record
    ["Box.new(size: 1)", "Box.new(\"size\" => 1)", "params.permit(:size)", "keys = %w[size]"].each do |text|
      assert_equal "a hash may hand it to size= by the name at a.rb:1", why(text), text
      assert_nil why(text, above: ["Object"]), text
    end
    assert_nil why("class Box\n  attr_accessor :size\n  validates :size, presence: true\nend")
  end

  def test_with_and_a_factory_write_to_an_object_of_any_class
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("box.with(size: 1) { go }", above: ["Object"])
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("FactoryBot.define { factory(:box) { size { 1 } } }", above: ["Object"])
  end

  def test_a_write_that_the_checker_does_not_show_opens_the_writer
    ["box.size += 1", "box.size ||= 1", "box.size, rest = 1, 2", "begin; rescue => box.size; end"].each do |text|
      assert_equal "the write at a.rb:1 calls size=, and the checker gives no type of what it passes", why(text, above: ["Object"]), text
    end
    assert_nil why("box.size ||= 1", rows: [[1, "size=", "lvar", "::Box", "::Integer"]])
  end

  def test_a_hash_of_unknown_keys_opens_the_writers_of_the_record_it_may_fill
    reason = "the call of %s at a.rb:1 may hand it a hash whose keys no text spells"
    assert_equal format(reason, "new"), why("Box.new(row)")
    assert_equal format(reason, "new"), why("Box.new(row)", rows: [[1, "new", "const", "singleton(::Box)", "::Hash[::String, untyped]"]])
    assert_equal format(reason, "new"), why("kind.new(row)", rows: [[1, "new", "lvar", "untyped", "untyped"]])
    assert_equal format(reason, "build"), why("shelf.boxes.build(row)", rows: [[1, "build", "send", "::Box::ActiveRecord_Associations_CollectionProxy", "untyped"]])
    assert_equal format(reason, "create!"), why("class Box; def self.load(row) = create!(row); end", rows: [[1, "create!", nil, nil, "untyped"]])
    assert_equal format(reason, "create!"), why("module Loads; def load(row) = create!(row); end", rows: [[1, "create!", nil, nil, "untyped"]])
    assert_equal format(reason, "new"), why("Box.new(lids_attributes: row)", rows: [[1, "new", "const", "singleton(::Box)"]].map { [*_1, "::Hash[untyped, untyped]"] })
    assert_equal format(reason, "update_attribute"), why("box.update_attribute(name, 1)", rows: [[1, "update_attribute", "lvar", "::Box", "untyped"]])

    assert_nil why("Lid.new(row)", rows: [[1, "new", "const", "singleton(::Lid)", "untyped"]])
    assert_nil why("Box.new(row)", rows: [[1, "new", "const", "singleton(::Box)", "::ActionController::Parameters"]])
    assert_nil why("class Lid; def self.load(row) = create!(row); end", rows: [[1, "create!", nil, nil, "untyped"]])
    assert_nil why("module Loads; def load(row) = create!(row); end", rows: [[1, "create!", nil, nil, "untyped"]], mixed: Set["Loads"])
    concern = "module Loads; class_methods do; def load(row) = create!(row); end; end"
    assert_nil why(concern, rows: [[1, "create!", nil, nil, "untyped"]], mixed: Set["Loads::ClassMethods"])
    assert_equal format(reason, "create!"), why(concern, rows: [[1, "create!", nil, nil, "untyped"]], mixed: Set["Loads::ClassMethods"], family: %w[Box Loads::ClassMethods])
    assert_nil why("Box.new(row)", above: ["Object"])
    assert_nil why("Box.new(colour: 1, lids_attributes: [{ depth: 1 }])")
  end

  def test_parameters_that_permit_any_key_are_a_hash_of_unknown_keys
    rows = [[1, "new", "const", "singleton(::Box)", "::ActionController::Parameters"]]
    assert_equal "the call of new at a.rb:1 may hand it a hash whose keys no text spells", why("Box.new(params.permit!)", rows:)
  end
end
