# frozen_string_literal: true

require "test_helper"
require "sigfactory/guarded"
require "sigfactory/refusals/built_values"
require "sigfactory/refusals/literal_shapes"

# Which defs of a made-up parcels controller and a courier class read an
# instance variable only where a guard shows it holds a value: an action
# that a before_action guards, the callback itself after its guard, a
# private method called only after a guard, and the cases that keep nil.
class GuardedTest < Minitest::Test
  def test_every_page_must_load_the_same_record_in_a_shared_view
    code = Sigfactory::Assigned::Code.new({ "pages.rb" => "class Pages\n  def show = 1\n  def other = 2\nend\n" })
    pages = %i[show other].map do |action|
      found = code.find("::Pages", action).last
      Sigfactory::ViewVariables::Page.new(controller: "::Pages", owner: "::Pages", action:, found:, calls: [], ends: true)
    end
    variables = [["::Sigfactory::Views::Pages", "@order", "::Order | (::Order & ::Order::_Unsaved)"]]
    pages.permutation.each do |order|
      loaded = lambda do |other|
        rendered = Sigfactory::Guarded::Rendered.new(variables, ->(_, _) { { "shared.erb" => order } })
        rendered.load("@order", ["::Pages"]) { |page| page.action == :show ? "::Order" : other }
        rendered.loaded
      end
      assert_empty loaded.call(nil)
      assert_empty loaded.call("::Cart")
      assert_equal({ "shared.erb" => { "@order" => "::Order" } }, loaded.call("::Order"))
    end
  end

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

  # The same private method, by a name Ruby calls itself (`1 + courier`),
  # starts with nothing guarded.
  def test_a_private_method_that_ruby_itself_calls_starts_unguarded
    line = COURIER.lines.index("  def measure\n") + 1
    named = ->(files) { Sigfactory::Guarded.notes(files, [PARCELS_CONTROLLER], VARIABLES).select { _1.path == "courier.rb" }.map(&:line) }
    assert_includes named.(FILES), line
    refute_includes named.(FILES.merge("courier.rb" => COURIER.gsub("measure", "coerce"))), line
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

  def test_a_callback_with_a_condition_guards_no_action
    conditional = PARCELS_CONTROLLER.with(callbacks: [PARCELS_CONTROLLER.callbacks.first.with(conditional: true)])
    refute_includes notes([conditional]).map { _1.first(2) }, ["parcels.rb", 4]
  end

  # A callback with no name is a library's own block, as the one of
  # `rate_limit`, or one that the app's text shows.
  def test_a_block_behind_the_guard_keeps_it_unless_it_may_write_the_variable
    controller = PARCELS_CONTROLLER.with(callbacks: [*PARCELS_CONTROLLER.callbacks, Sigfactory::Facts::ActionCallback.new(method: nil, only: nil, except: [], conditional: false)])
    held = ->(macro, others: {}, **given) do
      files = FILES.merge("parcels.rb" => PARCELS.sub("before_action :find_parcel, only: [:show, :edit]\n", "before_action(:find_parcel, only: [:show, :edit]); #{macro}\n"))
      Sigfactory::Guarded.notes(files, [controller], VARIABLES, others:, **given).any? { _1.path == "parcels.rb" && _1.line == 4 }
    end
    ["rate_limit to: 3, within: 1.minute", "before_action { fresh_when(@parcel) }", "before_action(only: :show) { |one| one.head(:ok) if @parcel }", "before_action -> { @seen = 1 }",
     "skip_before_action(*NAMES)"].each { assert held.(_1), _1 }
    ["before_action { @parcel = nil }", "before_action { reset_parcel }", "before_action { |one| one.send(:reset_parcel) }", "before_action { Forget.call(self) }", "before_action { |one| Forget.call(one) }",
     "before_action { @parcel, @seen = nil, 1 }", "before_action { instance_variable_set(name, nil) }", "before_action { self.parcel &&= nil }", "before_action Forget.new", "before_action(*CHECKS)", "before_action(&CHECK)",
     "before_action { instance_exec(&CHECK) }", "set_callback(:process_action, :before) { @parcel = nil }"].each { refute held.(_1), _1 }
    refute held.("rate_limit", others: { "config/a.rb" => "ApplicationController.before_action { @parcel = nil }\n" })
    refute held.("rate_limit", typing: true)
  end

  # A def of one line has no place for a note, so it is named by itself.
  def test_a_guarded_def_of_one_line_is_named_apart
    text = CHAINED.sub("def show = nil", "def show = render(json: @parcel.label)").sub("def index = nil", "def index = render(json: @parcel.label)")
    at = ->(name) { Sigfactory::Facts::Place.new(path: "parcels.rb", line: text.lines.index { _1.match?(/def #{name}\b/) } + 1) }
    controller = PARCELS_CONTROLLER.with(callbacks: [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: %w[show edit], except: [], conditional: false)],
      defined: %w[show edit index weigh find_parcel refuse_heavy].to_h { [_1, at.(_1)] })
    roomless = []
    Sigfactory::Guarded.notes({ "parcels.rb" => text }, [controller], VARIABLES.take(1), written: Set[["parcels.rb", at.("find_parcel").line + 1, "@parcel"]], roomless:)
    assert_equal [at.("show").line], roomless.map(&:line)
    edits = Sigfactory::BuiltValues.guarded(text, roomless)
    assert_equal text.sub("def show = render(json: @parcel.label)", "def show = render(json: (@parcel||::Kernel.raise).label)"),
                 Sigfactory::LiteralShapes.new(text, [], Sigfactory::FilteredReaders::NO_QUERIES, Set.new, edits).written
  end

  CHAINED = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :weigh, only: [:show]
      before_action :find_parcel, :refuse_heavy, only: [:show, :edit]

      def show = nil
      def edit = nil
      def index = nil

      private

      def weigh
        @parcel.label
      end

      def find_parcel
        @parcel = Parcel.first!
      end

      def refuse_heavy
        head :forbidden if @parcel.heavy?
      end
    end
  RUBY

  # The lines of the chained callbacks that take the type without nil.
  def chained(text = CHAINED, others: {}, change: ->(controller) { controller })
    at = ->(name) { Sigfactory::Facts::Place.new(path: "parcels.rb", line: text.lines.index { _1.match?(/def #{name}\b/) } + 1) }
    run = ->(name, *only) { Sigfactory::Facts::ActionCallback.new(method: name, only:, except: [], conditional: false) }
    controller = PARCELS_CONTROLLER.with(callbacks: [run.("weigh", "show"), run.("find_parcel", "show", "edit"), run.("refuse_heavy", "show", "edit")],
      defined: %w[show edit index weigh find_parcel refuse_heavy].to_h { [_1, at.(_1)] })
    written = Set[["parcels.rb", at.("find_parcel").line + 1, "@parcel"]]
    found = Sigfactory::Guarded.notes({ "parcels.rb" => text }, [change.(controller)], VARIABLES.take(1), written:, others:)
    found.map { text.lines.fetch(_1.line - 1)[/def (\w+)/, 1] }
  end

  # A before callback runs where its chain runs it, so the callbacks ahead
  # of it guard it as they guard the action.
  def test_a_callback_is_guarded_by_the_ones_ahead_of_it
    assert_equal ["refuse_heavy"], chained
    # It runs for an action that the write does not.
    wide = ->(controller) { controller.with(callbacks: [*controller.callbacks.take(2), controller.callbacks.last.with(only: nil)]) }
    assert_empty chained(change: wide)
    # The write may not run.
    maybe = ->(controller) { controller.with(callbacks: controller.callbacks.map { _1.method == "find_parcel" ? _1.with(conditional: true) : _1 }) }
    assert_empty chained(change: maybe)
    # A write by an around callback, which the text does not show, may follow.
    around = ->(controller) { controller.with(arounds: [Sigfactory::Facts::ActionCallback.new(method: nil, only: nil, except: [], conditional: false)]) }
    assert_empty chained(change: around)
  end

  # An after callback runs once the action has ended, and never where a
  # before callback stopped the request.
  ENDING = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel
      after_action :log_parcel, only: [:show]

      def show
        head :ok
      end

      def clear
        @parcel = Parcel.new
        head :ok
      end

      private

      def find_parcel
        @parcel = Parcel.find(params[:id])
      end

      def log_parcel
        logger.info(@parcel.label)
      end
    end
  RUBY

  def test_an_after_callback_reads_what_the_before_callbacks_wrote
    held = ->(given = ENDING, others: {}, conditional: false, typing: false, arounds: [], only: nil, text: given) do
      line = ->(name) { text.lines.index { _1.match?(/def #{name}\b/) }.to_i + 1 }
      controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[clear show], callbacks: [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only:, except: [], conditional:)], arounds:,
                                                     defined: %w[clear show find_parcel log_parcel].to_h { [_1, Sigfactory::Facts::Place.new(path: "parcels.rb", line: line.(_1))] })
      written = text.lines.each_with_index.filter_map { |one, at| ["parcels.rb", at + 1, "@parcel"] if one.match?(/@parcel = Parcel\.(?:find\(|new)/) }.to_set
      Sigfactory::Guarded.notes({ "parcels.rb" => text }, [controller], [["::ParcelsController", "@parcel", "::Parcel | nil"]], written:, others:, typing:).any? { _1.line == line.("log_parcel") }
    end
    assert held.()
    # A condition may ask a reader that keeps its value.
    memo = ENDING.sub("  private\n", "  private\n\n  def parcel = @parcel ||= Parcel.find_by(id: 1)\n")
    ["if: :parcel", "if: -> { parcel }", "unless: -> { @parcel ||= Parcel.find_by(id: 1) }"].each { |one| assert held.(memo.sub("only: [:show]", one)), one }
    refute held.(memo.sub("only: [:show]", "if: -> { @parcel = nil; true }"))
    refute held.(conditional: true)
    # Another action may have a page and no def, which the facts do not name.
    refute held.(only: %w[clear show])
    refute held.(typing: true)
    ["@parcel = Parcel.find_by(id: 1)", "@parcel, one = nil", "@parcel &&= nil", "forget", "yield", "Forget.call(self)", "remove_instance_variable(:@parcel)"].each do |line|
      refute held.(ENDING.sub("    @parcel = Parcel.new\n", "    #{line}\n").sub("  private\n", "  private\n\n  def forget\n    @parcel = nil\n  end\n")), line
    end
    ["  after_action :forget", "  after_action { @parcel = nil }", "  after_action(*NAMES)", "  helper_method :log_parcel", "  rescue_from Lost, with: :log_parcel"].each do |line|
      refute held.(ENDING.sub("  def show\n", "#{line}\n\n  def show\n").sub("  private\n", "  private\n\n  def forget\n    @parcel = nil\n  end\n")), line
    end
    # A callback that takes the value away counts where its name is spelled
    # in another place too.
    ["  after_action :forget\n  rescue_from Lost, with: :forget", "  after_action :forget\n  NAME = \"forget\"", "  set_callback :process_action, :after, :forget"].each do |line|
      refute held.(ENDING.sub("  def show\n", "#{line}\n\n  def show\n").sub("  private\n", "  private\n\n  def forget\n    @parcel = nil\n  end\n")), line
    end
    refute held.(arounds: [Sigfactory::Facts::ActionCallback.new(method: "gate", only: nil, except: [], conditional: false)], text: ENDING.sub("  private\n", "  private\n\n  def gate\n    yield if ready\n  end\n"))
    refute held.(ENDING.sub("    @parcel = Parcel.new\n", "    log_parcel\n    @parcel = nil\n"))
    refute held.(others: { "config/a.rb" => "ParcelsController.new.send(:log_parcel)" })
  end

  def test_a_block_after_the_action_reads_what_the_before_callbacks_wrote
    named = ENDING.sub("  after_action :log_parcel, only: [:show]\n", "  after_action -> { logger.info(@parcel.label) }\n")
    noted = ->(text = named, others: {}, conditional: false, typing: false, arounds: []) do
      line = ->(name) { text.lines.index { _1.match?(/def #{name}\b/) }.to_i + 1 }
      controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[clear show], callbacks: [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: nil, except: [], conditional:)], arounds:,
                                                     defined: %w[clear show find_parcel].to_h { [_1, Sigfactory::Facts::Place.new(path: "parcels.rb", line: line.(_1))] })
      written = text.lines.each_with_index.filter_map { |one, at| ["parcels.rb", at + 1, "@parcel"] if one.match?(/@parcel = Parcel\.(?:find\(|new)/) }.to_set
      roomless = [] #: Array[Sigfactory::Guarded::Note]
      Sigfactory::Guarded.notes({ "parcels.rb" => text }, [controller], [["::ParcelsController", "@parcel", "::Parcel | nil"]], written:, others:, typing:, roomless:)
      Sigfactory::BuiltValues.guarded(text, roomless.select { _1.line == 3 }).size
    end
    assert_equal 1, noted.()
    ["after_action { logger.info(@parcel.label) }", "append_after_action(only: :show) { |one| one.logger.info(@parcel.label) }", "after_action -> { logger.info(@parcel.label) }, if: -> { logger }", "after_action -> { logger.info(@parcel.label) }, unless: :clear?"].each do |line|
      assert_equal 1, noted.(named.sub("after_action -> { logger.info(@parcel.label) }", line)), line
    end
    # Each read has to stand behind the value, and no other callback or
    # condition may take it away.
    ["after_action -> { @parcel = nil; @parcel.label }", "after_action -> { logger.info(@parcel.label) }, if: -> { @parcel = nil; true }", "after_action -> { logger.info(@parcel.label) }, if: :forget", "after_action -> { logger.info(@parcel.label) }, if: -> { forget; true }", "after_action -> { forget; @parcel.label }",
     "after_action(-> { @parcel.label }); after_action { @parcel = nil }", "around_action -> { @parcel.label }", "before_action -> { @parcel.label }"].each do |line|
      assert_equal 0, noted.(named.sub("after_action -> { logger.info(@parcel.label) }", line).sub("  private\n", "  private\n\n  def forget\n    @parcel = nil\n  end\n")), line
    end
    assert_equal 0, noted.(conditional: true)
    assert_equal 0, noted.(typing: true)
    assert_equal 0, noted.(arounds: [Sigfactory::Facts::ActionCallback.new(method: nil, only: nil, except: [], conditional: false)])
    assert_equal 0, noted.(named.sub("@parcel = Parcel.new", "@parcel = Parcel.find_by(id: 1)"))
  end

  def test_an_edit_to_the_same_text_can_expose_a_callback_and_undo_it
    text = CHAINED.dup
    assert_equal ["refuse_heavy"], chained(text)
    text.sub!("def index = nil", "def index = refuse_heavy")
    assert_empty chained(text)
    assert_equal ["refuse_heavy"], chained(CHAINED)
    text.replace(CHAINED)
    assert_equal ["refuse_heavy"], chained(text)
  end

  def test_a_callback_that_other_code_names_or_calls_is_not
    ["  before_action :weigh, if: :refuse_heavy", "  after_action :refuse_heavy", "  helper_method :refuse_heavy"].each do |line|
      assert_empty chained(CHAINED.sub("  def show = nil\n", "#{line}\n\n  def show = nil\n")), line
    end
    assert_empty chained(CHAINED.sub("def index = nil", "def index = refuse_heavy"))
    assert_empty chained(others: { "config/initializers/a.rb" => "ParcelsController.new.send(\"refuse_heavy\")" })
    assert_equal ["refuse_heavy"], chained(others: { "config/initializers/a.rb" => "ParcelsController.skip_before_action :refuse_heavy" })
  end

  PASSED = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel, only: [:show]

      def show
        @parcel.label
      end

      private

      def find_parcel
        @parcel = Parcel.find_by(code: params[:code])
        refuse(@parcel)
      end

      def refuse(parcel)
        if !parcel&.sent_to?(params[:address])
          render :unknown, status: :bad_request
        elsif parcel.heavy?
          head :forbidden
        end
      end
    end
  RUBY

  def passed?(text)
    callback = Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: %w[show], except: [], conditional: false)
    defined = %w[show find_parcel refuse].to_h { |name| [name, Sigfactory::Facts::Place.new(path: "parcels.rb", line: text.lines.index { _1.include?("def #{name}") } + 1)] }
    controller = PARCELS_CONTROLLER.with(actions: %w[show], callbacks: [callback], defined:)
    Sigfactory::Guarded.notes({ "parcels.rb" => text }, [controller], VARIABLES.take(1)).any? { text.lines.fetch(_1.line - 1).include?("def show") }
  end

  # The value that a callback hands to a method is the one that the method
  # stops the request for.
  def test_a_method_that_stops_the_request_for_what_it_is_given_guards_the_action
    assert passed?(PASSED)
    {
      "a plain test" => ["if !parcel&.sent_to?(params[:address])", "if parcel.nil?"],
      "a second place" => ["refuse(@parcel)", "refuse(1, @parcel)", "def refuse(parcel)", "def refuse(_, parcel)"],
      "one more method" => ["def refuse(parcel)\n", "def refuse(given) = deny(given)\n\n  def deny(parcel)\n"],
      "keywords beside it" => ["refuse(@parcel)", "refuse(@parcel, now: 1)", "def refuse(parcel)", "def refuse(parcel, now:)"]
    }.each { |what, change| assert passed?(change.each_slice(2).reduce(PASSED) { |text, (from, to)| text.sub(from) { to } }), what }
  end

  def test_a_method_that_may_go_on_with_nil_guards_nothing
    {
      "a test that nil passes" => ["if !parcel&.sent_to?(params[:address])", "if parcel&.lost?"],
      "a safe question for nil" => ["if !parcel&.sent_to?(params[:address])", "if parcel&.nil?"],
      "no stop" => ["render :unknown, status: :bad_request", "logger.info(\"unknown\")"],
      "another value" => ["refuse(@parcel)", "refuse(Parcel.first)"],
      "the other parameter" => ["refuse(@parcel)", "refuse(Parcel.first, @parcel)", "def refuse(parcel)", "def refuse(parcel, _)"],
      "a splat ahead of it" => ["refuse(@parcel)", "refuse(*list, @parcel)", "def refuse(parcel)", "def refuse(_, parcel)"],
      "a parameter written again" => ["def refuse(parcel)\n", "def refuse(parcel)\n    parcel ||= Parcel.first\n"],
      "a default that writes it" => ["def refuse(parcel)", "def refuse(parcel, other = (parcel ||= Parcel.first))"],
      "a keyword's default that writes it" => ["def refuse(parcel)", "def refuse(parcel, other: (parcel ||= Parcel.first))"],
      "two parameters of one name" => ["refuse(@parcel)", "refuse(Parcel.first, @parcel)", "def refuse(parcel)", "def refuse(_, _)", "if !parcel&.sent_to?(params[:address])", "if !_&.sent_to?(params[:address])", "elsif parcel.heavy?", "elsif _.heavy?"],
      "a Binding by a send" => ["def refuse(parcel)\n", "def refuse(parcel)\n    send(:binding).local_variable_set(:parcel, Parcel.first)\n"],
      "a Binding of a block" => ["def refuse(parcel)\n", "def fill(&block) = block.binding.local_variable_set(:parcel, Parcel.first)\n\n  def refuse(parcel)\n    fill { parcel }\n"],
      "one written in a pattern" => ["def refuse(parcel)\n", "def refuse(parcel)\n    params => { parcel: }\n"],
      "a way out ahead of the test" => ["def refuse(parcel)\n", "def refuse(parcel)\n    return if params[:quick]\n"],
      "a call under a condition" => ["refuse(@parcel)", "refuse(@parcel) if params[:strict]"],
      "a variable taken away in the method" => ["def refuse(parcel)\n", "def refuse(parcel)\n    @parcel = nil\n"],
      "a variable taken away after the call" => ["refuse(@parcel)\n", "refuse(@parcel)\n    @parcel = nil\n"],
      "an argument that takes it away" => ["refuse(@parcel)", "refuse(@parcel, (@parcel = nil))", "def refuse(parcel)", "def refuse(parcel, _)"],
      "a block that takes it away" => ["refuse(@parcel)", "refuse(@parcel) { @parcel = nil }"],
      "a default ahead of the write" => ["if !parcel&.sent_to?(params[:address])", "if !parcel&.sent_to?(@parcel = nil)"],
      "another object's method" => ["refuse(@parcel)", "policy.refuse(@parcel)"]
    }.each { |what, change| refute passed?(change.each_slice(2).reduce(PASSED) { |text, (from, to)| text.sub(from) { to } }), what }
  end

  # `create` builds the object first, so an error of the store finds it.
  def test_a_rescue_of_a_store_finds_the_object_built_first
    text = <<~RUBY
      class ParcelsController < ApplicationController
        def create
          @parcel = Parcel.new(parcel_params)
          @parcel.save
        rescue ActiveRecord::RecordNotUnique
          @parcel.errors
        end

        def parcel_params = params
      end
    RUBY
    lines = ->(source) { Sigfactory::Guarded.notes({ "parcels.rb" => source }, [], VARIABLES.take(1), written: Set[["parcels.rb", 3, "@parcel"]]).map(&:line) }
    assert_equal [2], lines.(text)
    # Another error may come from the statement that builds it.
    ["rescue ActiveRecord::RecordNotUnique, KeyError", "rescue ActiveRecord::RecordNotFound", "rescue"].each do |line|
      assert_empty lines.(text.sub(/rescue .*/, line)), line
    end
    assert_empty lines.(text.sub("Parcel.new(parcel_params)", "Parcel.create!(parcel_params)"))
    assert_empty lines.(text.sub("Parcel.new(parcel_params)", "Parcel.new { it.save! }"))
    assert_empty lines.(text.sub("@parcel.save\n", "@parcel.save\n    @parcel = nil\n"))
    assert_empty lines.(text.sub("@parcel = Parcel", "flash; @parcel = Parcel"))
  end

  # A block callback that ran before the guard cannot take its value away:
  # `allow_browser`, in the ApplicationController of a new application, adds
  # one. One that runs only for the action, after the guard, can where its text
  # writes the variable.
  def test_a_block_that_runs_ahead_of_the_guard_leaves_it
    ahead = Sigfactory::Facts::ActionCallback.new(method: nil, only: nil, except: [], conditional: false)
    assert_includes notes([PARCELS_CONTROLLER.with(callbacks: [ahead, *PARCELS_CONTROLLER.callbacks])]).map { _1.first(2) }, ["parcels.rb", 4]
    after = PARCELS_CONTROLLER.with(callbacks: [*PARCELS_CONTROLLER.callbacks, ahead.with(only: %w[show])])
    refute_includes notes([after], others: { "config/a.rb" => "ParcelsController.before_action(only: :show) { @parcel = nil }\n" }).map { _1.first(2) }, ["parcels.rb", 4]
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

  # A callback that redirects stops the request only as the library's
  # redirect_to does; replaced says which of those names a file may define
  # again.
  def test_a_halt_that_the_app_may_define_again_ends_no_path
    noted = ->(line, replaced) {
      text = "class Shelf\n  def pack\n    unless @box\n      #{line}\n    end\n    @box.size\n  end\nend\n"
      Sigfactory::Guarded.notes({ "shop.rb" => text }, [], [["::Shelf", "@box", "::Box | nil"]], replaced:).any?
    }
    assert noted.("raise KeyError", Set[:redirect_to])
    refute noted.("raise KeyError", Set[:raise])
  end

  # An action can also be run by a call on self, which runs no callback
  # before it: by another action, by a subclass through super, by a module's
  # def, by a block of the class body, by a send, or by a file the check
  # leaves out. The variable can be nil there.
  def test_a_call_on_self_that_runs_an_action_with_no_value_takes_its_note_away
    # The booted app says that the controller answers undo.
    undoes = PARCELS_CONTROLLER.with(defined: { **PARCELS_CONTROLLER.defined, "undo" => Sigfactory::Facts::Place.new(path: "undo.rb", line: 2) })
    noted = ->(text, others = {}, more = {}) {
      Sigfactory::Guarded.notes({ "parcels.rb" => text, **more }, [undoes], [["::ParcelsController", "@parcel", "::Parcel | nil"]], others:).map(&:line).include?(4)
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

  # A send of a computed name with another method's value may give `private` a
  # body of the app's own, which leaves every def public, and a public def may
  # be run with no guard. A test runs in no app, so one there says nothing of
  # the controllers.
  def test_a_computed_send_in_a_test_makes_no_method_of_the_app_public
    text = PARCELS.sub("@parcel.label\n    respond_to", "titled\n    respond_to").sub("  def reset_parcel", "  def titled\n    @title = @parcel.label\n  end\n\n  def reset_parcel")
    noted = ->(more) { Sigfactory::Guarded.notes({ "parcels.rb" => text, **more }, [PARCELS_CONTROLLER], [["::ParcelsController", "@parcel", "::Parcel | nil"]], replaced: Set.new).map(&:line).include?(text.lines.index("  def titled\n") + 1) }
    sent = "class Kit\n  def go(name, file) = Paper::Kind.public_send(name, file.path)\nend\n"
    assert noted.({})
    assert noted.({ "test/kit_test.rb" => sent })
    refute noted.({ "app/kit.rb" => sent })
    refute noted.({ "test/kit_test.rb" => sent, "app/kit.rb" => sent })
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

  def test_a_taken_line_moves_the_note_to_a_statement_of_the_body
    assert_includes notes(taken: { "parcels.rb" => Set[4] }), ["parcels.rb", 5, "@parcel", "::Parcel"]
  end

  # `@folder&.nil?` and `@folder&.!` are nil for nil and false for a value, so
  # their no says nothing of the folder.
  def test_a_safe_question_whose_no_nil_gives_too_guards_nothing
    lines = lambda do |test|
      text = "class Courier\n  def path\n    if #{test}\n      1\n    else\n      @folder.size\n    end\n  end\nend\n"
      Sigfactory::Guarded.notes({ "courier.rb" => text }, [], VARIABLES).map(&:line)
    end

    %w[@folder.nil? @folder.blank? !@folder&.present? !@folder !@folder&.nil? !@folder&.any?(1) !@folder&.!].each { refute_empty lines.call(_1), _1 }
    %w[@folder&.nil? @folder&.blank? !!@folder&.nil? @folder&.! !@folder&.!.! !(@folder&.present?)&.!].each { assert_empty lines.call(_1), _1 }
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

  # A local that is called may hold an object of the app, or a block. No
  # block of the texts writes the variable, so the call leaves it alone.
  def test_a_guard_in_a_concern_holds_where_the_booted_app_says_it_answers
    gate = "module Gate\n  def require_item\n    if @item\n      true\n    else\n      head :not_found\n    end\n  end\n\n  def require_big\n    require_item\n    nil\n  end\n\n  def ask_item = logger.info(@item)\nend\n"
    pages = "class Pages\n  include Gate\n  def show\n    @item.x\n  end\n\n  def set_item = @item = Item.find(1)\nend\n"
    at = ->(path, line) { Sigfactory::Facts::Place.new(path:, line:) }
    noted = lambda do |callback, line, path = "gate.rb", own = ""|
      callbacks = ["set_item", callback].map { Sigfactory::Facts::ActionCallback.new(method: _1, only: nil, except: [], conditional: false) }
      defined = { "show" => at.("pages.rb", 3), "set_item" => at.("pages.rb", 7), "require_item" => at.("gate.rb", 2), callback => at.(path, line) }
      controller = Sigfactory::Facts::Controller.new(name: "::Pages", actions: ["show"], callbacks:, defined:)
      Sigfactory::Guarded.notes({ "gate.rb" => gate, "pages.rb" => pages.sub(/end\n\z/, "#{own}end\n") }, [controller], [["::Pages", "@item", "::Item | nil"]]).map { [_1.path, _1.line] }
    end
    assert_equal [["pages.rb", 3]], noted.("require_item", 2)
    assert_equal [["pages.rb", 3]], noted.("require_big", 10)
    assert_empty noted.("ask_item", 15)
    assert_empty noted.("require_item", 9, "gem.rb")
    assert_empty noted.("require_item", 8, "pages.rb", "  def require_item = nil\n")
  end

  # A finding may stand on the callbacks alone, but a type needs to hear that
  # nothing else runs the action.
  def test_a_type_stands_on_the_callbacks_of_a_controller_where_every_way_in_is_known
    text = "class Pages\n  def show\n    keep(@item)\n  end\n\n  private\n\n  def set_item = @item = Item.find_by(id: 1)\n\n  def require_item\n    head :not_found unless @item\n  end\n\n  def keep(item) = nil\nend\n"
    callbacks = %w[set_item require_item].map { Sigfactory::Facts::ActionCallback.new(method: _1, only: nil, except: [], conditional: false) }
    defined = { "show" => 2, "set_item" => 8, "require_item" => 10 }.transform_values { Sigfactory::Facts::Place.new(path: "pages.rb", line: _1) }
    controller = Sigfactory::Facts::Controller.new(name: "::Pages", actions: ["show"], callbacks:, defined:)
    noted = lambda do |**given|
      Sigfactory::Guarded.notes({ "pages.rb" => text }, [controller], [["::Pages", "@item", "::Item | nil"]], typing: true, **given).map(&:line)
    end
    asked = []
    assert_equal [2], noted.(ways_known: ->(*one) { asked << one })
    assert_includes asked, ["::Pages", :show, "@item"]
    assert_empty noted.(ways_known: ->(_, name, _) { name != :show })
    assert_empty noted.()

    # The action stands among the callbacks too, ahead of the guard or after it.
    own = Sigfactory::Facts::ActionCallback.new(method: "show", only: nil, except: [], conditional: false)
    at = ->(chain) { Sigfactory::Guarded.notes({ "pages.rb" => text }, [controller.with(callbacks: chain)], [["::Pages", "@item", "::Item | nil"]], typing: true, ways_known: ->(*) { true }).map(&:line) }
    assert_empty at.([own, *callbacks])
    assert_equal [2], at.([*callbacks, own])
  end

  # The last write of the callbacks says what an action reads, but not where a
  # callback runs that action ahead of the write.
  def test_an_action_that_a_callback_runs_too_does_not_take_the_type_of_the_last_write
    text = "class Pages\n  def show\n    @kept = @item\n  end\n\n  private\n\n  def set_item = @item = Item.new\nend\n"
    defined = { "show" => 2, "set_item" => 8 }.transform_values { Sigfactory::Facts::Place.new(path: "pages.rb", line: _1) }
    writes = [Sigfactory::Results::Assignment.new(owner: "::Pages", name: "@item", singleton: false, type: "::Item", within: "set_item", path: "pages.rb", line: 8)]
    at = lambda do |*names|
      chain = names.map { Sigfactory::Facts::ActionCallback.new(method: _1, only: nil, except: [], conditional: false) }
      controller = Sigfactory::Facts::Controller.new(name: "::Pages", actions: ["show"], callbacks: chain, defined:)
      Sigfactory::Guarded.notes({ "pages.rb" => text }, [controller], [["::Pages", "@item", "::Item | nil"]], writes:).map(&:line)
    end
    assert_equal [2], at.("set_item")
    assert_empty at.("show", "set_item")
  end

  # What the walk says of each place that renders a page stands on the page.
  def test_a_page_reads_a_value_where_each_render_of_it_is_guarded
    callbacks = %w[set_item require_item].map { Sigfactory::Facts::ActionCallback.new(method: _1, only: ["show"], except: [], conditional: false) }
    noted = lambda do |body, other = "1", pages: %i[show], ends: true, type: "::Item | nil", more: "", above: ->(_, name) { name == "default_render" }, raising: ->(name) { name == "label" }, sets: ->(_) { {} }, others: {}|
      text = "class Pages\n  def show\n    #{body}\n  end\n  def other\n    #{other}\n  end\n\n  private\n\n  def set_item = @item = Item.find_by(id: 1)\n\n  def require_item\n    head :not_found unless @item\n  end\n#{more}\nend\n"
      code = Sigfactory::Assigned::Code.new({ "pages.rb" => text })
      places = (%w[show other set_item require_item] + code.classes["::Pages"].defs.keys.map(&:to_s)).uniq.to_h { |name| [name, Sigfactory::Facts::Place.new(path: "pages.rb", line: code.find("::Pages", name.to_sym).last.node.location.start_line)] }
      controller = Sigfactory::Facts::Controller.new(name: "::Pages", actions: %w[show other], callbacks:, defined: places)
      asked = pages.map do |name|
        found = code.find("::Pages", name).last
        calls = found.node.breadth_first_search_all { _1.is_a?(Prism::CallNode) && %i[render respond_to].include?(_1.name) }
        Sigfactory::ViewVariables::Page.new(controller: "::Pages", owner: "::Pages", action: name, found:, calls:, ends: name == :show && ends)
      end
      variables = [["::Pages", "@item", type], ["::Sigfactory::Views::Pages", "@item", type]]
      Sigfactory::Guarded.notes({ "pages.rb" => text }, [controller], variables, pages: ->(_, _) { { "show.erb" => asked } }, above:, raising:, others:, sets: sets.call(text)).select { _1.path == "show.erb" }.map { [_1.name, _1.type] }
    end
    held = [["@item", "::Item"]]
    assert_equal held, noted.("1")
    assert_equal held, noted.("render :show")
    assert_equal held, noted.("return head(:ok) if @item.nil?")
    ["@item = find", "@item = nil\nrender :show", "render(:show, locals: { a: (@item = nil) })", "respond_to { |format| @item = nil }"].each { |body| assert_empty noted.(body), body }
    assert_empty noted.("1", "render :show", pages: %i[show other])
    assert_equal held, noted.("1", "return unless @item\nrender :show", pages: %i[show other])

    # A file that the check does not read may reach the controller between the
    # action and its page.
    wipe = "  def wipe = @item = nil\n  def keep = 1"
    ["one.wipe", "one.item = nil", "one.send(:wipe)", "all.each(&:wipe)", "one.instance_variable_set(:@item, nil)"].each { |line| assert_empty noted.("1", more: wipe, others: { "config/a.rb" => "def run(one) = #{line}" }), line }
    assert_equal held, noted.("1", more: wipe, others: { "config/a.rb" => "one.wipe" })
    script = "#!/usr/bin/env ruby\ndef run(one) = one.wipe"
    assert_equal held, noted.("1", more: wipe, others: { "script/sweep.rb" => script, "test/sweep_test.rb" => "require_relative \"../script/sweep\"" })
    assert_empty noted.("1", more: wipe, others: { "script/sweep.rb" => script, "config/a.rb" => "require_relative \"../script/sweep\"" })
    assert_equal held, noted.("1", more: wipe, others: { "test/a_test.rb" => "def run(one) = one.wipe" })
    ["one.keep", "one.wipe(1)", "Page.wipe", "one.instance_variable_set(:@other, nil)"].each { |line| assert_equal held, noted.("1", more: wipe, others: { "config/a.rb" => "def run(one) = #{line}" }), line }

    # A write by a computed name is one of the variable unless the caller says
    # which it writes, and one by another name is none.
    body = "instance_variable_set \"@\#{part}\", nil"
    naming = ->(names) { ->(text) { { [text.index("instance_variable_set"), text.lines] => names } } }
    assert_empty noted.(body)
    assert_equal held, noted.(body, sets: naming.(%w[@other @third]))
    assert_empty noted.(body, sets: naming.(%w[@other @item]))
    assert_empty noted.(body, sets: ->(text) { { [text.index("instance_variable_set"), []] => %w[@other] } })
    assert_equal held, noted.("instance_variable_set(:@other, nil)")
    assert_empty noted.("instance_variable_set(:@item, nil)")

    # A block that a model hands to its own macro runs on no controller.
    after = ->(more) { noted.("1", more: "end\n#{more}\nclass Rest") }
    ["class Parcel < Record\n  scope :late, -> { set_item }\nend", "class Parcel < Record\n  validate { @item = nil }\nend", "class Parcel < Record\n  rule(:item) { set_item }\nend"].each { |more| assert_equal held, after.(more), more }
    ["class Base < ActionController::Base\n  etag { set_item }\nend", "class Pages\n  etag { set_item }\nend", "module Tags\n  included { set_item }\nend", "class Parcel < Record\n  WIPE = -> { @item = nil }\nend",
     "class Parcel < Record\n  Pages.etag { @item = nil }\nend", "class Parcel < Record\n  WIPE = proc { @item = nil }\nend", "class Parcel\n  etag { set_item }\nend", "class Parcel < Record\n  module Tags\n    included { set_item }\n  end\nend",
     "class Parcel < Record\n  class << self\n    keep { @item = nil }\n  end\nend"].each { |more| assert_empty after.(more), more }

    # A call that nil does not answer leaves nothing of the way with nil.
    ["@title = @item.label", "log { 1 }\n@item.label(1)", "@item.label.then { 1 }"].each { |line| assert_equal held, noted.("1", "#{line}\nrender :show", pages: %i[show other]), line }
    ["@title = @item.size", "@item&.label", "item.label", "@item.label if ready?", "keep { @item.label }", "@item.label(@item = nil)", "@item.label\n@item = nil", "begin\n@item.label\nrescue\n1\nend"].each { |line| assert_empty noted.("1", "#{line}\nrender :show", pages: %i[show other]), line }
    assert_empty noted.("1", "@item.label\nrender :show", pages: %i[show other], raising: ->(_) { false })

    assert_empty noted.("1", type: "bool | nil")
    assert_empty noted.("1", type: "::Item")

    # Rails calls the method between the action and the page.
    ["def default_render = (@item = nil; super)", "def default_render = drop\ndef drop = @item = nil", "def default_render = (instance_variable_set(:@item, nil); super)",
     "if ENV[\"A\"]\n  def default_render = (@item = nil; super)\nend", "def wiping = @item = nil\nalias default_render wiping", "def wiping = @item = nil\nalias_method NAME, :wiping",
     "def set_other = def self.default_render = (@item = nil; super)", "etag { @item = nil }", "layout -> { drop }\ndef drop = @item = nil", "etag { instance_variable_set(NAME, nil) }"].each { |more| assert_empty noted.("1", more:), more }
    ["def default_render = render", "def wiping = @item = nil", "etag { @other = nil }", "etag { @item.id }"].each { |more| assert_equal held, noted.("1", more:), more }
    assert_empty noted.("1", above: ->(_, _) { true })
  end

  # Ruby refuses the arguments of a call to a def that takes none.
  def test_a_call_that_passes_a_value_reaches_only_a_def_that_takes_one
    calls = ->(text) { Sigfactory::Guarded.unwalked({ "a.rb" => "class Pages\n  def create = 1\nend\n", "spec/a.rb" => text }) }
    ["create(:order)", "create(:order, at: 1)", "create(at: 1)", "create(*names, 1)", "self.create(:order)", "define_method(:other) { |id| super() }\ncreate(1)"].each { |line| refute_includes calls.("go { #{line} }"), :create, line }
    ["create", "create()", "create(*names)", "create(**names)", "create(&run)"].each { |line| assert_includes calls.("go { #{line} }"), :create, line }
    ["def create(id) = super()", "def create(id = 1) = 1", "def create(*) = super()", "define_method(:create) { |id| super() }", "define_method(name) { |id| super() }"].each do |text|
      assert_includes calls.("module Wide\n#{text}\nend\ngo { create(:order) }"), :create, text
    end
    refute_includes calls.("module Wide\ndefine_method(name) { |id| keep(id) }\nend\ngo { create(:order) }"), :create
  end

  def test_a_call_of_a_local_keeps_the_guard_where_no_block_writes
    text = "class Fetch\n  def run(page)\n    @page = page\n    load(page)\n  end\n\n  private\n\n  def load(source)\n    source.call(1)\n    @page.x\n  end\nend\n"
    noted = ->(other) { Sigfactory::Guarded.notes({ "a.rb" => text, "b.rb" => other }, [], [["::Fetch", "@page", "::Page | nil"]], written: Set[["a.rb", 3, "@page"]]).map(&:line) }
    assert_equal [9], noted.("class Other\n  def go = @page = 1\nend\n")
    assert_empty noted.("class Other\n  def go = keep { @page = nil }\nend\n")
    assert_empty noted.("class Other\n  def go(job) = job.instance_exec { keep { run(nil) } }\nend\n")
  end

  # A test that may not run guards nothing after it, and a body that runs
  # again finds what its own write left.
  def test_code_that_may_not_run_or_runs_again_does_not_guard
    noted = ->(body) { Sigfactory::Guarded.notes({ "shop.rb" => "class Shelf\n  attr_writer :box\n  def pack\n    #{body}\n  end\nend\n" }, [], [["::Shelf", "@box", "::Box | nil"]]).any? }
    stop = "return unless @box"

    ["#{stop}\n    @box.size", "#{stop}\n    names.each { @box.size }", "#{stop}\n    begin\n      @box.size\n    rescue KeyError\n      retry\n    end",
     "while (#{stop}; names.each { break }; false) do 1 end\n    @box.size"].each { assert noted.(_1), _1 }
    ["for one in names do #{stop} end\n    @box.size", "title ||= (#{stop})\n    @box.size", "#{stop}\n    names.each { @box.size; @box = nil }", "#{stop}\n    (@one, @box), = names\n    @box.size",
     "#{stop}\n    self.box, @one = names\n    @box.size", "#{stop}\n    self.box &&= nil\n    @box.size", "#{stop}\n    begin\n      @one = 1\n    ensure\n      @box = nil\n    end\n    @box.size",
     "#{stop}\n    begin\n      @box.size\n      @box = nil\n      load\n    rescue KeyError\n      retry\n    end", "begin\n      @box.size\n    end while @box",
     "while (break if full?; #{stop}; false) do 1 end\n    @box.size", "until (break if full?; #{stop}; true) do 1 end\n    @box.size", "begin\n      break if full?\n    end while (#{stop}; false)\n    @box.size"].each { refute noted.(_1), _1 }
  end

  # The lines of the reads that find a value beside a read that may not.
  def singles(body, before: "", files: {}, variables: [["::Shelf", "@box", "::Box | nil"]])
    text = "class Shelf\n#{before}  def pack\n    #{body}\n  end\nend\n"
    single = {} #: Hash[[String, String], Set[Integer]]
    Sigfactory::Guarded.notes({ "shop.rb" => text }.merge(files), [], variables, single:)
    single.flat_map { |(path, _), offsets| offsets.map { |at| [path, { "shop.rb" => text }.merge(files).fetch(path).byteslice(0, at).count("\n") + 1] } }.sort
  end

  def test_a_read_that_a_test_covers_stands_apart_from_one_that_nothing_does
    assert_equal [["shop.rb", 5]], singles("weigh(@box)\n    if @box\n      @box.size\n    end")
    assert_equal [["shop.rb", 5]], singles("list(@box)\n    return unless @box\n    @box.size\n    drop", before: "").map { |path, line| [path, line] }
    assert_equal [["shop.rb", 5]], singles("weigh(@box)\n    respond_to do |format|\n      format.html { @box.size if @box }\n    end")
    # Every read is guarded, so the def takes a note.
    assert_empty singles("@box.size if @box")
    ["weigh(@box)\n    if @box\n      drop\n      @box.size\n    end", "weigh(@box)\n    @box.size if @box.nil?", "weigh(@box)\n    @box.size if ready? || @box",
     "weigh(@box)\n    return unless @box\n    later = -> { @box.size }\n    @box = nil\n    later.call", "weigh(@box)\n    return unless @box\n    later = proc { @box.size }\n    @box = nil\n    later.call",
     "weigh(@box)\n    return unless @box\n    keep { @box.size }\n    @box = nil",
     "weigh(@box)\n    return unless @box\n    names.each { @box.size; @box = nil }"].each do |body|
      assert_empty singles(body, before: "  def drop = @box = nil\n"), body
    end
    assert_empty singles("weigh(@box)\n    @box.size if @box", variables: [["::Shelf", "@box", "::Box | false | nil"]])
  end

  # A def that may take the box away runs the block of a format in one go, so
  # a test in that block still holds for a read in it.
  def test_a_test_in_the_block_of_a_format_holds_there
    controller = Sigfactory::Facts::Controller.new(name: "::Shelf", actions: ["pack"], callbacks: [], defined: {})
    lines = lambda do |body, before: "  def drop = @box = nil\n", controllers: [controller]|
      text = "class Shelf\n#{before}  def pack\n    weigh(@box)\n    drop\n    #{body}\n  end\nend\n"
      single = {} #: Hash[[String, String], Set[Integer]]
      Sigfactory::Guarded.notes({ "shop.rb" => text }, controllers, [["::Shelf", "@box", "::Box | nil"]], single:)
      single.flat_map { |_, offsets| offsets.map { |at| text.byteslice(at, 9) } }
    end
    body = ->(inner, name: "format.rss", more: "") { "respond_to do |format|\n      #{more}\n      #{name} { #{inner} }\n    end" }
    ensured = lambda do |work, read = "@box.size"|
      lines.(body.("if @box\n begin\n #{work}\n ensure\n #{read}\n end\n end"))
    end
    assert_equal ensured.("@box = nil", "@box&.size"), ensured.("@box = nil", "(@box&.size)")
    ["((@box.size))", "(@box).size", "(((@box)).size)"].each do |read|
      assert_empty ensured.("@box = nil", read), read
    end
    ["(restore; @box.size)", "(restore; @box).size", "(@box.size if @box)"].each do |read|
      refute_empty ensured.("@box = nil", read), read
    end
    ["@box = nil", "return @box = nil", "(@box = nil)", "@box = ((nil))", "return ((@box = (nil)))"].each do |work|
      assert_empty ensured.(work), work
      assert_equal ["@box.size"], ensured.(work, "@box.size if @box"), work
      assert_equal ["@box.size"], ensured.(work, "@box.size if false"), work
      assert_equal ["@box.size"], ensured.(work, "restore; @box.size"), work
    end
    ["@other = nil", "@box = Box.new", "@box = nil if false", "@box = nil; @box = Box.new",
     "return @box = nil, @box = Box.new", "(@box = nil; @box = Box.new)", "@box = (nil; Box.new)", "1", "return"].each do |work|
      assert_equal ["@box.size"], ensured.(work), work
    end

    assert_equal ["@box.size"], lines.(body.("@box.size if @box"))
    assert_equal ["@box.size"], lines.(body.("if @box && paid?\n @title = \"for \#{@box.size}\"\n end\n render :pack"))
    assert_equal ["@box.size"], lines.(body.("@box.size if @box", name: "format.any(:html, :rss)"))
    ["@box.size", "if @box\n drop\n @box.size\n end", "keep { @box.size } if @box", "keep { @box.size if @box }", "-> { @box.size if @box }", "@box.size if @box.nil?"].each { assert_empty lines.(body.(_1)), _1 }
    # A guard outside the block says nothing in it, since the def may write.
    assert_empty lines.("return unless @box\n#{body.("@box.size")}")
    assert_empty lines.(body.("@box.size if @box", name: "keep"))
    assert_empty lines.(body.("@box.size if @box", more: "format = Keeper.new"))
    assert_empty lines.(body.("@box.size if @box", name: "format.html.phone"))
    assert_empty lines.(body.("@box.size if @box"), controllers: [])
    assert_empty lines.(body.("@box.size if @box"), before: "  def drop = @box = nil\n  def respond_to(&block) = @kept = block\n")
    assert_empty lines.(body.("@box.size if @box").sub("respond_to", "self.class.respond_to"))
  end

  # No class of the texts says what a module's def finds when it starts, and
  # each may answer the def's calls on self in its own way.
  def test_a_def_of_a_module_is_read_from_its_own_tests
    both = [["::Shelf", "@box", "::Box | nil"], ["::Packing", "@box", "::Box | nil"]]
    found = ->(line, before = "", more = {}) do
      singles("weigh(@box)", before:, variables: both, files: { "packing.rb" => "module Packing\n  def seal\n    #{line}\n  end\n\n  def tidy = 1\nend\n" }.merge(more)).select { _1.first == "packing.rb" }.map(&:last)
    end
    assert_equal [3], found.("@box.size if @box")
    assert_equal [5], found.("tidy\n    if @box\n      @box.size\n    end")
    assert_empty found.("@box.size")
    assert_equal [5], found.("if @box\n      tidy\n      @box.size\n    end")
    assert_empty found.("if @box\n      tidy\n      @box.size\n    end", "  def tidy = @box = nil\n")
    assert_empty found.("if @box\n      tidy\n      @box.size\n    end", "", "other.rb" => "class Crate\n  def tidy = @box = nil\nend\n")
    # What `finish` does hangs on the class, two calls behind the def.
    finished = ->(line) { found.("if @box\n      close\n      @box.size\n    end\n  end\n\n  def close\n    finish", "  def finish = nil\n", "other.rb" => "class Crate\n  def finish\n    #{line}\n  end\nend\n") }
    assert_equal [5], finished.("1")
    assert_empty finished.("@box = nil")
    assert_empty found.("if @box\n      later = -> { @box.size }\n      @box = nil\n      later.call\n    end")
  end

  # Active Record runs the lambda of a scope on a relation.
  def test_a_scope_of_a_model_runs_no_action
    controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[all], callbacks: [], defined: {})
    calls = ->(text, controllers: [controller]) { Sigfactory::Guarded.unwalked({ "a.rb" => text }, controllers:).include?(:all) }
    ["scope :sent, -> { all }", "scope :sent, ->(who) { who ? where(id: who.id) : all }", "validates :code, uniqueness: { scope: :shop_id }\nscope :sent, -> { all }"].each { refute calls.("class Parcel < ApplicationRecord\n#{_1}\nend"), _1 }
    ["scope(:sent) { all }", "scope :sent, -> { tap { all } }", "scope name, -> { all }", "with :sent, -> { all }", "scope :sent, -> { send(:all) }", "def self.scope(*) = 1\nscope :sent, -> { all }",
     "make(:scope)\nscope :sent, -> { all }", "define_all(scope: ->(*) { 1 })\nscope :sent, -> { all }", "define_all(scope => 1, \"scope\" => 2)\nscope :sent, -> { all }"].each { assert calls.("class Parcel < ApplicationRecord\n#{_1}\nend"), _1 }
    assert calls.("class ParcelsController < Base\nscope :sent, -> { all }\nend")
    assert calls.("class Parcel\nscope :sent, -> { all }\nend")
  end
end
