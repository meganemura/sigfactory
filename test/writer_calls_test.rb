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
    # What the libraries mix into every object writes no attribute, and another module may.
    every = %w[Object PP::ObjectMixin ActiveSupport::Tryable ActiveSupport::ToJsonWithActiveSupportEncoder JSON::GeneratorMethods Kernel BasicObject]
    assert_nil why("Box.new({ size: 1 })", above: every)
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("Box.new({ size: 1 })", above: [*every, "Virtus"])
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("box.with(size: 1) { go }", above: ["Object"])
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("FactoryBot.define { factory(:box) { size { 1 } } }", above: ["Object"])
  end

  # FactoryBot writes to the class that a factory names, and asks the name of
  # each attribute in its own block.
  def test_a_factory_of_another_class_opens_no_writer_of_a_plain_one
    named = "a hash may hand it to size= by the name at a.rb:1"
    plain = ->(text) { why(text, above: ["Object"]) }
    lid = "FactoryBot.define { factory(:lid) { size { 1 } } }"
    assert_nil plain.(lid)
    assert_equal named, why(lid)
    ["factory(:thing, class: Box)", "factory(:thing, class: \"Box\")", "factory(:thing, class: kind)", "factory(:thing, aliases: [:box])", "factory(name)"].each do |call|
      assert_equal named, plain.("FactoryBot.define { #{call} { size { 1 } } }"), call
    end
    ["Fabricator(:lid) { size 1 }", "#{lid}; FactoryBot::Factory.new(name)", "#{lid}; make(FactoryBot)", "#{lid}; Lid = Box"].each do |text|
      assert_equal named, plain.(text), text
    end
    ["initialize_with { Box.new }", "initialize_with { shelf.box }"].each do |call|
      assert_equal named, plain.("FactoryBot.define { factory(:lid) { size { 1 }; #{call} } }"), call
    end
    assert_nil plain.("class Lid; belongs_to :box; end; FactoryBot.define { factory(:lid) { size { 1 }; initialize_with { shelf.box } } }")
  end

  def test_a_reader_called_in_a_method_names_no_attribute_of_a_factory
    lid = "FactoryBot.define { factory(:lid) }"
    assert_nil why("class Box; def big? = size > 3; def all = lids.map { size }; end; #{lid}")
    ["class Box; def big = go { size }; end", "module Big; def big? = size > 3; end", "class Object; def big? = size > 3; end", "def big? = size > 3",
     "class Box; def big = lids.map { size }; def map; end; end"].each do |text|
      assert_equal "a hash may hand it to size= by the name at a.rb:1", why("#{text}; #{lid}"), text
    end
  end

  def test_the_condition_of_a_callback_is_a_method_and_no_key
    assert_nil why("class Box; validate :fits, if: :size; before_save :stamp, unless: %i[size]; end")
    named = "a hash may hand it to size= by the name at a.rb:1"
    assert_equal named, why("class Box; validates :lid, with: { size: 1 }; end")
    assert_equal named, why("class Box; def self.before_all(**row) = new(row); before_all size: 1; before_all if: :size; end")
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

  # A hash of which the text shows every key, on the way to the record.
  def test_a_hash_whose_keys_the_text_shows_opens_no_other_writer
    held = "the call of new at a.rb:1 may hand it a hash whose keys no text spells"
    ["Box.new(params.require(:box).permit(:colour, lids: [:depth]).except(:colour))", "Box.new(params.expect(box: [:colour]))",
     "Box.new(params.fetch(:box, {}).permit(:colour))", "Box.new(params.permit(:colour).merge(depth: 1))",
     "def make; row = { colour: 1 }; row[:depth] = 2; Box.new(row); end", "def make; row = { colour: 1 }; Box.new(**row, depth: 2); end",
     "class Desk; def make = Box.new(row.except(:id)); def row; one = params.permit(:colour); one[:depth] = 1; one; end; end",
     "def make; row = Lid.connection.exec_query(\"select colour from lids\").first; Box.new(row); end",
     "Box.new(big ? { colour: 1 } : {})"].each { |text| assert_nil why(text), text }

    ["Box.new(params.permit(names))", "Box.new(params.permit(meta: {}))", "Box.new(params.permit(:colour).merge(row))", "Box.new(row.permit(:colour))",
     "def params = row; Box.new(params.permit(:colour))", "def make(row); Box.new(row); end", "def make; row = { colour: 1 }; row[name] = 2; Box.new(row); end",
     "def make; row = { colour: 1 }; fill(row); Box.new(row); end", "def make; row = { colour: 1 }; row.merge!(other); Box.new(row); end",
     "def make; row = { colour: 1 }; row = other; Box.new(row); end", "def make; row = { colour: 1 }; [1].each { |row| Box.new(row) }; end",
     "def make; row = { colour: 1 }; other = row; other[name] = 1; Box.new(row); end", "class Desk; def make = Box.new(row); def row = other; end",
     "class Desk; def make = Box.new(row); def row; return other if big; { colour: 1 }; end; end",
     "class Desk; def make = Box.new(row); def row = { colour: 1 }; end; class Low < Desk; def row = other; end",
     "def make; row = Lid.connection.exec_query(\"select * from lids\").first; Box.new(row); end",
     "def make; row = Lid.connection.exec_query(\"select \#{name} from lids\").first; Box.new(row); end", "Box.new(big ? { colour: 1 } : row)"].each do |text|
      assert_equal held, why(text), text
    end
    assert_equal "a hash may hand it to size= by the name at the text of a query",
                 why("def make; row = Lid.connection.exec_query(\"select 1 as size\").first; Box.new(row); end")
  end

  # The constant that a call is written on says the class, also where the
  # checker reads no such file.
  def test_a_call_on_the_constant_of_another_class_fills_no_record_of_this_one
    held = "the call of new at a.rb:1 may hand it a hash whose keys no text spells"
    assert_nil why("Lid.new(row)")
    assert_nil why("Shelf::Lid.new(row)")
    assert_nil why("class Cap; accepts_nested_attributes_for :box; end; Lid.new(row)")
    assert_nil why("stub_const(\"Lid::SIZE\", 3); stub_const(Lid, :SIZE, 3); Lid.new(row)")
    ["Box.new(row)", "Shelf::Box.new(row)", "Lid = Box; Lid.new(row)", "Object.const_set(:Lid, Box); Lid.new(row)", "stub_const(\"Lid\", Box); Lid.new(row)", "Object.const_set(name, Box); Lid.new(row)", "Shelf = Store; Shelf::Lid.new(row)", "Lid.new(row); lids.new(row)",
     "class Lid; accepts_nested_attributes_for :box; end; Lid.new(row)", "class Lid < Cap; end; class Cap; accepts_nested_attributes_for :box; end; Lid.new(row)",
     "module Caps; def self.included(to) = to.accepts_nested_attributes_for(:box); end; Lid.new(row)"].each { |text| assert_equal held, why(text), text }
  end

  def test_a_query_and_a_connection_take_no_hash_of_attributes
    ["Box.where(\"size > ?\", low)", "Box.where(Lid.where(id: 1).arel.exists)", "Box.where(table[:id].not_in(ids))",
     "ActiveRecord::Base.connection.update(statement)", "expect(it).to have_received(:go).with(row)"].each { |text| assert_nil why(text), text }
    assert_equal "the call of where at a.rb:1 may hand it a hash whose keys no text spells", why("Box.where(row)")
    assert_equal "the call of update at a.rb:1 may hand it a hash whose keys no text spells", why("shelf.connection.update(row)")
  end

  def test_parameters_that_permit_any_key_are_a_hash_of_unknown_keys
    rows = [[1, "new", "const", "singleton(::Box)", "::ActionController::Parameters"]]
    assert_equal "the call of new at a.rb:1 may hand it a hash whose keys no text spells", why("Box.new(params.permit!)", rows:)
  end
end
