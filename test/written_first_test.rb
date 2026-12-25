# frozen_string_literal: true

require "test_helper"
require "sigfactory/written_first"
require "sigfactory/void_results"
require "sigfactory/redefined"
require "sigfactory/receivers"

# Whether every read of a variable on a controller comes after the write of
# a before_action, on an invented controller whose callback a concern
# brings: the shape that holds, and one change at a time that breaks it or
# that must not.
class WrittenFirstTest < Minitest::Test
  SCOPED = <<~RUBY
    module OrderScoped
      extend ActiveSupport::Concern

      included do
        before_action :set_order
      end

      private

      def set_order
        @order = Order.find(params[:order_id])
      end

      def ensure_open
        head :forbidden unless @order.open?
      end
    end
  RUBY

  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      include OrderScoped
      before_action :ensure_open, only: :update

      def show
        weigh
      end

      def update
        @order.update(params[:order])
      end

      private

      def weigh
        @order.weight
      end
    end
  RUBY

  PRIVATE = %w[set_order ensure_open weigh].freeze

  CALLBACKS = [["set_order", nil, [], false], ["ensure_open", ["update"], [], false]].freeze

  def test_a_variable_that_a_callback_of_a_concern_writes_first_holds
    assert_nil reason
  end

  def test_code_that_cannot_reach_the_controller_changes_nothing
    {
      "a computed name on a record" => "class Order < ApplicationRecord\n  def copy(other, name) = other.send(name, public_send(name))\nend",
      "a call of the action's name on a record" => "class Order < ApplicationRecord\n  def touch(line)\n    line.update(1)\n    line.show\n  end\nend",
      "a copy handed to a block" => "class Order < ApplicationRecord\n  def again(name) = parcel.dup.tap { |copy| copy.send(name) }\nend",
      "a class method that skips a callback" => "module Open\n  extend ActiveSupport::Concern\n  class_methods do\n    def allow_everyone = skip_before_action(:authenticate)\n  end\nend\nclass HomeController < ApplicationController\n  include Open\n  allow_everyone\nend",
      "a symbol of the name on another class" => "class Order < ApplicationRecord\n  after_save :weigh\n  def weigh = 1\nend"
    }.each { |what, text| assert_nil reason("app/models/more.rb" => text), what }
    assert_nil reason("config/initializers/storage.rb" => "Rails.application.config.to_prepare do\n  [StorageController].each { |one| one.before_action :authenticate }\nend"), "a callback that the boot adds"
    assert_nil reason("config/routes.rb" => "Rails.application.routes.draw { resources :weigh }"), "a route of the name"
  end

  def test_a_way_to_a_read_ahead_of_the_write_is_seen
    {
      "a handler of an error" => "rescue_from(KeyError) { @order.close }",
      "a handler by name" => "rescue_from KeyError, with: :weigh",
      "a callback after the action" => "after_action :weigh",
      "a helper method" => "helper_method :weigh",
      "a public method that is no action" => "public def weight = @order.weight",
      "a generated reader" => "attr_reader :order",
      "a computed call on self" => "def index = send(params[:name])",
      "a string that is run" => "def index = instance_eval(params[:code])",
      "an action that calls another" => "def index = update",
      "a controller that is handed on" => "def index = Report.new(self).print",
      "a def that picks the action" => "def method_for_action(name) = \"show\"",
      "a callback dropped while an action runs" => "def index = self.class.skip_before_action(:set_order)",
      "a chain changed" => "def index = _process_action_callbacks.clear",
      "a variable taken away" => "def index = remove_instance_variable(:@order)"
    }.each do |what, line|
      refute_nil reason("app/controllers/parcels_controller.rb" => PARCELS.sub("  def show", "  #{line}\n\n  def show"), actions: %w[show update index]), what
    end
  end

  def test_code_elsewhere_that_reaches_the_controller_is_seen
    {
      "a class that inherits and calls the action" => "class SmallController < ParcelsController\n  def small = show\nend",
      "a block on the class" => "ParcelsController.class_eval { around_action { @order.close } }",
      "a method object" => "class Probe\n  def run(controller) = controller.method(:show).call\nend",
      "a callback dropped later" => "class Probe\n  def run = ParcelsController.skip_before_action(:set_order)\nend",
      "a class method that drops one, called later" => "module Open\n  def self.free(one) = one.skip_before_action(:set_order)\nend\nclass Probe\n  def run(one) = Open.free(one)\nend"
    }.each { |what, text| refute_nil reason("app/models/more.rb" => text), what }
  end

  def test_the_order_and_the_conditions_of_the_callbacks_count
    set, open = CALLBACKS
    refute_nil reason(callbacks: [open, set]), "a read ahead of the write"
    refute_nil reason(callbacks: [["set_order", nil, [], true], open]), "a write with a condition"
    refute_nil reason(callbacks: [["set_order", ["update"], [], false], open]), "a write for one action"
    refute_nil reason(callbacks: [["set_order", nil, ["show"], false], open]), "a write but for one action"
    refute_nil reason(callbacks: [["set_order", nil, ["other"], false], ["ensure_open", nil, ["other"], false]]), "an action that only a template makes"
    refute_nil reason(callbacks: [open]), "no write at all"
    refute_nil reason("app/controllers/concerns/order_scoped.rb" => SCOPED.sub("@order = ", "return if params[:all]\n    @order = ")), "a write that can be passed over"
    assert_nil reason("app/controllers/concerns/order_scoped.rb" => SCOPED.sub("@order = Order.find(params[:order_id])", "params[:all] ? redirect_to(\"/\") : (@order = Order.first)")), "one that ends the request instead"
  end

  # A public method that a macro names runs in a second way.
  def test_an_action_that_a_macro_runs_as_well
    set, open = CALLBACKS
    show = ["show", nil, [], false]
    refute_nil reason(callbacks: [show, set, open]), "ahead of the write"
    refute_nil reason(callbacks: [["set_order", nil, [], true], show, set, open]), "after a write with a condition"
    assert_nil reason(callbacks: [set, show, open]), "after the write"
    refute_nil reason(named: ["show"]), "at a time that the facts do not order"
  end

  # The booted app says what a macro did in a body that it loaded, and
  # nothing of a class made later or of a file loaded later.
  def test_a_macro_that_the_boot_did_not_run
    skip = "skip_before_action :set_order"
    { "app/models/more.rb" => ["class More\n  def self.small = Class.new(ParcelsController) { #{skip} }\nend\n", "class More\n  SMALL = -> { Class.new(ParcelsController) { #{skip} } }\nend\n",
                               "class More\n  def run = ParcelsController._process_action_callbacks = nil\nend\n", "class More\n  def run = ParcelsController.__callbacks = {}\nend\n", "class More\n  def run = ParcelsController.__callbacks ||= {}\nend\n"],
      "lib/late.rb" => ["class ParcelsController\n  #{skip}\nend\n", "ParcelsController.class_eval { #{skip} }\n"] }.each do |path, texts|
      texts.each { refute_nil reason(path => _1), _1 }
    end
    ["class OtherController < ApplicationController\n  #{skip}\nend\n", "class OtherController < ApplicationController\n  with_options(only: :a) { #{skip} }\nend\n", "module Other\n  included { #{skip} }\nend\n"].each { assert_nil reason("app/controllers/other_controller.rb" => _1), _1 }
    assert_nil reason("test/more_test.rb" => "class MoreTest\n  one = Class.new(ParcelsController) { #{skip} }\nend\n")
  end

  def test_the_classes_that_hand_a_call_on
    { "class A < SimpleDelegator\nend" => ["::A"], "module B\n  class A < DelegateClass(C)\n  end\nend" => ["::B::A"], "class A\n  delegate_missing_to :b\nend" => ["::A"], "A = DelegateClass(B)" => [nil], "D = SimpleDelegator" => [nil], "class A < B\nend" => [] }
      .each { |text, names| assert_equal names, Sigfactory::WrittenFirst.handing(text), text }
  end

  def test_a_def_that_other_code_may_replace_writes_nothing
    line = SCOPED.lines.index { _1.include?("def set_order") } + 1
    refute_nil reason(replaced: Set[["app/controllers/concerns/order_scoped.rb", line]])
  end

  # Guarded takes the callbacks of an action for its only way in where this
  # says so.
  def test_the_ways_into_a_def_that_the_booted_app_shows
    ways = ->(name = :update, **given) { rules(**given).known_ways?("::ParcelsController", name, "@order") }
    %i[show update weigh ensure_open].each { |name| assert ways.(name), name }
    refute ways.(:missing)
    refute rules.known_ways?("::OtherController", :show, "@order")
    more = ->(line) { PARCELS.sub("  private\n", "  #{line}\n\n  private\n") }
    {
      "another action calls it" => more.("def other = update"),
      "another name" => more.("alias_method :other, :update"),
      "rescue_from" => PARCELS.sub("  before_action", "  rescue_from ArgumentError, with: :update\n  before_action"),
      "a block of rescue_from" => PARCELS.sub("  before_action", "  rescue_from(ArgumentError) { update }\n  before_action"),
      "a callback taken away while an action runs" => more.("def other = self.class.skip_before_action(:ensure_open)")
    }.each { |what, text| refute ways.("app/controllers/parcels_controller.rb" => text), what }
    refute ways.(named: ["update"]), "a callback after another action"
    refute ways.(:weigh, "app/controllers/parcels_controller.rb" => PARCELS.sub("  before_action", "  rescue_from ArgumentError, with: :weigh\n  before_action"))
    # The def of a callback of the controller has to be the one that runs.
    line = SCOPED.lines.index { _1.include?("def ensure_open") } + 1
    refute ways.(replaced: Set[["app/controllers/concerns/order_scoped.rb", line]])
  end

  # The booted app says what runs before an action, and another process may
  # give the class other callbacks.
  def test_callbacks_that_another_process_may_not_have
    top = ->(lines) { PARCELS.sub("  before_action", "#{lines.gsub(/^(?=.)/, "  ")}\n  before_action") }
    asked = ->(text, **more) { reason("app/controllers/parcels_controller.rb" => text, **more) }
    {
      "a condition" => "skip_before_action :set_order if ENV[\"OPEN\"]",
      "a condition around it" => "unless Rails.env.test?\n  before_action :ensure_open\nend",
      "one side of an and" => "ENV[\"OPEN\"] && skip_before_action(:set_order)",
      "a computed list of actions" => "skip_before_action :set_order, only: (ENV[\"OPEN\"] ? :show : [])",
      "a computed list of names" => "before_action(*names_of(\"order\"))",
      "a computed option" => "before_action :ensure_open, if: Rails.env.production?",
      "a constant from the environment" => "OPEN = ENV.fetch(\"OPEN\", \"\").split(\",\")\nskip_before_action :set_order, only: OPEN",
      "a module under a condition" => "include Counted if ENV[\"COUNT\"]",
      "a class method that nothing here calls" => "def self.open = skip_before_action(:set_order)",
      "a class method with a condition" => "def self.open\n  return if ENV[\"SHUT\"]\n\n  skip_before_action :ensure_open, only: :show\nend\nopen",
      "a class method that writes its options" => "def self.open(**options)\n  options = { only: ENV[\"OPEN\"] }\n  skip_before_action :ensure_open, **options\nend\nopen(only: :show)",
      "a value given to a class method" => "def self.open(**options) = skip_before_action(:ensure_open, **options)\nopen(only: ENV[\"OPEN\"])"
    }.each { |what, lines| assert_match(/gives a controller other callbacks/, asked.(top.(lines)), what) }
    {
      "lists of names" => "ACTIONS = %i[show update].freeze\nskip_before_action :verify, only: ACTIONS, raise: false",
      "a lambda" => "before_action :ensure_open, only: %w[update], if: -> { ENV[\"OPEN\"] }",
      "a class method with options" => "def self.open(*names, **options) = skip_before_action(*names, **options)\nopen(:verify, only: :show)",
      "a condition around another call" => "layout \"plain\" if ENV[\"PLAIN\"]"
    }.each { |what, lines| assert_nil asked.(top.(lines)), what }
    assert_match(/other callbacks/, reason("config/initializers/open.rb" => "ParcelsController.skip_before_action(:set_order) if ENV[\"OPEN\"]"))
    assert_match(/other callbacks/, reason("config/environments/production.rb" => "Rails.application.config.to_prepare { ParcelsController.skip_before_action(:set_order) }"))
    assert_match(/other callbacks/, reason("config/initializers/open.rb" => "return unless ENV[\"OPEN\"]\n\nParcelsController.skip_before_action(:set_order)"))
    assert_nil reason("config/initializers/open.rb" => "OtherController.skip_before_action(:set_order) if ENV[\"OPEN\"]"), "another controller"
    assert_nil reason("app/controllers/concerns/lent.rb" => "module Lent\n  extend ActiveSupport::Concern\n  class_methods do\n    def lend = skip_before_action(:set_order)\n  end\nend"), "a class method of a concern that no class calls"
  end

  # The same is asked of the concern itself, whose defs run on what takes it.
  def test_a_module_that_only_such_controllers_take_holds
    asked = ->(hosted, **changed) { rules(**changed).module_reason("::OrderScoped", "@order", hosted) }
    hosts = ->(mixins, modules: Set["OrderScoped"], open: Set.new) { Sigfactory::Receivers.hierarchy(parents: { "ParcelsController" => nil, "Report" => nil }, modules:, mixins:, open:) }
    alone = { "ParcelsController" => ["OrderScoped"] }

    assert_nil asked.(hosts.(alone))
    assert_nil asked.(hosts.({ "ParcelsController" => ["Scopes"], "Scopes" => ["OrderScoped"] }, modules: Set["OrderScoped", "Scopes"])), "a module between them"
    refute_nil asked.(hosts.(alone.merge("Report" => ["OrderScoped"]))), "a class that is no controller"
    refute_nil asked.(hosts.({})), "a module that nothing takes"
    refute_nil asked.(hosts.(alone, open: Set["OrderScoped"])), "a module that unseen code may take"
    refute_nil asked.(hosts.({ "ParcelsController" => ["OrderScoped"], "Late" => ["OrderScoped"] }, modules: Set["OrderScoped", "Late"])), "a module between that nothing takes"
    refute_nil asked.(hosts.(alone), callbacks: [["set_order", ["show"], [], false]]), "an action with no callback"
  end

  # A computed name counts on what may be a controller alone.
  def test_the_place_of_a_computed_call_that_may_reach_a_controller
    place = lambda do |text, body = "head(:ok)"|
      texts = { "app/controllers/parcels_controller.rb" => "class ParcelsController < ActionController::Base\n  def show\n    #{body}\n  end\nend\n", "app/models/loader.rb" => "class Loader\n  #{text}\nend\n" }
      reader = Sigfactory::VoidResults.new(texts, {}, [], ->(owner, above) { owner.end_with?("Controller") && above == Sigfactory::VoidResults::ACTION })
      reader.computed_call("::ParcelsController", Set["set_good"], ->(one, other) { one.nil? || one == other }) { |_, _, name| [name.slice] if name.slice.start_with?("SET") }&.then { File.basename(_1) }
    end
    assert_equal "loader.rb:2", place.("def load(page, name) = page.send(\"set_\#{name}\")", "Loader.new.load(self, \"good\")")
    assert_equal "loader.rb:2", place.("def load(controller, name) = controller.method(name).call")
    assert_equal "loader.rb:2", place.("def load(page, code) = page.instance_eval(code)", "Loader.new.load(self)")
    assert_equal "parcels_controller.rb:3", place.("", "tap { |page| page.send(%w[set good].join(\"_\")) }")
    assert_nil place.("def load(name) = send(name)")
    assert_nil place.("def load(name) = Loader.new.send(name)")
    assert_nil place.("def load(page) = page.send(:set_good)", "Loader.new.load(self)")
    # No method that reads the params has such a name, or a public one alone runs.
    assert_nil place.("def load(page, name) = page.send(\"get_\#{name}\")", "Loader.new.load(self, 1)")
    assert_nil place.("def load(page) = page.send(SETTER)", "Loader.new.load(self)")
    assert_nil place.("def load(page, name) = page.public_send(name)", "Loader.new.load(self, 1)")
  end

  # Rails asks `action_name` which callbacks to run, so code that writes it
  # leaves none that runs for some actions alone.
  def test_code_that_names_the_action_itself_leaves_no_filter
    callback = ->(only, except, conditional) { Sigfactory::Facts::ActionCallback.new(method: "set_order", only:, except:, conditional:) }
    controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[show], defined: {}, callbacks: [callback.(%w[show], [], false), callback.(nil, [], false)], arounds: [callback.(nil, %w[show], false)])
    facts = Shop.facts.with(controllers: [controller])
    read = lambda do |text, path = "app/controllers/parcels_controller.rb"|
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "class Parcels\n  #{text}\nend\n")
        Sigfactory::Workspace.new(dir).with_checked(facts, [path], Shop.declarations).controllers
      end
    end
    ["def show = self.action_name = \"new\"", "def action_name = \"new\"", "attr_accessor :action_name", "def show = page.send(:action_name=, 1)", "def show = @_action_name = \"new\"", "def show = send(\"action_name=\", 1)"].each do |text|
      one = read.(text).first
      assert_equal [callback.(nil, [], true), callback.(nil, [], false)], one.callbacks, text
      assert_equal [callback.(nil, [], false)], one.arounds, text
    end
    ["def show = action_name == \"new\"", "def show = render(action_name:)", "def show = action_name", "ACTIONS = { action_name: 1 }", "def show = action_name =~ /new/"].each { assert_equal [controller], read.(_1), _1 }
    assert_equal [controller], read.("def show = @controller.action_name = \"new\"", "test/parcels_test.rb")
  end

  private

  def reason(**given) = rules(**given).reason("::ParcelsController", "@order")

  def rules(callbacks: CALLBACKS, actions: %w[show update], replaced: Set.new, named: [], **changed)
    texts = { "app/controllers/concerns/order_scoped.rb" => SCOPED, "app/controllers/parcels_controller.rb" => PARCELS }.merge(changed)
    code = Sigfactory::Assigned::Code.new(texts)
    controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions:, named:, defined: defined_in(texts),
      callbacks: callbacks.map { |method, only, except, conditional| Sigfactory::Facts::ActionCallback.new(method:, only:, except:, conditional:) })
    held = { "::ParcelsController" => ["::ParcelsController", "::OrderScoped"], "::SmallController" => ["::SmallController", "::ParcelsController", "::OrderScoped"] }
    hierarchy = Sigfactory::Receivers.hierarchy(parents: { "ParcelsController" => nil, "ApplicationController" => nil }, modules: Set["OrderScoped"], mixins: { "ParcelsController" => ["OrderScoped"] })
    reader = Sigfactory::VoidResults.new(texts, {}, [], ->(owner, above) { owner.end_with?("Controller", "Scoped") && above == Sigfactory::VoidResults::ACTION })
    related = ->(one, other) { one.nil? || held.values.any? { _1.include?(one) && _1.include?(other) } }
    Sigfactory::WrittenFirst.new(code, texts, [controller], hierarchy,
      runs: ->(owner, other) { held.fetch(owner).include?(other) }, hidden: ->(_, name) { PRIVATE.include?(name) }, library: ->(_, _) { false }, replaced:, loaded: ->(path) { path.start_with?("app/") },
      callers: lambda do |on, row, hidden|
        asked = Sigfactory::VoidResults::Asked.new(owner: on.name, name: row.name.to_s, singleton: false, places: [[row.path, row.line]], hidden:, action: true, through: Sigfactory::VoidResults::RUNS_ACTION, arounds: [])
        reader.callers(asked, related)&.map { [_1.path, _1.line] }
      end)
  end

  def defined_in(texts)
    found = {}
    texts.values_at("app/controllers/concerns/order_scoped.rb", "app/controllers/parcels_controller.rb").zip(texts.keys.first(2)) do |text, path|
      text.lines.each_with_index { |line, index| found[line[/def (\w+)/, 1]] = Sigfactory::Facts::Place.new(path:, line: index + 1) if line.match?(/def \w/) }
    end
    found
  end
end
