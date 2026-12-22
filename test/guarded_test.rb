# frozen_string_literal: true

require "test_helper"
require "sigfactory/guarded"

# Which defs of a made-up parcels controller and a courier class read an
# instance variable only where a guard shows it holds a value: an action
# that a before_action guards, the callback itself after its guard, a
# private method called only after a guard, and the cases that keep nil.
class GuardedTest < Minitest::Test
  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel, only: [:show, :edit]

      def show
        @title = @parcel.label
        respond_to do |format|
          format.html { @parcel.weight }
        end
      end

      def edit
        reset_parcel
        @parcel.label
      end

      def index
        @parcel.label
      end

      private

      def find_parcel
        @parcel = Parcel.find_by(code: params[:code])

        if @parcel.nil?
          render :not_found
          return false
        end

        redirect_to(code: @parcel.code) if params[:code] != @parcel.code
      end

      def reset_parcel
        @parcel = nil
      end
    end
  RUBY

  COURIER = <<~RUBY
    class Courier
      def leave
        FileUtils.rm_rf(@folder) if @folder
      end

      def size
        return 0 unless @folder

        measure
      end

      def early
        @folder.size
        return unless @folder
      end

      def tested
        @folder.nil? || @folder&.empty?
      end

      private

      def measure
        @folder.size
      end
    end
  RUBY

  PARCELS_CONTROLLER = Sigfactory::Facts::Controller.new(
    name: "::ParcelsController",
    actions: %w[show edit index],
    callbacks: [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: %w[show edit], except: [], conditional: false)],
    defined: { "show" => Sigfactory::Facts::Place.new(path: "parcels.rb", line: 4), "edit" => Sigfactory::Facts::Place.new(path: "parcels.rb", line: 11),
               "index" => Sigfactory::Facts::Place.new(path: "parcels.rb", line: 16) }
  )

  FILES = { "parcels.rb" => PARCELS, "courier.rb" => COURIER }.freeze

  VARIABLES = [["::ParcelsController", "@parcel", "::Parcel | nil"], ["::Courier", "@folder", "::String | nil"]].freeze

  def notes(controllers = [PARCELS_CONTROLLER], **options)
    Sigfactory::Guarded.notes(FILES, controllers, VARIABLES, **options).map { [_1.path, _1.line, _1.name, _1.type] }
  end

  def test_a_chain_does_not_guard_the_skipped_path_or_a_later_read
    body = "if @box && !@box.empty? && @box.ready?\n      @box.size\n    end"
    [body, "#{body}\n    @box.size", "return unless @box\n    if (@box = find_box)\n      return\n    end\n    @box.size",
     "if !@box\n      render :empty and return\n    end\n    @box.size",
     "if enabled?\n      return unless @box\n    end\n    @box.size if enabled?"].each_with_index do |code, index|
      text = "class Shelf\n  def pack\n    #{code}\n  end\nend\n"
      notes = Sigfactory::Guarded.notes({ "shop.rb" => text }, [], [["::Shelf", "@box", "::Box | nil"]])
      assert_equal index.zero?, notes.any?, text
    end
  end

  # A call that always gives a true value makes `and return` always return.
  # A block may break out of the call with nil, a method of the texts may be
  # defined again in a subclass, and `or return` never returns.
  def test_a_call_that_is_always_true_ends_the_path_with_and_return
    noted = ->(line, rest = "", name: "render", others: {}) {
      text = "class Shelf\n  def pack\n    if !@box\n      #{line}\n    end\n    @box.size\n  end\nend\n#{rest}"
      Sigfactory::Guarded.notes({ "shop.rb" => text }, [], [["::Shelf", "@box", "::Box | nil"]], truths: Set[["shop.rb", 4, 6 + line.index(name), name]], others:).any?
    }
    ["render :empty and return", "render(:empty) && return", "return if render(:empty)", "render :empty and raise", "x = 1; render :empty and return"].each { assert noted.(_1), _1 }
    ["render :empty or return", "render(:empty) { break } and return", "render(:empty, &blk) and return", 
     "self.render(:empty) and return", "!render(:empty) and return"].each { refute noted.(_1), _1 }
    ["OPTIONS = { render: { escape: true } }\n", "OPTIONS = { a: { render: 1 } }.freeze\n", "class Low < Shelf\n  attr_reader :size\n  delegate :a, to: :b\n  def go(k) = send(k)\nend\n"].each { assert noted.("render :empty and return", _1), _1 }
    ["Shelf.class_eval 'def render(*) = nil'\n", "Shelf.class_eval <<~R\n  def render(*) = nil\nR\n", "class Low < Shelf\n  instance_delegate render: :@quiet\nend\n",
     "class Low < Shelf\n  { render: 1 }.each { |k, v| define_method(k) { nil } }\nend\n", "NAMES = { render: 1 }\nclass Low < Shelf\n  NAMES.each_key { |k| define_method(k) { nil } }\nend\n",
     "class Low < Shelf\n  define_method(\"\#{a}der\") { nil }\nend\n", "class Low < Shelf\n  define_method([\"ren\", \"der\"].join) { nil }\nend\n", "define_all(:render => nil)\n",
     "class Low < Shelf\n  attr_reader(*names)\nend\n", "class Low < Shelf\n  send(:define_method, name) { nil }\nend\n", "class Low < Shelf\n  send(how, name) { nil }\nend\n",
     "class Low < Shelf\n  send(*how) { nil }\nend\n", "class Low < Shelf\n  delegate :der, to: :x, prefix: :ren\nend\n", "class Low < Shelf\n  alias :\"ren\#{x}\" quiet\nend\n",
     "class Low < Shelf\n  redefine_method(name) { nil }\nend\n"].each { refute noted.("render :empty and return", _1), _1 }
    refute noted.("label :empty and return", name: "label")
    assert noted.("render :empty and return", others: { "bin/dev" => "if [ -z \"$render\" ]; then\n  exec foreman\nfi\n", "config/a.rb" => "x = 1\n" })
    ["LowController.define_method(name) { nil }\n", "class Low < Shelf\n  def render(*) = nil\nend\n"].each { refute noted.("render :empty and return", others: { "config/a.rb" => _1 }), _1 }
    ["class Low < Shelf\n  def render(*) = nil\nend\n", "class Low < Shelf\n  define_method(:render) { nil }\nend\n",
     "class Low < Shelf\n  def quiet = nil\n  alias render quiet\nend\n"].each { refute noted.("render :empty and return", _1), _1 }
  end

  def test_the_guarded_defs_take_the_type_without_nil
    assert_equal [
      ["courier.rb", 2, "@folder", "::String"],
      ["courier.rb", 23, "@folder", "::String"],
      ["parcels.rb", 4, "@parcel", "::Parcel"],
      ["parcels.rb", 22, "@parcel", "::Parcel"]
    ], notes.sort
  end

  # edit calls a method that writes nil, index has no guarding callback,
  # early reads before its guard, and size and tested only test the
  # variable, so they need no note.
  def test_a_read_that_no_guard_covers_keeps_nil
    lines = notes.map { _1.first(2) }
    [["parcels.rb", 11], ["parcels.rb", 16], ["courier.rb", 6], ["courier.rb", 13], ["courier.rb", 18]].each { refute_includes lines, _1 }
  end

  def test_a_callback_with_a_condition_or_a_block_guards_no_action
    conditional = PARCELS_CONTROLLER.with(callbacks: [PARCELS_CONTROLLER.callbacks.first.with(conditional: true)])
    refute_includes notes([conditional]).map { _1.first(2) }, ["parcels.rb", 4]
    block = PARCELS_CONTROLLER.with(callbacks: [*PARCELS_CONTROLLER.callbacks, Sigfactory::Facts::ActionCallback.new(method: nil, only: nil, except: [], conditional: false)])
    refute_includes notes([block]).map { _1.first(2) }, ["parcels.rb", 4]
  end

# Between a guard and a read, a call that can reach a writer in a way the
# text does not settle ends the guard: a method object, a string run as
# Ruby, binding, a block held elsewhere run with self, and self handed on.
# A method object of a method that writes nothing keeps it.
def test_a_call_that_can_reach_a_writer_by_another_way_ends_the_guard
  tray = "class Tray\n  def go\n    return 0 unless @x\n    %s\n    @x.size\n  end\n\n  private\n\n  def reset = @x = nil\n  def peek = 1\nend\n"
  noted = ->(stmt) { !Sigfactory::Guarded.notes({ "tray.rb" => format(tray, stmt) }, [], [["::Tray", "@x", "::String | nil"]]).empty? }
  ["remove_instance_variable(:@x)", "method(:reset).call", "public_method(:reset).call", "singleton_method(:reset).call", "instance_method(name)",
   "instance_eval('@x = nil')", "eval('@x = nil')", "binding.eval('@x = nil')", "binding.receiver.send(:reset)",
   "instance_exec(&HOOK)", "Helper.new(self).run"].each { refute noted.(_1), _1 }
  ["1", "method(:peek).call", "Helper.new(1).run"].each { assert noted.(_1), _1 }
end

  # An action can also be run by a call on self, which runs no callback
  # before it: by another action, by a subclass through super, by a module's
  # def, by a block of the class body, by a send, or by a file the check
  # leaves out. The variable can be nil there.
  def test_a_call_on_self_that_runs_an_action_with_no_value_takes_its_note_away
    noted = ->(text, others = {}, more = {}) {
      Sigfactory::Guarded.notes({ "parcels.rb" => text, **more }, [PARCELS_CONTROLLER], [["::ParcelsController", "@parcel", "::Parcel | nil"]], others:).map(&:line).include?(4)
    }
    last = ->(body) { PARCELS.sub("  private\n", "  def undo\n    #{body}\n  end\n\n  private\n") }
    assert noted.(PARCELS)
    ["@parcel = nil\n    show", "show", "@parcel = nil\n    send(:show)", "method(:show).call", "public_send(params[:name])", "[1].each { show }"].each { refute noted.(last.(_1)), _1 }
    ["return unless @parcel\n    show", "@parcel&.public_send(params[:name])", "show_all"].each { assert noted.(last.(_1)), _1 }
    refute noted.(PARCELS.sub("  private\n", "  rescue_from(KeyError) { show }\n\n  private\n"))
    refute noted.("#{PARCELS}\nclass ReturnsController < ParcelsController\n  def show\n    @parcel = nil\n    super\n  end\nend\n")
    assert noted.("#{PARCELS}\nclass ReturnsController < ParcelsController\n  def show\n    super if @parcel\n  end\nend\n")
    ["  def undo = show\n", "  def show\n    @parcel = nil\n    super\n  end\n"].each { |body| refute noted.(PARCELS, {}, { "undo.rb" => "module Undo\n#{body}end\n" }), body }
    refute noted.(PARCELS, { "config/initializers/undo.rb" => "class ParcelsController\n  def undo = show\nend\n" })
    assert noted.(PARCELS, { "test/undo_test.rb" => "def undo = show\n" })
    # A class method calls on its class, but a block in it may run on any object.
    ["class Undo\n  def self.go = show\nend\n", "Undo = Data.define(:a) do\n  def self.go = show(1)\nend\n"].each { assert noted.(PARCELS, { "script/undo" => _1, "script/undo.rb" => _1 }), _1 }
    ["class Undo\n  def self.go(on) = on.instance_exec { show }\nend\n", "class Undo\n  def self.go(on) = on.send(:show)\nend\n", "on.instance_exec do\n  def self.go = show\nend\n"].each do |text|
      refute noted.(PARCELS, { "script/undo.rb" => text }), text
    end
  end

  # The facts give the app's around callbacks apart from the before ones. One
  # that can write the variable before its yield hands the action any value.
  def test_an_around_callback_that_can_write_the_variable_guards_no_action
    around = ->(name, **rest) { PARCELS_CONTROLLER.with(arounds: [Sigfactory::Facts::ActionCallback.new(method: name, only: nil, except: [], conditional: true, **rest)]) }
    noted = ->(body, controller = around.("wrap"), **more) {
      text = PARCELS.sub("  def reset_parcel", "  def wrap\n    #{body}\n  end\n\n  def reset_parcel")
      Sigfactory::Guarded.notes({ "parcels.rb" => text, **more }, [controller], [["::ParcelsController", "@parcel", "::Parcel | nil"]]).map(&:line).include?(4)
    }
    ["@parcel = nil\n    yield", "reset_parcel\n    yield", "remove_instance_variable(:@parcel)\n    yield"].each { refute noted.(_1), _1 }
    ["yield", "@at = 1\n    yield\n    @at = 2"].each { assert noted.(_1), _1 }
    refute noted.("yield", around.(nil))
    refute noted.("yield", around.("timed"))
    refute noted.("yield", around.("timed"), "timed.rb" => "module Timed\n  def timed\n    @parcel = nil\n    yield\n  end\nend\n")
    assert noted.("yield", around.("timed"), "timed.rb" => "module Timed\n  def timed = yield\nend\n")
    skipped = around.("wrap").then { |one| one.with(arounds: [one.arounds.first.with(only: %w[index])]) }
    assert noted.("@parcel = nil\n    yield", skipped)
  end

  # What a yield runs can write the variable, but where every write in the
  # app gives it a value typed without nil, it still holds one after.
  def test_a_yield_keeps_the_guard_of_a_variable_nothing_gives_nil
    text = "class Reads\n  def track\n    @mark = Mark.new\n    yield\n    @mark.bump\n  end\nend\n"
    written = Set[["reads.rb", 3, "@mark"]]
    noted = ->(more = "", others: {}, also: []) {
      !Sigfactory::Guarded.notes({ "reads.rb" => text, "more.rb" => more }, [], [["::Reads", "@mark", "::Mark | nil"]], written: written | also, others:).empty?
    }
    assert noted.()
    ["class Reads\n  def drop = @mark = nil\nend\n", "module Drop\n  def drop = @mark = nil\nend\n", "class Reads\n  def swap = (@mark, @last = @last, @mark)\nend\n",
     "class Reads\n  def fill = @mark ||= find\nend\n", "class Reads\n  attr_accessor :mark\nend\n", "class Reads\n  attr_writer(*NAMES)\nend\n",
     "reads.remove_instance_variable(:@mark)\n", "reads.instance_variable_set(\"@\#{name}\", nil)\n", "reads.send(:instance_variable_set, :@mark, nil)\n",
     "reads.send(name, :@mark)\n", "reads.send(*args)\n", "reads.method(:remove_instance_variable)\n", "reads.method(name)\n", "Reads.class_eval(code)\n", "ERB.new(text).result(binding)\n"].each { refute noted.(_1), _1 }
    ["class Reads\n  attr_accessor :last\nend\n", "reads.instance_variable_set(:@last, nil)\n", "reads.send(name)\n", "reads.send(:drop, 1)\n", "Reads.class_eval { @last = nil }\n"].each { assert noted.(_1), _1 }
    assert noted.("class Reads\n  def drop = @mark = Mark.new\nend\n", also: [["more.rb", 2, "@mark"]])
    refute noted.(others: { "config/initializers/a.rb" => "class Reads\n  def drop = @mark = nil\nend\n" })
    assert noted.(others: { "bin/dev" => "if [ -z \"$x\" ]; then\nfi\n", "test/a_test.rb" => "@mark = nil\n" })
  end

  def test_a_taken_line_moves_the_note_to_a_statement_of_the_body
    assert_includes notes(taken: { "parcels.rb" => Set[4] }), ["parcels.rb", 5, "@parcel", "::Parcel"]
  end

  def test_a_type_without_nil_needs_no_note
    assert_empty Sigfactory::Guarded.notes(FILES, [PARCELS_CONTROLLER], [["::Courier", "@folder", "::String"], ["::Courier", "@other", "nil"]])
  end

  def test_the_note_is_a_comment_the_checker_reads_for_the_def
    noted = Sigfactory::Implements.held(PARCELS, { 4 => ["@parcel", "::Parcel"] })
    assert_equal "  def show # @type ivar @parcel: ::Parcel\n", noted.lines[3]
    assert_equal PARCELS.lines.size, noted.lines.size
  end

  FETCHER = <<~CODE
    class Fetcher
      def fetch
        return @page if @page

        @page = { title: "" }
        return @page if offline?

        fill
      end

      def fill
        @page[:title] = "x"
        @page
      end

      def again
        @page = load
        fill
      end

      def offline? = false
    end
  CODE

  FETCHER_VARIABLES = [["::Fetcher", "@page", "::Hash[::Symbol, ::String] | nil"]].freeze

  def fetcher(**options)
    Sigfactory::Guarded.notes({ "fetcher.rb" => FETCHER }, [], FETCHER_VARIABLES, **options).map { [_1.path, _1.line, _1.name] }
  end

  def test_a_write_the_checker_typed_without_nil_starts_a_guard_in_its_def
    assert_equal [["fetcher.rb", 2, "@page"]], fetcher(written: Set[["fetcher.rb", 5, "@page"]])
    assert_empty fetcher
  end

  def test_a_public_method_whose_every_call_is_seen_starts_guarded_like_a_private_one
    seen = Set[["::Fetcher", :fill]]
    assert_equal [["fetcher.rb", 2, "@page"]], fetcher(written: Set[["fetcher.rb", 5, "@page"]], seen:)
    # fill starts guarded only once the write in again holds a value too.
    assert_equal [["fetcher.rb", 2, "@page"], ["fetcher.rb", 11, "@page"]],
                 fetcher(written: Set[["fetcher.rb", 5, "@page"], ["fetcher.rb", 17, "@page"]], seen:)
  end

  def test_a_guard_for_self_leaves_space_for_an_ivar_in_a_method_with_rescue
    text = <<~RUBY
      class Courier
        def deliver
          count = 1
          @parcel.weight
        rescue KeyError
          nil
        end
      end
    RUBY
    found = Sigfactory::Assigned::Code.new({ "courier.rb" => text }).find("::Courier", :deliver).last
    used = Set[2]
    assert_equal 3, Sigfactory::Guarded.place(found, text, used)
    assert_equal Set[2, 3], used
  end

# A read after a call of fail is guarded only where fail is Kernel's: a
# def of the name in the app returns, and the read can then find nil.
def test_a_fail_the_app_defines_does_not_guard
  text = "class Shelf\n  def fail = nil\n\n  def get\n    return @box if @box\n    fail\n    @box\n  end\nend\n"
  assert_empty Sigfactory::Guarded.notes({ "shop.rb" => text }, [], [["::Shelf", "@box", "::Box | nil"]])
  refute_empty Sigfactory::Guarded.notes({ "shop.rb" => text.sub("  def fail = nil\n\n", "") }, [], [["::Shelf", "@box", "::Box | nil"]])
end
end
