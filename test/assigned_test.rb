# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/assigned"

# Whether each read of an instance variable is reached only after a
# write, on a made-up parcels controller, a subclass of it, a courier
# class, and a concern: a write earlier in the same action, a
# before_action that writes on every path that goes on, a private method
# the class calls after a write, initialize, and each case the text does
# not settle.
class AssignedTest < Minitest::Test
  include Hegel::Syntax::Methods

  APPLICATION = <<~RUBY
    class ApplicationController < ActionController::Base
      before_action :find_courier

      private

      def find_courier
        @courier = Courier.first
      end
    end
  RUBY

  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel, only: [:show, :update, :destroy]
      before_action :find_label, if: :labelled?
      helper_method :weight_text

      def index
        @parcels = Parcel.all
        @parcels.size
        @courier.name
      end

      def show
        weigh
        @label.upcase
      end

      def update = @parcel.save(weight: 1)
      def destroy = @parcel.delete
      def new = @draft.title

      def report
        @total = 0
        [1, 2].each { @total += _1 }
        @total
      end

      private

      def find_parcel
        if params[:id]
          @parcel = Parcel.find(params[:id])
        else
          redirect_to root_path
        end
      end

      def find_label
        @label = "parcel"
      end

      def labelled? = true

      def weigh = @parcel.weight
      def weight_text = @parcel.weight.to_s

      def draft
        @draft = Parcel.new
      end
    end
  RUBY

  RETURNS = <<~RUBY
    class ReturnsController < ParcelsController
      def show = @parcel.weight
    end
  RUBY

  COURIER = <<~RUBY
    class Courier
      def initialize
        @route = []
      end

      def route = @route

      def stops
        @stops ||= []
        @stops.size
      end

      def leg = @leg

      def plan
        @leg = 1
      end
    end
  RUBY

  STAMPED = <<~RUBY
    module Stamped
      def stamp = @stamp
    end
  RUBY

  DEPOT = <<~RUBY
    class Depot
      def stamp
        @stamp = 1
      end
    end
  RUBY

  FILES = {
    "app/controllers/application_controller.rb" => APPLICATION,
    "app/controllers/parcels_controller.rb" => PARCELS,
    "app/controllers/returns_controller.rb" => RETURNS,
    "app/models/courier.rb" => COURIER,
    "app/models/concerns/stamped.rb" => STAMPED,
    "app/models/depot.rb" => DEPOT
  }.freeze

  ACTIONS = %w[destroy index new report show update].freeze

  # Each name where Ruby's source_location would put it: the line of its
  # def, in the first of the files that defines it.
  def place(files, path, name)
    line = files.fetch(path).lines.index { _1.match?(/\A\s*def #{Regexp.escape(name)}(\b|\z| |\()/) } or raise "no def #{name} in #{path}"
    Sigfactory::Facts::Place.new(path:, line: line + 1)
  end

  def defined(files, names)
    names.filter_map do |name|
      path = files.keys.find { files.fetch(_1).match?(/^\s*def #{Regexp.escape(name)}(\b|\z| |\()/) } or next
      [name, place(files, path, name)]
    end.to_h
  end

  def callback(method, only: nil, except: [], conditional: false)
    Sigfactory::Facts::ActionCallback.new(method:, only:, except:, conditional:)
  end

  def parcels_callbacks
    [callback("find_courier"), callback("find_parcel", only: %w[destroy show update]), callback("find_label", conditional: true)]
  end

  def controllers(files = PLAIN, parcels: parcels_callbacks)
    methods = ACTIONS + %w[find_courier find_parcel find_label labelled? weigh weight_text draft]
    parcels_place = defined(files, methods)
    returns_place = parcels_place.merge("show" => place(files, "app/controllers/returns_controller.rb", "show"))
    [
      Sigfactory::Facts::Controller.new(name: "::ApplicationController", actions: [], callbacks: [callback("find_courier")], defined: defined(files, %w[find_courier])),
      Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: ACTIONS, callbacks: parcels, defined: parcels_place),
      Sigfactory::Facts::Controller.new(name: "::ReturnsController", actions: ACTIONS, callbacks: parcels, defined: returns_place)
    ]
  end

  # The parcels controller without the helper method, so no symbol names
  # a method that reads the parcel and no private method goes uncalled.
  PLAIN = FILES.merge("app/controllers/parcels_controller.rb" => PARCELS.sub("  helper_method :weight_text\n", "").sub("  def weight_text = @parcel.weight.to_s\n", "")).freeze

  #: (String) -> Array[String]
  def settled_in_basket(methods)
    text = "class Basket\n  #{methods}\nend\n"
    Sigfactory::Assigned.variables({ "lib/basket.rb" => text }, [], plain: true).select(&:settled?).map(&:name)
  end

  def verdicts(files: PLAIN, controllers: self.controllers(files))
    Sigfactory::Assigned.variables(files, controllers).to_h { ["#{_1.owner} #{_1.name}", _1] }
  end

  def test_a_write_earlier_in_the_same_action_settles_the_reads_after_it
    assert verdicts.fetch("::ParcelsController @parcels").settled?
  end

  def test_a_before_action_that_writes_on_every_path_that_goes_on_settles_the_actions_it_runs_for
    found = verdicts
    assert found.fetch("::ApplicationController @courier").settled?
    assert found.fetch("::ParcelsController @parcel").settled?
  end

  def test_calls_outside_dispatch_do_not_inherit_callback_writes
    [
      "ParcelsController.new.show", "receiver = ParcelsController.new; receiver&.show",
      "receiver.send_action(:show)", "receiver.send(:show)", "receiver.public_send(name)", "receiver.__send__(:send, :show)",
      "receiver.method('show').call", "receiver.public_method(name).call",
      "ParcelsController.instance_method(:show).bind_call(receiver)",
      "receivers.map(&:show)", "receiver.instance_eval(source)", "receiver.update", "receiver.destroy"
    ].each do |call|
      files = PLAIN.merge("lib/visitor.rb" => "class Visitor; def visit(receiver, name); #{call}; end; end")
      parcel = verdicts(files:).fetch("::ParcelsController @parcel")
      refute parcel.settled?, call
      assert_match(/without running its callbacks/, parcel.reason) if call == "receiver.destroy"
    end
  end

  def test_a_call_in_a_template_and_an_alias_are_also_entries
    page = Sigfactory::Facts::Template.new(default_render: [], path: "app/views/cards/show.html.erb", handler: "erb",
      format: "html", owner: nil, owners: [], rendered_by: nil, locals: nil, undeclared_locals: nil,
      streamed: nil, unrendered: nil, code: "controller.show", unread: nil)
    rows = Sigfactory::Assigned.variables(PLAIN, controllers, templates: [page])
    refute rows.find { _1.owner == "::ParcelsController" && _1.name == "@parcel" }.settled?
    code = Sigfactory::Assigned::Code.new({ "lib/other.rb" => "class Other; alias display show; end" })
    assert code.bypasses_callbacks?("show")
    refute code.bypasses_callbacks?("index")
  end

  def test_direct_call_inside_the_controller_and_a_local_write
    path = "app/controllers/parcels_controller.rb"
    files = PLAIN.merge(path => PLAIN.fetch(path).sub("def index", "def index\n    show"))
    found = verdicts(files:)
    refute found.fetch("::ParcelsController @parcel").settled?
    assert found.fetch("::ParcelsController @parcels").settled?
  end

  def test_callback_proof_is_independent_of_caller_file_order
    Hegel.test(test_cases: 20, seed: 303) do |tc|
      method = tc.draw(sampled_from(%w[show destroy update]))
      caller_file = { "lib/caller.rb" => "def visit(record) = record.#{method}" }
      [PLAIN.merge(caller_file), caller_file.merge(PLAIN)].each do |files|
        refute verdicts(files:).fetch("::ParcelsController @parcel").settled?
      end
    end
  end

  def test_an_action_the_callback_does_not_run_for_keeps_nil
    found = verdicts(controllers: controllers(PLAIN, parcels: parcels_callbacks.map { _1.method == "find_parcel" ? _1.with(only: %w[show update]) : _1 }))
    parcel = found.fetch("::ParcelsController @parcel")
    refute parcel.settled?
    assert_equal ["app/controllers/parcels_controller.rb", 17], [parcel.path, parcel.line]
    assert_equal "::ParcelsController#destroy is an action that no before_action writes it for", parcel.reason
  end

  # An action that a macro names as well runs in a second way: as a callback
  # in the order the facts give, or by a macro whose order they do not give.
  def test_an_action_that_also_runs_as_a_callback_reads_after_the_write_there_too
    settled = lambda do |callbacks, named = []|
      files = { "app/controllers/copies_controller.rb" => <<~RUBY }
        class CopiesController < ActionController::Base
          def copy = @copied = @parcel

          private

          def load = @parcel = Parcel.new
        end
      RUBY
      copies = Sigfactory::Facts::Controller.new(name: "::CopiesController", actions: ["copy"], callbacks:, named:, defined: defined(files, %w[copy load]))
      verdicts(files:, controllers: [copies]).fetch("::CopiesController @parcel").settled?
    end
    load = callback("load")
    copy = callback("copy")
    assert settled.call([load])
    assert settled.call([load, copy])
    refute settled.call([copy, load])
    refute settled.call([callback("load", conditional: true), copy, load])
    assert settled.call([load, callback("copy", only: %w[other])])
    refute settled.call([load], ["copy"]), "at a time that the facts do not order"
  end

  def test_a_callback_another_condition_decides_settles_nothing
    label = verdicts.fetch("::ParcelsController @label")
    refute label.settled?
    assert_equal 13, label.line
  end

  def test_a_private_method_counts_where_every_call_of_it_follows_a_write
    assert verdicts.fetch("::ParcelsController @parcel").settled?
    files = PLAIN.merge("app/controllers/parcels_controller.rb" => PLAIN.fetch("app/controllers/parcels_controller.rb").sub("    weigh\n", "    @label.upcase\n"))
    parcel = verdicts(files:).fetch("::ParcelsController @parcel")
    refute parcel.settled?
    assert_equal "::ParcelsController#weigh is called before a write, or nothing in the class calls it", parcel.reason
  end

  # `1 + controller` runs a private coerce, before any action does.
  def test_a_private_method_that_ruby_itself_calls_can_run_before_a_write
    files = PLAIN.transform_values { _1.gsub(/\bweigh\b/, "coerce") }
    parcel = verdicts(files:).fetch("::ParcelsController @parcel")
    refute parcel.settled?
    assert_equal "Ruby itself may call ::ParcelsController#coerce, private or not, before a write", parcel.reason
  end

  # What `one ||= value` or a `for` holds may never run, so a write there
  # leaves the variable unset, and a return there ends nothing.
  def test_a_write_that_may_not_run_leaves_the_variable_unset
    settled = lambda do |line|
      text = "class Crate\n  def initialize(one, two)\n    #{line}\n  end\n  def label = @label\nend\nCrate.new(1, 2)\n"
      verdicts(files: PLAIN.merge("app/models/crate.rb" => text)).fetch("::Crate @label").settled?
    end
    write = "@label = two"

    [write, "one = [1, (#{write})]", "one = \"a \#{#{write}}\"", "one.push((#{write}))", "@one = (#{write})", "@label ||= two", "case one\n    when (#{write}) then 1\n    else @label = 1\n    end"].each { assert settled.(_1), _1 }
    ["one ||= (#{write})", "one &&= (#{write})", "@one ||= (#{write})", "@one &&= (#{write})", "$one ||= (#{write})", "one[0] ||= (#{write})", "one.a ||= (#{write})", "one&.push((#{write}))",
     "for _ in one do #{write} end", "for _ in one do return end\n    one ||= (#{write})", "defined?((#{write}))", "1 if (one)..(#{write})", "case one\n    when 1, (#{write}) then 1\n    else @label = 1\n    end"].each { refute settled.(_1), _1 }
  end

  def test_a_method_a_symbol_names_can_run_before_a_write
    parcel = verdicts(files: FILES).fetch("::ParcelsController @parcel")
    refute parcel.settled?
    assert_equal "::ParcelsController#weight_text is named by a symbol, so Rails or a send can run it before a write", parcel.reason
  end

  def test_a_private_method_called_before_the_write_keeps_nil
    draft = verdicts.fetch("::ParcelsController @draft")
    refute draft.settled?
    assert_equal "::ParcelsController#new is an action that no before_action writes it for", draft.reason
  end

  def test_a_subclass_reads_the_variable_too
    found = verdicts(controllers: controllers(PLAIN).map { _1.name == "::ReturnsController" ? _1.with(callbacks: [callback("find_courier"), callback("find_parcel", only: %w[destroy update])]) : _1 })
    parcel = found.fetch("::ParcelsController @parcel")
    refute parcel.settled?
    assert_equal ["app/controllers/returns_controller.rb", 2], [parcel.path, parcel.line]
  end

  def test_a_plain_class_needs_a_write_on_every_path_through_initialize
    text = <<~RUBY
      class Basket
        def initialize(empty)
          @count = 0
          @label ||= "new"
          return if empty
          @item = "plum"
        end

        def fill = @price = 3
      end
    RUBY
    variables = Sigfactory::Assigned.variables({ "lib/basket.rb" => text }, [], plain: true)
    assert_equal ["@count", "@label"], variables.select(&:settled?).map(&:name)
  end

  # Active Record makes a record it reads with allocate and init_with, so
  # `User.first.cache` is nil even though initialize writes @cache.
  def test_initialize_does_not_settle_a_record_that_active_record_loads
    text = <<~RUBY
      class ApplicationRecord < ActiveRecord::Base
      end
      class User < ApplicationRecord
        def initialize(*)
          super
          @cache = {}
        end
        def cache = @cache
      end
      class Tag
        def initialize = @cache = {}
        def cache = @cache
      end
    RUBY
    [{}, { models: ["User"] }].each do |models|
      found = Sigfactory::Assigned.variables({ "app/models/user.rb" => text }, [], **models)
      refute found.find { _1.owner == "::User" }.settled?
      assert found.find { _1.owner == "::Tag" }.settled?
    end
    found = Sigfactory::Assigned.variables({ "app/models/user.rb" => text.sub(" < ApplicationRecord", "") }, [], models: ["User"])
    refute found.find { _1.owner == "::User" }.settled?
    # A gem's abstract class the texts do not define, and a class of the
    # app between it and the model.
    layered = "class Layer < Gem::Record\n  def initialize(*)\n    super\n    @cache = {}\n  end\n  def cache = @cache\nend\nclass User < Layer\nend\n"
    found = Sigfactory::Assigned.variables({ "app/models/user.rb" => layered }, [], models: ["User"])
    refute found.find { _1.owner == "::Layer" }.settled?
  end

  # `@stops ||= []` reads an unset @stops only to write over it.
  def test_initialize_settles_a_read_and_so_does_a_first_read_by_or_assignment
    found = verdicts
    assert found.fetch("::Courier @route").settled?
    assert found.fetch("::Courier @stops").settled?
    leg = found.fetch("::Courier @leg")
    refute leg.settled?
    assert_equal "::Courier#leg reads it before a write", leg.reason
  end

  # A memo that only `@x ||= v` takes has no nil: the nil of the unset
  # variable is never handed on, since v takes its place at once.
  def test_a_plain_memo_that_only_or_assignment_takes_has_no_nil
    assert_equal ["@price"], settled_in_basket("def price = @price ||= 1")
  end

  # `&&=` and `+=` hand on the old value, nil included.
  def test_and_assignment_and_operator_assignment_still_read_the_old_value
    assert_empty settled_in_basket("def price = @price ||= 1\n  def double = @price &&= 2")
    assert_empty settled_in_basket("def price = @price ||= 1\n  def bump = @price += 1")
  end

  # A bare read in another method, defined?, or instance_variable_get can
  # come before the first `||=`, and sees nil.
  def test_another_read_of_a_memo_keeps_nil
    assert_empty settled_in_basket("def price = @price ||= 1\n  def show = @price.to_s")
    assert_empty settled_in_basket("def price = @price ||= 1\n  def set? = defined?(@price)")
    assert_empty settled_in_basket("def price = @price ||= 1\n  def peek = instance_variable_get(:@price)")
    assert_empty settled_in_basket("def price = @price ||= 1\n  def peek(name) = instance_variable_get(name)")
  end

  # v runs while the variable is still unset.
  def test_a_read_in_the_value_of_or_assignment_keeps_nil
    assert_empty settled_in_basket("def price = @price ||= @price.to_i")
    assert_empty settled_in_basket("def price = @price ||= base\n  def base = @price.to_i")
  end

  # The same holds in an app, where every way into a method counts.
  def test_an_app_memo_keeps_nil_where_a_text_fetches_it
    files = PLAIN.merge("lib/peek.rb" => "class Peek\n  def peek(courier) = courier.instance_variable_get(:@stops)\nend\n")
    refute verdicts(files:).fetch("::Courier @stops").settled?
  end

  def test_a_write_in_a_block_does_not_count_after_the_block
    total = verdicts.fetch("::ParcelsController @total")
    assert total.settled?
    found = verdicts(files: FILES.merge("app/controllers/parcels_controller.rb" => PARCELS.sub("    @total = 0\n", "")))
    refute found.fetch("::ParcelsController @total").settled?
  end

  def test_a_read_in_a_module_settles_nothing
    stamp = verdicts.fetch("::Depot @stamp")
    refute stamp.settled?
    assert_equal "a module reads it", stamp.reason
  end

# raise and fail end a path only as Kernel defines them: a def of the
# name in the app may return, and then the read after it can find nil.
def test_a_fail_the_app_defines_does_not_end_the_path
  text = "class Tray\n  def fail = nil\n\n  def initialize(full)\n    if full\n      @x = 1\n    else\n      fail\n    end\n  end\n\n  def value = @x\nend\n"
  refute Sigfactory::Assigned.variables({ "lib/tray.rb" => text }, [], plain: true).first.settled?
  kernel = text.sub("  def fail = nil\n\n", "")
  assert Sigfactory::Assigned.variables({ "lib/tray.rb" => kernel }, [], plain: true).first.settled?
end

  # define_method and alias_method with a string, the attribute macros,
  # and a name the text does not spell define fail as surely as a def.
  def test_a_fail_defined_without_a_def_does_not_end_the_path
    text = "class Tray\n  DEFINE\n\n  def initialize(full)\n    if full\n      @x = 1\n    else\n      fail\n    end\n  end\n\n  def value = @x\nend\n"
    ["define_method(\"fail\") { nil }", "attr_reader :fail", "attr :fail", "attr_accessor \"fail\"", "alias_method \"fail\", :to_s",
     "define_method(name) { nil }", "attr_reader name"].each do |line|
      refute Sigfactory::Assigned.variables({ "lib/tray.rb" => text.sub("DEFINE", line) }, [], plain: true).first.settled?, line
    end
    assert Sigfactory::Assigned.variables({ "lib/tray.rb" => text.sub("DEFINE", "attr_writer :fail") }, [], plain: true).first.settled?
  end

  def test_a_generated_reader_can_run_before_the_first_write
    ["attr_reader :label", "self.attr_accessor 'label'", "attr :label", "private attr_reader :label",
     "attr_reader :other, :label", "attr_reader key", "attr_reader :label if enabled"].each do |declaration|
      src = "class C; #{declaration}; def put; @label = 1; end; end"
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?, declaration
    end
    ["alias title label", "alias_method :title, :label"].each do |rename|
      src = "class C; attr_reader :label; #{rename}; def initialize; title; @label = 1; end; end"
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?, rename
    end
    early = "class C; attr_reader :label; def initialize; label; @label = 1; end; end"
    refute Sigfactory::Assigned.variables({ "c.rb" => early }, []).fetch(0).settled?
    ["def initialize; inspect_label; @label = 1; end; def inspect_label = label",
     "def initialize(value = label); @label = 1; end",
     "def initialize; hand_off(self); @label = 1; end",
     "def initialize; super; @label = 1; end"].each do |init|
      src = "class C; attr_reader :label; #{init}; end"
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?, init
    end
    child = "class C; attr_reader :label; def initialize; @label = 1; end; end; class D < C; def initialize; end; end"
    refute Sigfactory::Assigned.variables({ "c.rb" => child }, []).fetch(0).settled?
    # A def reads the variable on a subclass object as a generated reader does.
    ["def initialize; end", "def initialize(f); super() if f; end"].each do |init|
      src = "class C; def initialize; @label = 1; end; def label = @label; end; class D < C; #{init}; end"
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?, init
    end
    # A subclass's initialize that reaches the write through super on every
    # path first settles it; one that can read, hand on self, return, or
    # skip super before it does not.
    through = "class C; def initialize; @label = 1; end; def label = @label; end; class D < C; def initialize; %s; end; end"
    ["super", "@other = 2; super", "super(); @other = 2"].each do |body|
      assert Sigfactory::Assigned.variables({ "c.rb" => format(through, body) }, []).find { _1.name == "@label" }.settled?, body
    end
    ["label; super", "$seen = self; super", "return if $f; super", "super if $f", "[1].each { super }"].each do |body|
      refute Sigfactory::Assigned.variables({ "c.rb" => format(through, body) }, []).find { _1.name == "@label" }.settled?, body
    end
    # A default value runs before the body, so a read there comes first.
    ["class C; def initialize(v = leak(@label)); @label = 1; end; def label = @label; def leak(v) = v; end",
     "class C; def initialize; @label = 1; end; def label = @label; def leak(v) = v; end; class D < C; def initialize(v = leak(@label)); super(); end; end"].each do |src|
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).find { _1.name == "@label" }.settled?, src
    end
    inherited = "class C; def initialize; @label = 1; end; def label = @label; end; class D < C; end"
    assert Sigfactory::Assigned.variables({ "c.rb" => inherited }, []).fetch(0).settled?
    ["class Child < C; attr_reader :label; end", "module M; attr_reader :label; end"].each do |extra|
      src = "class C; def put; @label = 1; end; end; #{extra}"
      refute Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?
    end
  end

  # A def that initialize runs before its write sees nil there, whatever
  # way it is reached: directly, in a block, by a name, through super, or
  # on self handed on. Only a reader of another variable leaves it settled.
  def test_a_method_initialize_runs_before_the_write_can_read_nil
    box = "class Box\n  def initialize\n    @y = %s\n    @x = 1\n  end\n  def peek = @x\n  def y = @y\nend\n"
    x = ->(src) { Sigfactory::Assigned.variables({ "box.rb" => src }, []).find { _1.name == "@x" } }
    ["peek", "self.peek", "instance_exec { peek }", "tap { break peek }", "send(:peek)", "method(:peek).call",
     "instance_variable_get(:@x)", "Helper.new(self)", "instance_exec(&HOOK)",
     "self.tap { $seen = _1.peek }", "then { _1.peek }", "self.itself.peek", "self.then(&:peek)", "dup.peek"].each do |expr|
      refute x.(format(box, expr)).settled?, expr
    end
    # Kernel methods that neither yield self nor return it keep it settled.
    ["2", "puts 1", "raise ArgumentError if $stop", "format(\"%d\", 1)", "Pathname(\"a\")", "URI(\"http://shop.test\")", "p(1)", "catch(:done) { 1 }", "__dir__"].each { assert x.(format(box, _1)).settled?, _1 }
    # Self handed to one goes on, and what a library adds to Kernel is looked
    # up in method_missing where the library is not there.
    ["p(self).peek", "pp(self).peek", "catch(self) { _1.peek }", "Pathname(self)", "select { 1 }"].each { refute x.(format(box, _1)).settled?, _1 }
    # A generated reader reads through none of them either.
    made = "class Box\n  attr_reader :x\n  def initialize(size)\n    @x = %s\n  end\n  def peek = x\nend\n"
    ["Integer(size)", "Pathname(size)", "rand(size)", "Integer(size) || raise(\"no\")"].each { assert x.(format(made, _1)).settled?, _1 }
    ["Whole(size)", "p(self)", "tap { _1.x }", "Integer(x)", "puts(&HOOK)"].each { refute x.(format(made, _1)).settled?, _1 }
    refute x.(format(made, "Integer(size)") + "module Kernel\n  def Integer(_) = then { _1.x }\nend\n").settled?
    # Code whose text nothing shows may give Kernel's name another body. A
    # type counts with it, and a finding does not.
    unseen = format(made, "Integer(size)") + "ERB.new(File.read(\"a.erb\")).result\n"
    refute x.(unseen).settled?
    assert_equal [["::Box", "@x"]], Sigfactory::Assigned.built({ "box.rb" => unseen }).keys
    assert_empty Sigfactory::Assigned.built({ "box.rb" => format(made, "Integer(size)") + "module Kernel\n  def Integer(_) = then { _1.x }\nend\n" })
    missing = "class Box\n  def method_missing(*) = peek\nend\n"
    refute x.(format(box, "Pathname(\"a\")") + missing).settled?
    assert x.(format(box, "puts(\"a\")") + missing).settled?
    refute x.(format(box, "Pathname(\"a\")") + "def Pathname(_) = peek\n").settled?
    assert x.(box.sub("@x\n", "@y\n").then { format(_1, "peek") }).settled?
    sub = "class Base\n  def initialize\n    @y = peek\n  end\nend\nclass Box < Base\n  def initialize\n    super\n    @x = 1\n  end\n  def peek = @x\nend\n"
    refute x.(sub).settled?
    # A Kernel name that a text gives a method of its own is not Kernel's.
    [["puts.peek", "alias puts tap"], ["srand { _1.peek }", "module Kernel\n  def srand(*) = yield(self)\nend"],
     ["rand.peek", "class Object\n  def rand = self\nend"], ["raise.peek", "Object.send(:define_method, :raise) { |*| self }"]].each do |expr, extra|
      refute x.(format(box, expr) + extra).settled?, extra
    end
    nested = "class Box\n  def initialize\n    prepare\n    @x = 1\n  end\n  def prepare = @y = peek\n  def peek = @x\nend\n"
    refute x.(nested).settled?
    # An override in a class derived from the owner runs in its objects.
    child = "class Box\n  def initialize\n    @y = peek\n    @x = 1\n  end\n  def peek = 0\n  def x = @x\nend\nclass Lid < Box\n  def peek = @x\nend\n"
    refute x.(child).settled?
  end

  def test_a_generated_reader_keeps_an_initialized_or_unrelated_field_settled
    ["class C; attr_reader :label; def initialize; @label = 1; end; end",
     "class C; attr_reader :label; def initialize(value); @label = value; label; end; end",
     "class C; attr_writer :label; def put; @label = 1; end; end",
     "class C; def put; @label = 1; end; end; class D; attr_reader :label; end"].each do |src|
      assert Sigfactory::Assigned.variables({ "c.rb" => src }, []).fetch(0).settled?
    end
  end

  def test_allocate_can_skip_the_constructor_write
    src = 'class Hidden; attr_reader :label; def initialize; @label = "ok"; end; def read = @label; end'
    ["class Hidden; def self.blank = allocate; end", "Hidden.allocate", "Hidden.send(:allocate)",
     "class Hidden; def self.blank = public_method(:allocate).call; end",
     "class Hidden; def self.blank = Class.instance_method(:allocate).bind_call(self); end",
     "class Hidden; def self.blank = method('allocate').call; end",
     "class Hidden; class << self; alias blank allocate; end; end",
     "[Hidden].map(&:allocate)",
     "class Child < Hidden; end; Child.allocate", "klass.allocate"].each do |path|
      [true, false].each do |plain|
        refute Sigfactory::Assigned.variables({ "c.rb" => src + "; " + path }, [], plain:).fetch(0).settled?, path
      end
    end
    other = "class Other; def self.blank = allocate; end"
    assert Sigfactory::Assigned.variables({ "c.rb" => src + "; " + other }, []).fetch(0).settled?
  end

  # Psych.safe_load with the class permitted, YAML.unsafe_load, and
  # Marshal.load build an object with allocate inside the library, so the
  # text names no allocate; a reflection or an eval can do the same.
  # RevivedTest has the forms. This one checks that the texts' own classes, the
  # files the check leaves out, and a template no one parsed all reach them.
  def test_a_loader_told_to_build_a_class_of_the_texts_is_one_that_builds_any
    files = { "box.rb" => "class Box; def initialize; @x = 1; end; def v = @x; end" }
    library = Sigfactory::Assigned::UNREAD.with(plain: false, safe_yaml: true)
    settled = ->(use, others = {}, unread = []) { Sigfactory::Assigned.variables(files.merge("use.rb" => use), [], library: library.with(others:, unread:)).find { _1.owner == "::Box" }.settled? }
    assert settled.("YAML.safe_load(text, permitted_classes: [Date]); YAML.dump(text)")
    refute settled.("YAML.safe_load(text, permitted_classes: [Date, Box])")
    refute settled.("Low = Box; YAML.safe_load(text, permitted_classes: [Low])")
    refute settled.("YAML.safe_load(text, permitted_classes: [Low])", { "lib/tasks/low.rake" => "Low = Box" })
    refute settled.("1", { "lib/tasks/move.rake" => "YAML.parse(text).to_ruby" })
    refute settled.("1", { "config/box.yml" => "box: !ruby/object:Box {}\n" })
    assert settled.("1", { "config/box.yml" => "box: !ruby/symbol a\n<% 1 %>\n", "test/fixtures/boxes.yml" => "box: !ruby/object:Box {}\n" })
    refute settled.("1", {}, ["%p= Marshal.load(text)"])
    assert settled.("1", {}, ["%p Write it as YAML."])
  end

  # A template is code of the app, whether its handler gives Ruby or not.
  def test_a_template_can_build_an_object_behind_initialize
    files = { "box.rb" => "class Box; def initialize; @x = 1; end; def v = @x; end" }
    page = ->(code) { Sigfactory::Facts::Template.new(default_render: [], path: "app/views/boxes/show.html.erb", handler: "erb", format: "html", owner: nil, owners: [], rendered_by: nil, locals: nil, undeclared_locals: nil, streamed: nil, unrendered: nil, code:, unread: nil) }
    settled = ->(code, unread) { Sigfactory::Assigned.variables(files, [], templates: [page.(code)], library: Sigfactory::Assigned::UNREAD.with(plain: false, unread: [unread])).fetch(0).settled? }
    ["Box.allocate.v", "[Box].map(&name)", "Box.send(name, 1)"].each do |line|
      refute settled.(line, ""), line
      refute settled.("Box.new.v", "= #{line}\n"), line unless line.include?("&name")
    end
    assert settled.("Box.new.v", "p Please send(1) and allocate it.\n= Box.new.try(:v)\n= list.include?(request.method)\n")
  end

  # A method runs by a computed name through more than a send, and may be
  # allocate, or one that hands allocate on for a caller that names new.
  def test_a_computed_name_counts_however_it_is_called
    files = { "crate.rb" => "class Crate; def initialize; @x = 1; end; def v = @x; end",
              "loader.rb" => "class Loader; def self.load(records, direction) = records.public_send(direction); def first = Loader.load(Crate, :new); end" }
    settled = ->(use) { booted(files.merge("use.rb" => use)).find { _1.owner == "::Crate" }.settled? }
    ["[Crate].map(&name)", "[Crate].map(&(\"allo\" + \"cate\").to_sym)", "[Crate].map(&@block)", "[Crate].map(&:send)", "def go(list, name) = list.map(&name)", "def go(list, &block); block = name; list.map(&block); end",
     "fold = name; [Crate].map(&fold)", "MAKE = name.to_sym; [Crate].map(&MAKE)", "MAKE = proc { 1 }; MAKE = :allocate; [Crate].map(&MAKE)", "Object.const_set(name, x); [Crate].map(&MAKE)",
     "def proc(name) = name.to_sym; [Crate].map(&proc(\"allo\" + \"cate\"))", "name.to_sym.to_proc.call(Crate)", "[Loader, Crate].inject(name)", "list.reduce(1, name)", "list.reduce(1, name) { nil }", "[Loader, Crate].inject(name, &nil)", "Loader.new.class.to_enum(name, Crate, how).first",
     "class Low; delegate name, to: :up; end", "class Low; delegate(*names, to: :up); end", "class Low; def_delegators :up, :size, name; end", "class Low; instance_delegate name => :up; end", "class Low; delegate :send, to: :up, prefix: true; end",
     "up.method(:public_send).call(name, Crate)", "class Low; alias go send; end", "class Low; alias_method :go, :public_send; end", "ERB.new(code).result", "Loader.new.class.send(\"lo\#{key}\", Crate, how)"].each { refute settled.(_1), _1 }
    ["[Crate].map(&:new)", "def go(list, &block) = list.map(&block)", "def go(list, &) = list.map(&)", "def go(list, &block) = list.map(&block || MAKE)\nMAKE = proc { 1 }", "make = ->(kind) { kind.new }; [Crate].map(&make)",
     "[Crate].map(&method(:make))", "[Crate].map(&(short ? nil : proc { 1 }))", "list.define(:go) { |&body| run(&body) }", "[1].inject(:+)", "[1].reduce(line) { |all, one| all + one }", "list.each.to_enum(:each_slice, 2)", "list.to_enum",
     "class Low; delegate :size, \"count\", to: :up, prefix: name; end", "class Low; delegate(*%i[size count], to: :up); end", "class Low; def_delegator :@up, :size, :count; end", "request.method", "alias go run", "ERB.new(\"<%= 1 %>\").result",
     "record.send(\"at_\#{key}\", 1)"].each { assert settled.(_1), _1 }
  end

  # Time.at, Hash[], and Date.today build an object of the class they are
  # called on and never run its initialize. A library's class may do so too.
  def test_a_superclass_can_build_the_object_without_initialize
    body = "def initialize; @x = 1; end; def v = @x; end"
    settled = ->(text) { Sigfactory::Assigned.variables({ "box.rb" => text }, [], plain: true).fetch(0).settled? }
    ["class Box < Time; #{body}", "class Box < ::Hash; #{body}", "class Up < Date; end; class Box < Up; #{body}", "class Box < Gem::Base; #{body}",
     "Base = Time; class Box < Base; #{body}", "class Box < Class.new(Time); #{body}", "class Box < Data.define(:a); #{body}", "class Time; #{body}",
     "Box = Class.new(Time); class Box; #{body}", "Box ||= Class.new(Hash) { }; class Box; #{body}", "Box = Time; class Box; #{body}", "Up = Class.new(Array); class Box < Up; #{body}",
     "module M; Box = Class.new(Time); class Box; #{body}; end"].each { refute settled.(_1), _1 }
    ["class Box; #{body}", "class Box < Object; #{body}", "class Up < StandardError; end; class Box < Up; #{body}", "class Box < Struct.new(:a, :b); #{body}", "class Box < ActiveJob::Base; #{body}",
     "Box = Struct.new(:a); class Box; #{body}", "Box = Class.new; class Box; #{body}", "Box = Class.new(StandardError); class Box; #{body}",
     "module M; class Time; end; class Box < Time; #{body}; end", "class Box; #{body}; class Low < Time; end"].each { assert settled.(_1), _1 }
  end

  # Only a program that names none of them settles a read by initialize.
  def test_a_loader_or_reflection_can_skip_the_constructor_write
    src = "class Box; def initialize; @x = 1; end; def v = @x; end"
    assert Sigfactory::Assigned.variables({ "box.rb" => src }, [], plain: true).fetch(0).settled?
    ['Psych.safe_load("--- !ruby/object:Box {}", permitted_classes: [Box])',
     'YAML.unsafe_load(text)', "Marshal.load(bytes)", "::Psych.load(text)", "Oj.load(text)",
     "box.remove_instance_variable(:@x)",
     "eval(code)", "Box.class_eval(code)", "Other.class_eval('def self.make = Box.allocate')",
     "Box.define_method(:reset) { @x = nil }", "Box.prepend(mod)", "Skip.prepend_features(Box)", "module Skip; def self.go = prepend_features(Box); end", "Skip.send(:append_features, Box)", "Skip.append_features(klass)", "Loader.new.class.try(\"lo\" + \"ad\", Box, name)", "Box.try(name)", "Box.try(:prepend, Mod)", "Skip.method(:prepend_features).call(Box)", "[Box].each { Skip.send(:prepend_features, _1) }", "klass.prepend", 'klass.prepend("a", Mod)', 'klass.include("Mod")',
     'Box.prepend("Mod")', 'class Box; prepend "Mod"; end', 'class Module; def prepend(n) = super(Object.const_get(n)); end; to.prepend("Mod")',
     'class Module; alias prepend by_name; end; to.prepend("Mod")', 'Module.define_method(:prepend) { }; to.prepend("Mod")',
     'class Mixer < SimpleDelegator; def method_missing(m, *a) = super(m, *a.map { Object.const_get(_1) }); end; to.prepend("Mod")',
     'module Names; refine(Module) { def prepend(n) = super(Object.const_get(n)) }; end; to.prepend("Mod")', "Box.include(mod)",
     "Box.send(name)", "Box.public_send(name, :x)", "Box.method(name).call", "class Other; def self.go(name) = send(name); end", "class Other; def go(name) = list.each { send(name) }; end",
     "Box.send(:prepend, Mod)", "Box.send(:public_send, :prepend, Mod)", "Box.method(:prepend).call(Mod)", "[Box, Mod].reduce(:prepend)", "[Mod].reduce(Box, :prepend) { nil }", "[Box, Mod].reduce(:prepend, &nil)", "[Box, Mod].reduce(&:prepend)",
     "Box.send(:define_method, :initialize) { }", "Box.send(:remove_method, :initialize)", "Class.new(Box) { def initialize = nil }", "Kid = Class.new(Box); class Kid; def initialize = nil; end",
     "class Object; def make(name) = send(name); end", "class Module; def make(name) = send(name); end", "class BasicObject; def make(name) = __send__(name); end",
     "class Meta < Module; def make(name) = send(name); end", "Maker = Class; Maker.new(Box) { def initialize = nil }", "Class.send(:new, Box) { def initialize = nil }",
     "Class.then { |maker| maker.new(Box) }", "class Class; end; Class.new(Box) { def initialize = nil }",
     "Kid = Class.new(Box); Kid.class_eval { def initialize = nil }", "Kid = Class.new(Box); Kid.define_method(:initialize) { }", "Kid = Box; Low = Kid; Low.class_eval { def initialize = nil }",
     "Object.const_set(:Kid, Class.new(Box)); Kid.prepend(Mod)", "Object.const_set(name, Class.new(Box)); Kid.prepend(Mod)", "Kid, other = pair; Kid.prepend(Mod)",
     "Box.class.new(Box) { def initialize = nil }", "Box.class.new(Box, &body)", "maker.new(Box) { def initialize = nil }",
     "Class.new(Box, &body)", "module M; end; M::Kid = Class.new(Box); class M::Kid; def initialize = nil; end", "Kid ||= Class.new(Box); class Kid; end",
     "Kid, other = Class.new(Box), 1; class Kid; end", "Object.const_set(:Kid, Class.new(Box)); class Kid; end", "Object.const_set(name, Class.new(Box)); class Kid; end",
     "kid = Class.new(Box); Kid = kid; class Kid; end", "Kid = Box.dup; class Kid; end", "Kid = Box; class Kid; end",
     "class Other; def go(name); list = []; def list.each = yield; list.each { send(name) }; end; end",
     "class Other; def go(name); list = []; class << list; def each = yield; end; list.each { send(name) }; end; end",
     "Class.new(base) { def initialize = nil }", "class Box; def fill(name, key) = send(name, key); end", "class Box; def fill(*all) = send(*all); end", "class Box; def handle(name) = method(name); end",
     'class Box; def fill(key) = send("#{key}variable", :@x); end', "span.public_send(unit).to_s", "class Box; def ago = v; end; span.public_send(unit).ago",
     "Class.new(Box).prepend(Mod)", "class Class; end; Class.new.prepend(Mod)", "class Array; end; class Other; def go(name) = [1].each { send(name) }; end",
     "Array.prepend(Mod); class Other; def go(name) = [1].each { send(name) }; end", "class Other; def go(name); list = []; list = other; list.each { send(name) }; end; end",
     "after_create { |record, other| record.send(name) }", "after_create { |record| record = Box; record.send(name) }", "def after_create = yield(Box); after_create { |record| record.send(name) }",
     "ActiveSupport.on_load(:active_record) { prepend Mod }", 'Rails.autoloaders.main.on_load("Other") { |made, path| made.prepend(Mod) }',
     'Rails.autoloaders.main.on_load("Box") { it.prepend(Mod) }', 'loader.on_load("Other") { it.prepend(Mod) }',
     "class Link; def self.go(on, name) = on.send(name); end; Link.go(Box, :new)",
     "class Box; def init_with(coder) = nil; end", "class Box; def marshal_load(data) = nil; end",
     "Box.class_eval { def initialize = nil }", "Box.singleton_class.prepend(Mod)",
     "module M; def self.included(base) = nil; end; class Box; include M; end",
     "module M; included { attr_reader :y }; end; class Box; include M; end",
     "module M; def initialize = nil; end; class Box; include M; end",
     "class Box; include Rails.application.routes.url_helpers; end",
     "class Box; prepend Comparable; end", "klass.class_eval { }", "class Box; alias_method :initialize, :v; end",
     "class Box; alias initialize v; end", "class Box; remove_method(name); end",
     "class Box; def"].each do |line|
      [true, false].each do |plain|
        found = Sigfactory::Assigned.variables({ "box.rb" => src, "use.rb" => line }, [], plain:)
        refute found.find { _1.owner == "::Box" }.settled?, line
      end
    end
    # A write by reflection is for the variable-set analysis to type. A
    # library class reopened, a module of the texts with no initialize or
    # hook, and Comparable reach no Box built without initialize.
    ["Box.new.v", "Box.send(:new).v", "Box.try(:new).v", "box.try { v }", "Box.try(:size)", "JSON.parse(text)", "Object.const_get(:Box)", "box.instance_exec { @y = 2 }", "box.instance_eval('@y = 2')", "class Other; def go(name) = send(name); end",
     "class Other; def go(name) = [1].each { send(name) }; end", "class Other; def go(name); list = []; list.each { send(name) }; end; end",
     "Box.send(:new)", "Other.send(:prepend, Mod)", "Class.new(Other) { def initialize = nil }", "Class.new(Box) { def w = v }", "Class.new.include(Mod)",
     'class Box; def fill(key, value) = send("#{key}=", value); end', "span.public_send(unit).ago", "class Box; class << self; include Mod; end; end",
     "Module.new { extend Mod }", "after_create { |record| keys.map { |key| record.public_send(key) } }", 'Rails.autoloaders.main.on_load("Other") { it.prepend(Mod) }',
     "Box.is_a?(Class)", "case value when Class then 1 end", "value.class == Class", "Class.new(StandardError)", "class Low < Other; def make(name) = send(name); end",
     "Kid = Class.new(Other); Kid.class_eval { def initialize = nil }", "Kid = Other; Other = Kid; Kid.prepend(Mod)", "LIST = [1]; LIST.extend(Mod)", "class Other; def copy(&body) = self.class.new(value, &body); end",
     "Kid = Class.new(Other); class Kid; end", "Kid = Struct.new(:a); class Kid; end", "Kid = Class.new(Box)", "Kid = [1]; class Lid; end",
     "Other.class_eval { def initialize = nil }", "Other.singleton_class.prepend(Mod)", "Skip.prepend_features(Other)", "module Skip; def self.go = append_features(Other); end",
     "module M; def helper = 1; end; class Box; include M; end", "class Box; include Comparable; end",
     'url.prepend("https://")', '@url&.prepend("#{scheme}://")',
     "class Other; def marshal_load(data) = nil; end", "class Box; alias_method :heading, :v; alias label v; end"].each do |line|
      assert Sigfactory::Assigned.variables({ "box.rb" => src, "use.rb" => line }, [], plain: true).find { _1.owner == "::Box" }.settled?, line
    end
  end

  # A reader that Ruby writes gives no nil where every class below runs the
  # `initialize` that writes the variable ahead of all else. The type of the
  # variable keeps its nil, since that asks for more.
  # A method that initialize calls is read whole, though a reader gives the
  # variable, where no other method can answer in its place.
  def test_a_method_that_initialize_calls_is_read_for_an_early_read
    built = lambda do |body, rest = "", owner: "Page", others: {}|
      text = "class #{owner}\n  attr_reader :words\n  def initialize(text)\n    @words = parse(text)\n  end\n  def count = words.size\n#{body}\nend\n#{rest}"
      Sigfactory::Assigned.built({ "page.rb" => text }, library: Sigfactory::Assigned::UNREAD.with(others:)).keys.any? { _1.last == "@words" }
    end
    plain = "def parse(text) = tidy(text).split\ndef tidy(text) = text.strip"
    apart = "class Other\n  attr_reader :parse\n  def tidy(text) = nil\n  def self.parse(text) = nil\nend\n"
    assert built.(plain)
    assert built.(plain, apart)
    assert built.(plain, "module Admin\n  class Other\n    attr_reader :parse\n  end\nend\n", owner: "Admin::Page")
    assert built.(plain, "class Low < Page\n  def tidy(text) = text.strip.downcase\nend\n")
    assert built.("def parse(text) = self.class.cut(text)\ndef self.cut(text) = text.split")

    ["def parse(text) = text.split.first(count)", "def parse(text, most = count) = text.split.first(most)", "def parse(text, most: @words.size) = text.split.first(most)",
     "def parse(text) = [text].map { |one, most = count| one[0, most] }", "def parse(text) = ->(one, most = count) { one[0, most] }.call(text)",
     "def parse(text) = cut(text)\ndef cut(text, most = count) = text[0, most]",
     "def parse(text) = text.split\ndef loud(text) = text.split.first(count)\nalias parse loud",
     "def parse(text) = text.split\ndef loud(text) = text.split.first(count)\nalias_method :parse, :loud",
     "def parse(text) = text.split\ndefine_method(:parse) { |text| text.split.first(count) }"].each { refute built.(_1), _1 }
    loud = "module Loud\n  def tidy(text) = super.first(count)\nend\n"
    ["#{loud}class Low < Page\n  include Loud\nend\n", "#{loud}Page.prepend(Loud)\n", "class Low < Page\n  def tidy(text) = text.first(count)\nend\n",
     "class Low < Page\n  attr_reader :tidy\nend\n"].each { refute built.(plain, _1), _1 }
    # A file that the check leaves out.
    assert built.(plain, others: { "lib/other.rb" => "class Other\n  def cut(text) = nil\nend\n" })
    refute built.(plain, "class Low < Page\n  include Loud\nend\n", others: { "lib/loud.rb" => loud })
    refute built.(plain, others: { "lib/low.rb" => "class Low < Page\n  def tidy(text) = text.first(count)\nend\n" })
    refute built.(plain, others: { "config/initializers/page.rb" => "Rails.application.config.to_prepare do\n  Page.class_eval do\n    def tidy(text) = text.first(count)\n  end\nend\n" })
    refute built.("def parse(text) = first(text)\ndef first(text) = text.split\ndef each = @words.each", "class Low < Page\n  include Enumerable\nend\n")
  end

  def test_a_class_below_that_calls_super_first_leaves_the_variable_built
    built = lambda do |low, body = "@lines = []", rest: "", head: "def initialize"|
      text = "class Other; def go(name) = public_send(name); end; class Cart; attr_reader :lines; #{head}; #{body}; end; #{rest}; end; #{low}"
      Sigfactory::Assigned.built({ "cart.rb" => text }).keys.any? { _1.last == "@lines" }
    end
    low = ->(body, name = "initialize", rest: "") { "class Low < Cart; def #{name}; #{body}; @size = 1; end; #{rest}; end" }
    [low.("super"), low.("super()"), low.("super(size: 1)", "initialize(size)"), "class Low < Cart; end", ""].each { assert built.(_1), _1 }
    [low.("puts lines; super"), low.("super(lines)"), low.("super if go?"), low.("super", "initialize(all = lines)"), low.("self.lines; super()"), low.("")].each { refute built.(_1), _1 }
    refute built.(low.("super"), "prepare; @lines = []", rest: "def prepare = lines.size")
    refute built.(low.("super", rest: "def prepare = lines.size"), "prepare; @lines = []", rest: "def prepare = nil")
    refute built.(low.("super"), head: "def initialize(all = lines)")
    refute built.(low.("super { |cart| cart.lines }"), "yield self; @lines = []")
  end

  LINK = "class Link; def self.go(on, name, size) = on.public_send(name, size); end; "

  # The variables in a booted app of which no library calls a method that these
  # texts give a name to.
  def booted(files, **)
    callers = Sigfactory::GivenNames.asked(files.values).to_h { [_1, []] }
    Sigfactory::Assigned.variables(files, [], library: Sigfactory::Assigned::UNREAD.with(plain: false, callers:, **))
  end

  # What a booted app says of its libraries settles a load hook's class and
  # a load of YAML. Its own texts are then all of its code, so a class
  # method's callers give every name a parameter of it holds, as long as no
  # text hands the class on.
  def test_a_booted_app_shows_more_of_its_objects_built_with_new
    src = "class Box; def initialize; @x = 1; end; def v = @x; end"
    library = Sigfactory::Assigned::Library.new(hooks: { "active_record" => "ActiveRecord::Base", "own" => "Box" }, safe_yaml: true, plain: false, unread: ["<%= link_to box.name %>"], others: {}, callers: { "Link.go" => [] })
    settled = ->(line, library) { Sigfactory::Assigned.variables({ "box.rb" => src, "use.rb" => line }, [], library:).find { _1.owner == "::Box" }.settled? }
    ["ActiveSupport.on_load(:active_record) { prepend Mod }", "YAML.load_file(path)", "#{LINK}Link.go(rows, :first, 1); Link.go(rows, :last, 2)",
     "class Link; class << self; def w = 1; end; end; #{LINK}Link.go(rows, :first, 1)", "#{LINK}Link.go(rows, :first, 1); Link.go(rows)"].each do |line|
      assert settled.call(line, library), line
      refute settled.call(line, library.with(hooks: {}, safe_yaml: false, plain: true)), line
    end
    ["ActiveSupport.on_load(:own) { prepend Mod }", "ActiveSupport.on_load(:other) { prepend Mod }", "ActiveSupport.on_load(:active_record, yield: true) { prepend Mod }",
     "ActiveSupport.run_load_hooks(:active_record, Box); ActiveSupport.on_load(:active_record) { prepend Mod }",
     "#{LINK}Link.go(rows, 'first', 1)",
     "YAML.load(text, permitted_classes: [Box])", "#{LINK}Link.go(rows, name, 1)", LINK, "#{LINK}Link.go(rows, :first, 1); Link.go(*all)", "#{LINK}Link.go(Box, :prepend, Mod)",
     "#{LINK}Link.go(rows, :first, 1); hand(Link)", "#{LINK}Link.go(rows, :first, 1); Link.send(:go, *all)", "#{LINK}Link.go(rows, :first, 1); Link.method(:go)",
     "#{LINK}Link.go(rows, :first, 1); hand('Link')", "#{LINK}Link.go(rows, :first, 1); hand(name.constantize)", "#{LINK}Link.go(rows, :first, 1); class Kid < Link; end",
     "#{LINK}Link.go(rows, :first, 1); class Link; def self.me = hand(self); end", "#{LINK}Link.go(rows, :first, 1); class Link; def me = hand(self.class); end",
     "#{LINK}Link.go(rows, :first, 1); class Link; class << self; def me = self; end; end", "#{LINK}Link.go(rows, :first, 1); class Link; extend Mod; end",
     "#{LINK.sub("Link;", "Link < Base;")}Link.go(rows, :first, 1)", "#{LINK.sub("self.go", "go")}Link.new.go(rows, :first, 1)",
     "class Link; def self.go(on, name) = (name = other; on.send(name)); end; Link.go(rows, :first)", "#{LINK}Link.go(rows, :first, 1); Link.go(...)",
     "#{LINK}Link.go(rows, :first, 1); def Link.last = go(rows, name, 1)",
     "#{LINK}Link.go(rows, :first, 1); def Link.last = hand(self)", "#{LINK}Link.go(rows, :first, 1); class << Link; def me = hand(self); end",
     "#{LINK}Link.go(rows, :first, 1); class Link; def self.me(&) = instance_exec(&); end; Link.me { hand(self) }", "#{LINK}Link.go(rows, :first, 1); class Link; def self.me = [itself]; end",
     "#{LINK}Link.go(rows, :first, 1); Other = Link"].each do |line|
      refute settled.call(line, library), line
    end
  end

  # An initializer, a Rake task, or a script the check leaves out can call the
  # method too, hand its class on, or ask an error for the object.
  def test_a_file_the_check_leaves_out_is_read_for_its_callers
    box = "class Box; def initialize; @x = 1; end; def v = @x; end"
    settled = ->(use, others) { booted({ "box.rb" => box, "use.rb" => use }, others:).fetch(0).settled? }
    named = "#{LINK}Link.go(rows, :first, 1)"
    ["Link.go(rows, :last, 1)", "load path", "Base.descendants.each(&:reset); hand(Base)", "execute :docker, :go", "x = 1"].each { assert settled.call(named, { "lib/tasks/a.rake" => _1 }), _1 }
    ["task(:a) { Link.go(Box, %w[al locate].join, 1) }", "hand(Link)", "Link.send(how, Box)", "Object.descendants.each { it.go(Box, name, 1) }",
     "Base = Object; Base.subclasses.each { it.go(Box, name, 1) }", "ObjectSpace.each_object(Class) { it.go(Box, name, 1) }", "Link.class_eval { go(Box, name, 1) }",
     "class Link; go(Box, name, 1); end", "link.class.then { hand(:go) }", "hand(:go, 'Link.new')", "Link.w; hand(:go)", "Link.go(rows, name, 1", "Link.descendants.each { it.go(Box, name, 1) }"].each { refute settled.call(named, { "lib/tasks/a.rake" => _1 }), _1 }

    # The same where the check reads the script, as it reads a test.
    checked = ->(path, text) { booted({ "box.rb" => box, "use.rb" => named, path => text }, others: {}).find { _1.owner == "::Box" }.settled? }
    ["execute :docker, :go", "Base.descendants.each(&:reset); hand(Base)"].each { |text| ["bin/load", "test/a_test.rb"].each { assert checked.call(_1, text), text } }
    ["Link.send(how, Box)", "hand(:go, 'Link.new')"].each { |text| ["bin/load", "test/a_test.rb"].each { refute checked.call(_1, text), text } }

    timed = "length.public_send(unit).ago"
    assert settled.call(timed, { "config/a.rb" => "x = 1" })
    ["error.receiver", "error.public_send(:receiver)", "class Object; def ago = self; end", "def method_missing(*) = self"].each { refute settled.call(timed, { "config/a.rb" => _1 }), _1 }
    refute settled.call("#{timed}; error.receiver", {})
  end

  # A file the check leaves out can build an object behind initialize, or
  # change a class, as directly as a checked one. A test runs in no app.
  def test_a_file_the_check_leaves_out_is_read_for_what_it_does_itself
    box = "class Box; def initialize; @x = 1; end; def v = @x; end"
    settled = ->(text, path = "config/initializers/a.rb") { Sigfactory::Assigned.variables({ "box.rb" => box }, [], library: Sigfactory::Assigned::UNREAD.with(plain: false, others: { path => text })).fetch(0).settled? }
    direct = ["Box.allocate", "Box.class_eval { def initialize; end }", "Class.new(Box) { def initialize; end }", "Box.prepend(Skip)", "class Box; def initialize; end; prepend Skip; end",
              "Kid = Box; class Kid; def initialize; end; end", "eval(code)", "Marshal.load(data)", "YAML.load_stream(file) { |it| it }", "box.remove_instance_variable(:@x)", "on.send(name, 1)"]
    direct.each do |text|
      refute settled.call(text), text
      refute settled.call("task(:a) { #{text} }", "lib/tasks/a.rake"), text unless text.include?("class ")
      assert settled.call(text, "test/a_test.rb"), text unless text.include?("eval(code)")
    end
    ["include FileUtils", "extend Rake::DSL", "bind 'tcp://0.0.0.0:3000'", "bind \"tcp://0.0.0.0:\#{port}\"", "port.define_singleton_method(:to_s) { '80' }", "old.settings = old.send(\"old_\#{key}\")",
     "class << Rails.application; def domain = 'example.com'; end"].each { assert settled.call(_1), _1 }
    ["on.include(Skip)", "def go = extend(Skip)", "bind box", "on.define_singleton_method(:allocate) { }", "on.define_singleton_method(name) { }", "on.define_singleton_method(:a) { @x = nil }",
     "on.define_singleton_method(:a, &b)", "on.send(\"\#{key}\", 1)", "on.send(\"al\#{key}\")", "on.send(\"remove_instance_\#{key}\", :@x)"].each { refute settled.call(_1), _1 }
  end

  # Ruby calls a hook with a name no text spells, and asks a class for a
  # conversion or an answer by itself. It calls load for no one.
  def test_a_method_ruby_calls_by_itself_gives_no_names
    box = "class Box; def initialize; @x = 1; end; def v = @x; end"
    settled = ->(name) { booted({ "box.rb" => box, "use.rb" => "class Link; def self.#{name}(name) = Box.public_send(name); end; Link.#{name}(:new)" }).fetch(0).settled? }
    %w[load fetch_by build].each { assert settled.call(_1), _1 }
    %w[method_added singleton_method_added method_removed method_undefined singleton_method_removed singleton_method_undefined inherited included extended prepended append_features
       const_added const_missing method_missing respond_to_missing? respond_to? coerce to_proc to_str inspect new name hash exception call _load require].each { refute settled.call(_1), _1 }
  end

  # A template sigfactory reads no Ruby of can call the method too.
  def test_a_template_with_no_ruby_read_keeps_a_name_open_where_it_may_call_the_method
    files = { "box.rb" => "class Box; def initialize; @x = 1; end; def v = @x; end", "use.rb" => "#{LINK}Link.go(rows, :first, 1)" }
    settled = ->(text) { booted(files, unread: [text]).fetch(0).settled? }
    assert settled.call("<%= link_to 'x', path, class: 'going' %>")
    ["<%= Link.go(@rows, params[:by], 1) %>", "<%= params[:kind].constantize.new %>", "<%= @link.class.go(1) %>"].each { refute settled.call(_1), _1 }
  end

  # Psych 4 made YAML.load a safe load. The lock can name an older one.
  def test_which_psych_loads_yaml_safely
    lock = "GEM\n  specs:\n    psych (5.2.1)\n      date\n"
    assert Sigfactory::Assigned.safe_yaml?("3.4", lock)
    assert Sigfactory::Assigned.safe_yaml?("4.0", "GEM\n  specs:\n    rake (13.0)\n")
    refute Sigfactory::Assigned.safe_yaml?("3.4", lock.sub("5.2.1", "3.3.2"))
    refute Sigfactory::Assigned.safe_yaml?("3.0", "GEM\n")
    refute Sigfactory::Assigned.safe_yaml?("3.4", nil)
  end
end
