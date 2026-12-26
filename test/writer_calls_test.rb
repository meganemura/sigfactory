# frozen_string_literal: true

require "test_helper"

# Which attribute writers a text may call where the checker shows no call.
class WriterCallsTest < Minitest::Test
  Keyed = Sigfactory::KeyedWriters

  RECORD = %w[ActiveRecord::Base Object].freeze

  # The statements that make a constant a class of records.
  BASE = "class ApplicationRecord < ActiveRecord::Base; end; class Box < ApplicationRecord; end; class Lid < ApplicationRecord; end; "

  # A method of a controller, whose `params` is the request's.
  def acted(body) = "class BoxesController; def make = #{body}; end"

  # @param rows [path, line, name, receiver, receiver type, argument types]
  def why(text, writer: "size=", above: RECORD, family: ["Box"], rows: [], mixed: Set.new)
    calls = rows.map do |line, name, receiver, type, *given|
      Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: type == "untyped" ? "untyped" : "typed", receiver:, receiver_type: type, reached: [],
                                       arguments: given.map { ["lvar", _1] }, keywords: {}, spread: nil, placed: nil)
    end
    method = Sigfactory::Parameters::Method.new(owner: "::Box", name: writer, parameters: [], callers: [], open: nil, forwarders: [], above: [], unfollowed: {})
    Keyed.new({ "a.rb" => text }, mixed:, answers: { "BoxesController" => Set["make", "row"] }).opened([method], calls, { ["::Box", writer] => [above, family] }).first.open
  end

  def test_a_key_that_a_text_spells_opens_the_writer_of_a_record
    ["Box.new(size: 1)", "Box.new(\"size\" => 1)", "params.permit(:size)", "keys = %w[size]"].each do |text|
      assert_equal "a hash may hand it to size= by the name at a.rb:1", why(text), text
      assert_nil why(text, above: ["Object"]), text
    end
    assert_nil why("class Box\n  attr_accessor :size\n  validates :size, presence: true\nend")
  end

  # Each way by which a hash whose keys no text spells reaches a record later,
  # through another name, or through the class above.
  def test_the_ways_of_a_hash_beside_the_calls_that_fill
    data = "::Hash[::String, untyped]"
    held = ->(text, *rows) { why("#{BASE}#{text}", rows:) }

    refute_nil held.("Box.all.where!(data)", [1, "where!", "Box.all", "::Box::ActiveRecord_Relation", data])
    refute_nil held.("Box.all.merge(data)", [1, "merge", "Box.all", "::Box::ActiveRecord_Relation", data])
    refute_nil held.("all.merge(data)", [1, "merge", "all", "untyped", data])
    assert_nil held.("rows.merge(data)", [1, "merge", "rows", "::Hash[::String, untyped]", data]), "a merge of two hashes"
    assert_nil held.("Box.all.merge(Lid.all)", [1, "merge", "Box.all", "::Box::ActiveRecord_Relation", "::Lid::ActiveRecord_Relation"]), "a merge of two relations"
    refute_nil held.("Box.with_options(data) { |one| one.new }")
    assert_nil held.("with_options(on: :go) { validates :label }")
    refute_nil held.("kinds.each { |kind| kind.new(data) }", [1, "new", "kind", "singleton(::ApplicationRecord)", data])
    refute_nil held.("kinds.each { |kind| kind.new(data) }", [1, "new", "kind", "::Class", data])
    assert_nil held.("kinds.each { |kind| kind.new(data) }", [1, "new", "kind", "singleton(::Lid)", data]), "a class beside it"
  end

  # What `create!` gives is a record of the class all the same.
  def test_a_record_with_the_interface_of_how_it_was_made
    data = "::Hash[::String, untyped]"
    held = ->(type) { why("#{BASE}one.update(data)", rows: [[1, "update", "one", type, data]]) }

    assert_nil held.("::Lid & ::Lid::_Unsaved")
    assert_nil held.("(::Lid | ::Lid & ::Lid::_Unsaved | nil)")
    assert_nil held.("::Lid & ::Lid::_Record")
    refute_nil held.("::Box & ::Box::_Unsaved")
    refute_nil held.("::Lid | ::Box & ::Box::_Unsaved")
    ["::Lid::_Unsaved", "::Lid & ::Box::_Unsaved", "::_Saves", "::Object & ::Object::_Unsaved", "::ApplicationRecord & ::ApplicationRecord::_Unsaved"].each { refute_nil held.(_1), _1 }
  end

  def test_a_string_that_runs_as_code_spells_its_words
    assert_equal "a hash may hand it to size= by the name at a.rb:1", why("eval(\"Box.new(size: 1)\")")
    assert_equal "the code that instance_eval runs at a.rb:1 hands on the name of a method that fills an object from a hash", why("box.instance_eval(\"go(\#{name})\")")
    assert_nil why("puts(\"the size of it\")")
    assert_nil why("box.instance_eval { go }")
  end

  # The parameters of a request hold only what a text permits by name.
  def test_a_name_that_is_permitted_and_not_spelled_opens_the_parameters
    given = ->(text) { why("#{BASE}#{text}; Box.new(kept)", rows: [[1, "new", "Box", "singleton(::Box)", "::ActionController::Parameters"]]) }

    assert_nil given.("kept = params.permit(:label)")
    assert_nil given.("expect(box).to be")
    ["params.permit(*names)", "params.permit(names)", "params.expect(box: names)", "params.permit(box: {})", "params.public_send(:permit, *names)"].each { |text| refute_nil given.(text), text }
  end

  # A key that no text spells may join the parameters after `permit`, also
  # through another name of them, whose type the checker may not know.
  def test_a_key_added_to_permitted_parameters_opens_them
    request = "::ActionController::Parameters"
    given = ->(text, *rows) { why("#{BASE}#{text}; Box.new(kept)", rows: [[1, "new", "Box", "singleton(::Box)", request], *rows]) }

    refute_nil given.("kept = held.merge(data)", [1, "merge", "held", request, "untyped"])
    assert_nil given.("kept = held.merge(label: 1)", [1, "merge", "held", request, "::Hash[::Symbol, ::Integer]"])
    assert_nil given.("rows.merge(data)", [1, "merge", "rows", "::Hash[::String, untyped]", "untyped"]), "a hash"
    refute_nil given.("rows.merge!(data)", [1, "merge!", "rows", "untyped", "untyped"])
    refute_nil given.("held[name] = 1", [1, "[]=", "held", request, "untyped"])
    refute_nil given.("held[name] ||= 1", [1, "[]=", "held", request, "untyped"])
    assert_nil given.("held[:label] = 1", [1, "[]=", "held", request, ":label"])
    refute_nil given.("held.transform_keys { name }", [1, "transform_keys", "held", request, nil])
  end

  def test_a_record_known_by_a_module_of_rails
    data = "::Hash[::String, untyped]"
    held = ->(type, name = "update") { why("one.#{name}(data)", rows: [[1, name, "one", type, data]]) }

    %w[::ActiveRecord::Persistence ::ActiveModel::AttributeAssignment ::ActiveRecord::Relation ::ActiveRecord::Persistence::ClassMethods].each { |type| refute_nil held.(type), type }
    refute_nil held.("::ActiveRecord::Relation", "merge")
    %w[::Redis ::ActiveRecord::ConnectionAdapters::AbstractAdapter ::ActiveRecord::Result].each { |type| assert_nil held.(type), type }
  end

  def test_merge_and_with_options_by_another_way
    data = "::Hash[::String, untyped]"
    refute_nil why("Box.all.public_send(:merge, data)", rows: [[1, "public_send", "Box.all", "::Box::ActiveRecord_Relation", data]])
    refute_nil why("list.map(&Box.all.method(:merge))")
    refute_nil why("Box.public_send(:with_options, data) { |one| one.new }")
    refute_nil why("Box.all.merge({ create_with: data })", rows: [[1, "merge", "Box.all", "::Box::ActiveRecord_Relation", "::Hash[::Symbol, untyped]"]])
    refute_nil why("list.reduce(:merge)", rows: [[1, "reduce", "list", "::Array[untyped]", ":merge"]])
    assert_nil why("list.reduce(:merge)", rows: [[1, "reduce", "list", "::Array[::Hash[::Symbol, ::Integer]]", ":merge"]])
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

  # Ruby's reader of a command line writes the options to what `into:` gives,
  # and to no object of the app without it.
  def test_a_reader_of_a_command_line_builds_only_into_an_object
    named = "a hash may hand it to size= by the name at a.rb:1"
    plain = ->(text) { why("row = { size: 1 }; parser = OptionParser.new { |o| o.on(\"--size N\") { row[:size] = it } }; #{text}", above: ["Object"]) }
    ["parser.parse!", "parser.parse!(ARGV)", "rest = parser.order(ARGV); go(**row)", "parser.parse!(ARGV, exact: true)", "row = ARGV.getopts(\"s:\")"].each do |text|
      assert_nil plain.(text), text
    end
    ["parser.parse!(into: box)", "parser.order!(ARGV, **row)", "def go(...) = parser.parse!(...)", "parser.send(name, **row)", "go(into: box)",
     "class OptionParser; alias go parse!; end", "class OptionParser; alias_method :go, :parse!; end", "class OptionParser; alias_method :go, name; end",
     "class Own < OptionParser; def parse!(*all) = super(*all, **row); end", "parser.method(:parse!).call(ARGV, **row)"].each do |text|
      assert_equal named, plain.(text), text
    end
  end

  def test_the_text_that_says_what_a_test_is_about_names_no_attribute
    %w[describe context it scenario].each { |call| assert_nil why("#{call}(\"size\") { Box.new }"), call }
    named = "a hash may hand it to size= by the name at a.rb:1"
    ["describe(\"box\") { Box.new(\"size\" => 1) }", "describe(\"box\", size: 1) { Box.new }", "describe(:size) { Box.new }", "describe(\"size\")", "box.it(\"size\") { 1 }",
     "def it(name) = Box.new(name => 1); it(\"size\") { 1 }"].each do |text|
      assert_equal named, why(text), text
    end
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

  def test_the_assignment_itself_can_lend_the_query_string
    ["other = sql = %s; other", "(sql = %s)", "[sql = %s].first", "a = (sql = %s); a", "@kept = sql = %s; @kept"].each do |form|
      setup = form % '"select 1 as si"'
      text = "def make; #{setup} << 'ze'; row = Lid.connection.exec_query(sql).first; Box.new(row); end"
      refute_nil why(BASE + text), form
    end
  end

  def test_a_second_read_can_change_a_query_before_it_runs
    changes = ["other = sql; other << 'ze'", "finish(sql)", "[sql].first << 'ze'", "{ key: sql }[:key] << 'ze'",
               "@saved = sql; @saved << 'ze'", "hold { sql } << 'ze'", "sql.concat('ze')", "sql << 'ze'",
               "a, b = sql, 1; a << 'ze'", "a = [sql]; a.pop << 'ze'"]
    changes.product(["sql", "query"]).each do |change, var|
      text = "def make; sql = \"select 1 as si\"; #{change}; row = Lid.connection.exec_query(sql).first; Box.new(row); end"
      refute_nil why(BASE + text.gsub("sql", var)), change
    end
    assert_nil why(BASE + 'def make; sql = "select 1 as si"; row = Lid.connection.exec_query(sql).first; Box.new(row); end')
  end

  # A hash of which the text shows every key, on the way to the record.
  def test_a_hash_whose_keys_the_text_shows_opens_no_other_writer
    held = "the call of new at a.rb:1 may hand it a hash whose keys no text spells"
    [acted("Box.new(params.require(:box).permit(:colour, lids: [:depth]).except(:colour))"), acted("Box.new(params.expect(box: [:colour]))"),
     acted("Box.new(params.fetch(:box, {}).permit(:colour))"), acted("Box.new(params.permit(:colour).merge(depth: 1))"),
     "def make; row = { colour: 1 }; row[:depth] = 2; Box.new(row); end", "def make; row = { colour: 1 }; Box.new(**row, depth: 2); end",
     "class BoxesController; def make = Box.new(row.except(:id)); def row; one = params.permit(:colour); one[:depth] = 1; one; end; end",
     "def make; row = Lid.connection.exec_query(\"select colour from lids\").first; Box.new(row); end",
     "Box.new(big ? { colour: 1 } : {})"].each { |text| assert_nil why(BASE + text), text }

    [*["params.permit(names)", "params.permit(meta: {})", "params.permit(:colour).merge(row)", "row.permit(:colour)"].map { acted("Box.new(#{_1})") }, "Box.new(params.permit(:colour))",
     "def params = row; #{acted("Box.new(params.permit(:colour))")}", "def make(row); Box.new(row); end", "def make; row = { colour: 1 }; row[name] = 2; Box.new(row); end",
     "def make; row = { colour: 1 }; fill(row); Box.new(row); end", "def make; row = { colour: 1 }; row.merge!(other); Box.new(row); end",
     "def make; row = { colour: 1 }; row = other; Box.new(row); end", "def make; row = { colour: 1 }; [1].each { |row| Box.new(row) }; end",
     "def make; row = { colour: 1 }; other = row; other[name] = 1; Box.new(row); end", "class Desk; def make = Box.new(row); def row = other; end",
     "class Desk; def make = Box.new(row); def row; return other if big; { colour: 1 }; end; end",
     "class Desk; def make = Box.new(row); def row = { colour: 1 }; end; class Low < Desk; def row = other; end",
     "def make; row = Lid.connection.exec_query(\"select * from lids\").first; Box.new(row); end",
     "def make; row = Lid.connection.exec_query(\"select \#{name} from lids\").first; Box.new(row); end", "Box.new(big ? { colour: 1 } : row)"].each do |text|
      assert_equal held, why(BASE + text), text
    end
    assert_equal "a hash may hand it to size= by the name at the text of a query",
                 why("def make; row = Lid.connection.exec_query(\"select 1 as size\").first; Box.new(row); end")
  end

  def test_a_builder_called_through_send
    base = "class Desk; has_one :box; def make(row) = %s(%s, row); end"
    %w[send public_send __send__].each do |dispatch|
      rows = [[1, dispatch, nil, "::Desk", "::String", "::Hash[untyped, untyped]"]]
      [":build_box", "'create_box!'", "'build_' + 'box'", "name", ":create_box", "'create_' + 'box!'", "'build_box'", "prefix + suffix"].each do |name|
        refute_nil why(format(base, dispatch, name), rows: rows), name
      end
      assert_nil why(format(base, dispatch, ":other"), rows: rows)
      assert_nil why(format(base.sub(":box", ":lid"), dispatch, "name"), rows: rows)
    end
  end

  # `build_box` makes a record of the class that the association names, not of
  # the class of what it is called on, which is all that the checker says.
  def test_a_record_that_an_association_makes
    base = "class ApplicationRecord < ActiveRecord::Base; end; class Box < ApplicationRecord; end; class Desk < ApplicationRecord; %s; def make(row) = %s(row); end"
    row = ->(name) { [[1, name, nil, "::Desk", "::Hash[untyped, untyped]"]] }
    held = ["has_one :box", "belongs_to :box, optional: true", "has_one \"box\"", "belongs_to :box, class_name: \"Shop::Box\"", "with_options(optional: true) { |it| it.belongs_to :box }", "with_options(optional: true) { belongs_to :box }", "has_one :box, class_name: \"Lid\"; Desk.has_one(NAME, class_name: \"Box\")",
            "belongs_to :box, **OPTIONS", "has_one(*NAMES)", "has_one :box, class_name: NAME", "belongs_to :box, class_name: \"ApplicationRecord\""]
    held.each do |line|
      %w[build_box create_box create_box!].each { |name| refute_nil why(format(base, line, name), rows: row.(name)), "#{line} #{name}" }
    end
    assert_nil why(format(base, "has_one :box, class_name: \"Lid\"", "build_box"), rows: row.("build_box"))
    assert_nil why(format(base, "has_one :lid", "build_lid"), rows: row.("build_lid"))
    ["has_one :lid, class_name: \"Box\"", "with_options(class_name: \"Box\") { has_one :lid }", "has_one :lid; has_one NAME, class_name: \"Box\""].each do |line|
      refute_nil why(format(base, line, "build_lid"), rows: row.("build_lid")), line
    end
  end

  def test_a_class_opened_under_a_second_name_can_fill_the_original_record
    ["Lid = Box", "Lid = ::Box", "::Lid = Box", "Lid ||= Box"].product(["new(row)", "new(**row)", "self.new(row)", "create(row)", "create!(row)"]).each do |source, call|
      name = call.delete_prefix("self.").split("(").first
      on = call.start_with?("self.") ? "self" : nil
      rows = [[1, name, on, "singleton(::Lid)", "::Hash[untyped, untyped]"]]
      text = "class Box < ApplicationRecord; end; #{source}; class Lid; def self.make(row) = #{call}; end"
      refute_nil why(text, rows: rows), text
      assert_nil why("class ApplicationRecord < ActiveRecord::Base; end; #{text}", rows: rows, family: ["Chest"]), text
      assert_nil why(text.sub(source, "class Lid < ApplicationRecord; end"), rows: rows), text
    end
  end

  # A call on self in a method of a class makes or fills an object of that
  # class or of one below it, also where the checker does not know the call.
  def test_a_call_on_self_fills_the_class_around_it
    base = "class Desk; end; class ApplicationRecord < ActiveRecord::Base; end; class Box < ApplicationRecord; end; "
    ["class Desk; def self.build(all) = all.map { |row| new(**row) }; end", "class Desk; class << self; def make(row) = self.new(row); end; end",
     "class Shop; class Desk; def self.make(row) = new(row); end; end", "class Lid < ApplicationRecord; def fill(row) = update(row); end"].each do |text|
      assert_nil why(base + text), text
    end
    ["class Box; def self.make(row) = new(row); end", "class ApplicationRecord; def self.make(row) = new(row); end", "class Desk; def Box.make(row) = new(row); end",
     "class Desk; def self.make(row) = Box.instance_eval { new(row) }; end", "class Desk; def self.make(row) = Box.then_on { new(row) }; end", "class Desk; class << Box; def make(row) = new(row); end; end",
     "module Makes; def make(row) = new(row); end", "Class.new(Box) { def self.make(row) = new(row) }", "class Desk; Class.new(Box) { def self.make(row) = new(row) }; end", "def make(row) = new(row)",
     "class Object; def make(row) = new(row); end", "class Desk; RUN = ->(row) { new(row) }; end", "class Desk; def self.make(row) = new(row); Box.go { def self.make(row) = new(row) }; end",
     "class Desk; class << self; delegate :new, to: :Box; def make(row) = new(row); end; end", "class Desk; extend Gem::Makes; def self.make(row) = new(row); end",
     "Lid ||= Box; class Lid; def self.make(row) = new(row); end", "Lid, Two = Box, 1; class Lid; def self.make(row) = new(row); end",
     "module Shop; end; Shop::Lid ||= Box; class Shop::Lid; def self.make(row) = new(row); end", "module Shop; end; Shop::Lid, Two = Box, 1; class Shop::Lid; def self.make(row) = new(row); end",
     "class Desk; def self.make(row) = [new(row), Box.new(row)]; end"].each do |text|
      assert_equal HELD, why(base + text), text
    end
    ["build_box(row)", "create_box!(row)", "self.box_attributes = row"].each do |call|
      refute_nil why(base + "class Desk < ApplicationRecord; has_one :box; def make(row) = #{call}; end"), call
    end
    below = "class Low < ApplicationRecord; def self.make(row) = new(row); end; class Box < Low; end"
    assert_equal HELD, why("class ApplicationRecord < ActiveRecord::Base; end; #{below}")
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

  # Active Record joins the parts of a date under the name in front of them.
  def test_a_part_of_an_attribute_spells_the_attribute
    ["Box.new(\"size(1i)\" => \"1\")", acted("Box.new(params.permit(\"size(1i)\"))"), "def make; row = {}; row[\"size(1i)\"] = 1; Box.new(row); end"].each do |text|
      assert_equal "a hash may hand it to size= by the name at a.rb:1", why(BASE + text), text
    end
  end

  HELD = "the call of new at a.rb:1 may hand it a hash whose keys no text spells"

  # A call that takes the hash may add a key to it, but for Active Record's own.
  def test_a_hash_handed_to_a_method_that_is_not_active_records_may_gain_a_key
    twice = ->(call) { "def make(name); row = { colour: 1 }; #{call}; Box.new(row); end" }
    assert_nil why(BASE + twice.("Lid.create!(row)"))
    assert_nil why("#{BASE}class LidsController; def create; end; end; #{twice.("Lid.create!(row)")}")
    ["Filler.new(row)", "create_row(row, name)", "Way.where(row)", "shelf.create_row(row)", "lid.update(row)", "Lid.where(row)"].each do |call|
      assert_match(/whose keys no text spells\z/, why(BASE + twice.(call)), call)
    end
    ["class Lid < ApplicationRecord; def initialize(row) = super(row.merge!(more)); end", "class ApplicationRecord < ActiveRecord::Base; def assign_attributes(row) = row[key] = 1; end",
     "module Fills; def assign_attributes(row) = row[key] = 1; end", "class Lid < ApplicationRecord; def self.create!(row) = row[key] = 1; end",
     "class Lid < ApplicationRecord; define_method(name) { |row| row[key] = 1 }; end", "class Lid < Struct; end"].each do |own|
      assert_match(/whose keys no text spells\z/, why("#{BASE}#{own}; #{twice.("Lid.create!(row)")}"), own)
    end
    ["binding.local_variable_get(:row)[name] = 1", "go { 1 }; end; def go(&block) = block.binding.local_variable_get(:row)[name] = 1; def other"].each do |call|
      assert_equal HELD, why(BASE + "def make(name); row = { colour: 1 }; #{call}; Box.new(row); end"), call
    end
  end

  # A name with no receiver runs the def of the class around it, and where
  # that has none, one that no text shows.
  def test_a_bare_name_is_the_method_of_the_class_around_it
    assert_nil why("class Desk < Gem::Base; def make = Box.new(row); def row = { colour: 1 }; end")
    ["class Lid; def attributes = { colour: 1 }; end; class Desk < ApplicationRecord; def make = Box.new(attributes); end",
     "class Lid; def to_h = { colour: 1 }; end; class Desk < Hash; def make = Box.new(to_h); end",
     "class Lid; def session = { colour: 1 }; end; class Desk < Gem::Base; def make = Box.new(session.merge(depth: 1)); end",
     "class Desk; def self.make = Box.new(row); def row = { colour: 1 }; end", "module Rows; def row = { colour: 1 }; end; class Desk; include Rows; def make = Box.new(row); end"].each do |text|
      assert_equal HELD, why(text), text
    end
  end

  def test_only_the_evaluator_of_a_factory_gives_its_transient_values
    given = "transient { opts { { colour: 1 } } }"
    assert_nil why("FactoryBot.define { factory(:lid) { #{given}; after(:build) { |lid, all| Box.new(all.opts) } } }")
    ["FactoryBot.define { factory(:lid) { #{given} } }; def make(desk) = Box.new(desk.opts)", "FactoryBot.define { factory(:lid) { #{given}; after(:build) { |lid, all| Box.new(lid.opts) } } }",
     "FactoryBot.define { factory(:lid) { after(:build) { |lid, all| Box.new(all.opts) } }; factory(:cap) { #{given} } }",
     "FactoryBot.define { factory(:lid) { #{given}; after(:build) { |lid, all| Box.new(all.opts) } } }; def make(row) = build(:lid, opts: row)",
     "FactoryBot.define { factory(:lid) { #{given}; after(:build) { |lid, all| Box.new(all.opts) } } }; def make(row); more = {}; more[:opts] = row; build(:lid, **more); end",
     "FactoryBot.define { factory(:lid) { #{given}; after(:build) { |lid, all| all = lid; Box.new(all.opts) } } }"].each { |text| assert_equal HELD, why(text), text }
  end

  def test_the_columns_of_a_row_stand_in_a_list_of_the_query
    row = ->(text) { "#{BASE}def make; row = Lid.connection.exec_query(\"#{text}\").first; Box.new(row); end" }
    assert_nil why(row.("update lids set depth = 1 returning colour"))
    ["pragma table_info(lids)", "table lids", "colour", "with one as (table lids) table one", "update lids set depth = 1 returning *"].each { |text| assert_equal HELD, why(row.(text)), text }
    assert_equal "a hash may hand it to size= by the name at the text of a query", why(row.("SELECT 1 AS SIZE"))
  end

  # A hash given to a class that nests or hands on reaches other records too.
  def test_a_class_that_hands_its_hash_on_fills_other_records
    lid = "class Lid < ApplicationRecord; end; "
    base = "class ApplicationRecord < ActiveRecord::Base; end; "
    assert_nil why("#{base}#{lid}Lid.new(row)")
    assert_nil why("#{base}class Lid < ApplicationRecord; delegate :colour, to: :cap; end; Lid.new(row)")
    assert_nil why("class Lid < Struct.new(:colour); end; Lid.new(row)")
    assert_nil why("Cap = Struct.new(:depth) { def deep = depth }; Cap.new(row)")
    ["class Lid < ApplicationRecord; send(:accepts_nested_attributes_for, :box); end", "#{lid}class Desk; Lid.accepts_nested_attributes_for(:box); end",
     "#{lid}class Desk; [Lid].each { |one| one.accepts_nested_attributes_for(:box) }; end", "class Lid; class << self; delegate :new, to: :Box; end; end",
     "class Lid; extend Forwardable; singleton_class.def_delegators :Box, :new; end", "class Lid; def self.method_missing(name, *all) = Box.go(name, *all); end",
     "class Lid; delegate_missing_to :box; end", "class Lid < SimpleDelegator; end", "class Lid < Gem::Base; end", "class Lid; extend Gem::Forwards; end",
     "module Lid; def self.method_missing(name, *all) = Box.go(name, *all); end"].each { |text| assert_equal HELD, why("#{base}#{text}; Lid.new(row)"), text }
    # The checker's own word for the receiver says no more than the constant.
    rows = [[1, "new", "const", "singleton(::Lid)", "untyped"]]
    assert_equal HELD, why("class Lid; class << self; delegate :new, to: :Box; end; end; Lid.new(row)", rows:)
  end

  # The methods that fill a record also run by a `super`, by a send, and by a
  # name that is handed on, with no call of theirs in the text.
  def test_a_call_under_another_name_fills_a_record
    box = ->(body) { "class Box < ApplicationRecord; attr_accessor :size; #{body}; end" }
    ["def initialize(text) = super(parse(text))", "def self.build(text) = super(parse(text))", "def initialize(row); row[text] = 1; super; end", "def initialize(row); row = other; super(row); end",
     "def go(row) = public_send(:assign_attributes, row)", "def go(row) = public_send(name, row)", "def go = send(:update_attribute, name, 1)",
     "def go(row); self.attributes, rest = row, 1; end", "def go(row) = [row].map(&method(:new))", "def go(row) = [row].map(&method(name))",
     "def go(row) = [row].reduce(self, :update)", "def go(row) = to_enum(:create, row)", "alias make update", "alias_method :make, :update", "def go(row) = [row].each_with_index(&:update)",
     "def go(one) = update_attribute([one].join, 1)", "def go(row) = lid.boxes_attributes = row", "def go(row) = Lid.new(boxes_attributes: [row])",
     "def go(row) = Lid.new(\"boxes_attributes\" => { \"0\" => row })", "def go(row) = Lid.new(name => 1)"].each do |body|
      refute_nil why("class Lid < ApplicationRecord; accepts_nested_attributes_for :boxes; end; #{box.(body)}", rows: [[1, "new", "const", "singleton(::Lid)"]]), body
    end
    ["def initialize(row) = super", "def initialize(row = {}) = super(row)", "def initialize(*all, **row); super(*all, **row); @lid = 1; end", "def initialize(...) = super(...)",
     "def initialize(row) = super(colour: row)", "def go(row) = public_send(:lid, row)", "def go = public_send(:update, colour: 1)", "def go = lids.map(&:build)", "def show = super", "def go(row) = request.method"].each do |body|
      assert_nil why(box.(body)), body
    end
  end

  def test_a_key_joined_from_parts_opens_the_writers_that_it_may_spell
    held = /may hand it a hash whose keys no text spells/
    text = "class Box < ApplicationRecord; def self.go(kind) = where(\"\#{kind}_id\": nil).new; end"
    assert_nil why(text)
    assert_match held, why(text, writer: "lid_id=").to_s
    ["\"\#{kind}\": 1", "\"\#{kind}ze\": 1", "\"\#{kind}_attributes\": row", "\"\#{kind}_id\": 1, kind => 2", "\"\#{kind}_id\": 1, **row", "\"si\#{kind}\" => 1"].each do |keys|
      assert_match held, why("class Box < ApplicationRecord; def self.go(kind, row) = new(#{keys}); end").to_s, keys
    end
  end

  # Object#with writes to an object of any class, and a mock has a `with` of its own.
  def test_a_with_whose_keys_no_text_spells_opens_every_writer
    ["box.with(**row) { 1 }", "box.with(name => 1) { 1 }", "box.public_send(:with, **row)", "box.send(name, **row)", "def go(...) = box.with(...)"].each do |text|
      assert_match(/may hand it to size= by a key that no text spells/, why(text, above: ["Object"]).to_s, text)
    end
    ["box.with(**{ size: 1 }) { 1 }", "box.with(\"size\" => 1)", "box.public_send(:with, size: 1)"].each do |text|
      assert_equal "a hash may hand it to size= by the name at a.rb:1", why(text, above: ["Object"]), text
    end
    ["box.with(colour: 1) { 1 }", "expect(box).to receive(:go).with(**row)", "box.expects(:go).with(**row)"].each { |text| assert_nil why(text, above: ["Object"]), text }
  end

  # Ruby cannot load a script of a shell, whose `set` is a word of the shell's.
  def test_a_set_in_a_script_of_a_shell_is_no_call
    held = "the call of set at a.rb:3 may hand it a hash whose keys no text spells"
    assert_nil why("#!/bin/bash\ntrap 'exit 1' EXIT\nset -e\n")
    assert_equal held, why("#!/usr/bin/env ruby\ntrap 'exit 1' EXIT\nset -e\n")
    assert_equal held, why("#!/bin/bash\n\nset row\n")
  end

  # A macro of a library may give the attribute a value by the name.
  def test_only_the_callbacks_of_rails_name_an_attribute_and_write_none
    assert_nil why("class Box; before_save :size; validates_presence_of :size; after_create_commit :size; end")
    ["before_fill :size", "validates_fit :size", "after_filled :size"].each { |call| assert_equal "a hash may hand it to size= by the name at a.rb:1", why("class Box; #{call}; end"), call }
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
