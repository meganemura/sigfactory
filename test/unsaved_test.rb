# frozen_string_literal: true

require "test_helper"
require "sigfactory/unsaved"

# The walk of the code that can run before a record's row is written, on a
# made-up parcel model and a concern: a callback method, a callback block,
# a condition, a method reached through two calls, a method in the
# concern, a writer, and a method that nothing reaches. Then the reached
# code around a line, and the lines that can take a note about self.
class UnsavedTest < Minitest::Test
  def test_only_unconditional_filters_keep_their_closing_column
    require "sigfactory/reflect"
    root = File.realpath(__dir__)
    callback = Struct.new(:kind, :filter)
    model = Struct.new(:__callbacks)
    handler = -> { normalize_code }
    predicate = -> { code }
    [["if", :code?], ["unless", :blank_code?], ["if", predicate]].each do |side, guard|
      conditional = callback.new(:before, handler)
      conditional.instance_variable_set("@#{side}", [guard])
      plain = callback.new(:before, handler)
      rows = Sigfactory::Reflect.callbacks(model.new({ save: [conditional, plain] }), root)
      assert_equal 3, rows.size
      refute rows.first.key?(:end_column)
      refute rows.fetch(1).key?(:end_column)
      assert_operator rows.last.fetch(:end_column), :>, 0
    end
  end

  def test_a_condition_can_make_the_second_body_safe
    path = "fruit.rb"
    { "code" => "if", "code.present?" => "if", "code.nil?" => "unless" }.each do |test, side|
      text = <<~RUBY
        class Fruit
          before_save(#{side}: -> { #{test} }) { normalize_code }
          def normalize_code
            code.upcase
          end
        end
      RUBY
      line = text.lines.fetch(1).chomp
      row = callback("save", path:, line: 2).with(end_column: line.bytesize)
      guard = row.with(condition: side, end_column: line.index("}") + 1)
      data = Facts::Unsaved.new(callbacks: [row, guard], defined: { "normalize_code" => place(path, 3) })
      files = { path => text }
      notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
      assert_empty notes
    end
  end

  def test_a_class_method_can_hide_the_instance_method_at_the_same_location
    path = "fruit.rb"
    text = <<~RUBY
      class Fruit
        CHECK = proc { pick }; before_save { relay }
        def self.relay = 1; def relay = instance_exec(&CHECK)
        def pick
          1
        end
      end
    RUBY
    row = callback("save", path:, line: 2).with(end_column: text.lines.fetch(1).chomp.bytesize)
    methods = { "relay" => place(path, 3), "pick" => place(path, 4) }
    data = Facts::Unsaved.new(callbacks: [row], defined: methods)
    files = { path => text }
    notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
    assert_equal [4], notes.map(&:line)
  end

  def test_an_unresolved_send_can_run_the_first_proc_through_method_missing
    path = "fruit.rb"
    text = <<~RUBY
      class Fruit
        CHECK = proc { pick }; before_save { relay }
        def relay = run_check
        def method_missing(name, ...) = name == :run_check ? instance_exec(&CHECK) : super
        def pick
          1
        end
      end
    RUBY
    row = callback("save", path:, line: 2).with(end_column: text.lines.fetch(1).chomp.bytesize)
    methods = { "relay" => place(path, 3), "method_missing" => place(path, 4), "pick" => place(path, 5) }
    data = Facts::Unsaved.new(callbacks: [row], defined: methods)
    files = { path => text }
    notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
    assert_equal [5], notes.map(&:line)
  end

  def test_a_helper_can_run_a_proc_from_a_constant
    path = "fruit.rb"
    text = <<~RUBY
      class Fruit
        CHECK = proc { pick }; before_save { relay }
        def relay = run_check
        def run_check = instance_exec(&CHECK)
        def pick
          1
        end
      end
    RUBY
    row = callback("save", path:, line: 2).with(end_column: text.lines.fetch(1).chomp.bytesize)
    methods = { "relay" => place(path, 3), "run_check" => place(path, 4), "pick" => place(path, 5) }
    data = Facts::Unsaved.new(callbacks: [row], defined: methods)
    files = { path => text }
    notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
    assert_equal [5], notes.map(&:line)

    %w[itself.run_check self.itself.run_check record.run_check record&.run_check].each do |send_text|
      changed = text.sub("relay = run_check", "relay = #{send_text}").sub(/^end$/, "  def record = self\nend")
      indirect = data.with(defined: methods.merge("record" => place(path, 8)))
      files = { path => changed }
      notes, = Unsaved.notes(files, Unsaved.reached(files, [model(indirect).with(name: "Fruit")]))
      assert_equal [5], notes.map(&:line)
    end
  end

  def test_a_method_installed_by_the_first_block_can_run_that_block
    path = "fruit.rb"
    text = <<~RUBY
      class Fruit
        define_method(:guard) { pick }; before_save { guard }
        def pick
          1
        end
      end
    RUBY
    row = callback("save", path:, line: 2).with(end_column: text.lines.fetch(1).chomp.bytesize)
    data = Facts::Unsaved.new(callbacks: [row], defined: { "guard" => place(path, 2), "pick" => place(path, 3) })
    files = { path => text }
    notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
    assert_equal [3], notes.map(&:line)
    indirect = text.sub("before_save { guard }", "before_save { relay }").sub(/^end$/, "  def relay = guard\nend")
    relay = row.with(end_column: indirect.lines.fetch(1).chomp.bytesize)
    data = data.with(callbacks: [relay], defined: data.defined.merge("relay" => place(path, 6)))
    files = { path => indirect }
    notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
    assert_equal [3], notes.map(&:line)
  end

  def test_forwarding_a_sibling_keeps_the_call_it_makes
    path = "fruit.rb"
    ["instance_exec(&guard)", "instance_eval(&guard)", "guard.call", "|x = instance_exec(&guard)| second"].each do |call|
      text = <<~RUBY
        class Fruit
          def pick
            1
          end
          def handler
            guard = proc { pick }; proc { #{call} }
          end
        end
      RUBY
      row = callback("save", path:, line: 6).with(end_column: text.lines.fetch(5).chomp.bytesize)
      data = Facts::Unsaved.new(callbacks: [row], defined: { "pick" => place(path, 2) })
      files = { path => text }
      notes, = Unsaved.notes(files, Unsaved.reached(files, [model(data).with(name: "Fruit")]))
      assert_equal [2], notes.map(&:line)
    end
  end

  def test_the_callback_reaches_only_the_selected_body_on_a_shared_line
    require "sigfactory/reflect"
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      path = "fruit.rb"
      file = File.join(root, path)
      ["-> { first }, -> { second }", "proc { first }, proc { second }"].each do |pair|
        text = <<~RUBY
          class Fruit
            def handlers = ["梨", #{pair}]
            def first
              1
            end
            def second
              2
            end
          end
        RUBY
        File.write(file, text)
        scope = Module.new
        scope.module_eval(text, file, 1)
        scope::Fruit.new.handlers.drop(1).each_with_index do |handler, index|
          row = Sigfactory::Reflect.callback(:save, :before, handler, root, nil)
          callback = Facts::Reader.new(JSON.parse(JSON.generate(row)), "callback").callback
          data = Facts::Unsaved.new(callbacks: [callback], defined: { "first" => place(path, 3), "second" => place(path, 6) })
          fruit = model(data).with(name: "Fruit")
          files = { path => text }
          notes, = Unsaved.notes(files, Unsaved.reached(files, [fruit]))
          assert_equal index + 1, handler.call
          assert_equal [index.zero? ? 3 : 6], notes.map(&:line)
        end
      end
    end
  end

  PARCEL = <<~RUBY
    class Parcel < ApplicationRecord
      include Stamped

      validate :weight_known, if: :weighed?
      before_save { tidy_label }

      def weighed? = weight.present?

      def label=(value)
        self.title = shout(value)
      end

      def summary = label.upcase

      private

      def weight_known
        errors.add(:weight, "unknown") unless stamp_text.include?(label)
      end

      def tidy_label = shout(label)

      def shout(text)
        text.upcase
      end
    end
  RUBY

  STAMPED = <<~RUBY
    module Stamped
      def stamp_text = "stamp \#{id}"
    end
  RUBY

  FILES = { "app/models/parcel.rb" => PARCEL, "app/models/concerns/stamped.rb" => STAMPED }.freeze

  Facts = Sigfactory::Facts
  Unsaved = Sigfactory::Unsaved

  def place(path, line) = Facts::Place.new(path:, line:)

  def callback(chain, method: nil, path: nil, line: nil, condition: nil) = Facts::Callback.new(chain:, kind: "before", condition:, method:, path:, line:)

  # As Reflect writes them: the gem's callback has no place in the app's
  # code.
  def unsaved(defined = {})
    Facts::Unsaved.new(
      callbacks: [
        callback("validate", method: "validate_associated_records_for_stamps"),
        callback("validate", method: "weight_known"),
        callback("validate", method: "weighed?", condition: "if"),
        callback("save", path: "app/models/parcel.rb", line: 5)
      ],
      defined: {
        "weighed?" => place("app/models/parcel.rb", 7),
        "label=" => place("app/models/parcel.rb", 9),
        "summary" => place("app/models/parcel.rb", 13),
        "weight_known" => place("app/models/parcel.rb", 17),
        "tidy_label" => place("app/models/parcel.rb", 21),
        "shout" => place("app/models/parcel.rb", 23),
        "stamp_text" => place("app/models/concerns/stamped.rb", 2)
      }.merge(defined)
    )
  end

  def model(unsaved = self.unsaved) = Shop.facts.models.fetch(0).with(name: "Parcel", unsaved:)

  def reached = Unsaved.reached(FILES, [model])

  def test_it_reaches_each_kind_of_root_and_what_they_call_on_self
    assert_equal [
      ["app/models/parcel.rb", 17, 19, "validate > weight_known"],
      ["app/models/parcel.rb", 7, 7, "validate if: > weighed?"],
      ["app/models/parcel.rb", 5, 5, "before_save block"],
      ["app/models/parcel.rb", 9, 11, "writer label="],
      ["app/models/concerns/stamped.rb", 2, 2, "validate > weight_known > stamp_text"],
      ["app/models/parcel.rb", 21, 21, "before_save block > tidy_label"],
      ["app/models/parcel.rb", 23, 25, "writer label= > shout"]
    ], reached.map { [_1.path, _1.first, _1.last, _1.through] }
    assert(reached.all? { _1.owner == "Parcel" })
  end

  def test_a_method_nothing_reaches_is_left_out
    refute(reached.any? { _1.first == 13 })
  end

  # What the walk leaves is what a check takes to run on a saved record:
  # each such method is a root of its own, named by the method.
  def test_a_method_nothing_reaches_is_taken_to_run_on_a_saved_record
    taken = Unsaved.taken(FILES, [model], reached)
    assert_equal [["Parcel", "app/models/parcel.rb", 13, 13, :method, "summary", "summary"]],
                 taken.map { [_1.owner, _1.path, _1.first, _1.last, _1.root.kind, _1.root.name, _1.through] }
    assert_equal %w[weighed? label= summary weight_known tidy_label shout stamp_text], Unsaved.taken(FILES, [model], []).map { _1.root.name }
    moved = model(unsaved("summary" => place("app/models/parcel.rb", 3)))
    assert_empty Unsaved.taken(FILES, [moved], reached)
  end

  def test_a_root_whose_def_is_not_in_the_text_is_left_out
    moved = model(unsaved("weight_known" => place("app/models/parcel.rb", 3)))
    refute(Unsaved.reached(FILES, [moved]).any? { _1.through.include?("weight_known") })
  end

  def test_a_line_takes_the_names_of_the_narrowest_reached_code_around_it
    assert_equal "writer label= > shout", Unsaved.through("app/models/parcel.rb", 24, reached)
    assert_nil Unsaved.through("app/models/parcel.rb", 13, reached)
    assert_equal "validate > weight_known > stamp_text", Unsaved.through("app/models/concerns/stamped.rb", 2, reached)
  end

  def test_a_reached_def_or_block_in_the_models_own_class_takes_a_note_on_its_opening_line
    notes, left = Unsaved.notes(FILES, reached)
    assert_equal [
      ["::Parcel", "app/models/parcel.rb", 17, "validate > weight_known"],
      ["::Parcel", "app/models/parcel.rb", 9, "writer label="],
      ["::Parcel", "app/models/parcel.rb", 23, "writer label= > shout"]
    ], notes.map { [_1.owner, _1.path, _1.line, _1.through] }
    one_line = "the line its parameters end on holds more, or it has no line of its own"
    assert_equal [
      ["app/models/parcel.rb", 7, one_line], ["app/models/parcel.rb", 5, one_line],
      ["app/models/concerns/stamped.rb", 2, "it is written in a module, a singleton class, or another def"],
      ["app/models/parcel.rb", 21, one_line]
    ], left.map { [_1.reached.path, _1.reached.first, _1.reason] }
  end

  LEDGER = <<~RUBY
    class Record
      def settle
        total
      end
    end

    module Post
      class Ledger < Record
        validate do
          check
        end

        before_save do |ledger| # keeps the total
          total
        end

        validate -> do
          check
        end

        def check(strict = true,
                  deep: false)
          total
        end

        class << self
          def open
            new
          end
        end
      end
    end
  RUBY

  # A reached row from the text of its names: a root that is a block, or
  # one with a name alone, and the methods after it.
  def at(owner, first, last, through)
    root, *names = through.split(" > ")
    kind = root.to_s.end_with?(" block") ? :block : :initialize
    Unsaved::Reached.new(owner:, path: "app/models/ledger.rb", first:, last:, names:,
                         root: Unsaved::Root.new(kind:, name: root.to_s.delete_suffix(" block"), condition: nil))
  end

  def test_the_note_goes_where_the_parameters_end_and_only_where_self_is_the_model
    rows = [at("Post::Ledger", 9, 11, "validate block"), at("Post::Ledger", 13, 15, "before_save block"),
            at("Post::Ledger", 17, 19, "validate block"), at("Post::Ledger", 21, 24, "validate block > check"),
            at("Post::Ledger", 2, 4, "before_save block > settle"), at("Post::Ledger", 27, 29, "open"), at("Post::Ledger", 40, 41, "gone")]
    notes, left = Unsaved.notes({ "app/models/ledger.rb" => LEDGER }, rows)
    assert_equal [["::Post::Ledger", 9], ["::Post::Ledger", 17], ["::Post::Ledger", 22]], notes.map { [_1.owner, _1.line] }
    assert_equal({
      13 => "the line its parameters end on holds more, or it has no line of its own",
      2 => "it is written in ::Record, where self is more than this model",
      27 => "it is written in a module, a singleton class, or another def",
      40 => "no def and no block spans these lines"
    }, left.to_h { [_1.reached.first, _1.reason] })
  end

  def test_code_that_two_models_reach_takes_one_note_where_one_of_them_is_its_class
    rows = [at("Post::Ledger", 2, 4, "before_save block > settle"), at("Record", 2, 4, "validate > settle")]
    notes, left = Unsaved.notes({ "app/models/ledger.rb" => LEDGER }, rows)
    assert_equal [["::Record", "app/models/ledger.rb", 2, "validate > settle"]], notes.map { [_1.owner, _1.path, _1.line, _1.through] }
    assert_equal ["Record"], notes.map { _1.reached.owner }
    assert_empty left
  end

  # The shop's line item: a callback block, a callback method, and a
  # private writer, as the facts name them.
  def test_the_shops_line_item_reaches_its_block_its_method_and_its_writer
    item = Shop.facts.models.find { _1.name == "LineItem" } or flunk
    path = "app/models/line_item.rb"
    rows = Unsaved.reached({ path => File.read(File.join(Shop::DIR, path)) }, [item])
    assert_equal [[14, "before_validation block"], [23, "before_save > upcase_sku"], [19, "writer quantity_text="]],
                 rows.map { [_1.first, _1.through] }
  end
end
