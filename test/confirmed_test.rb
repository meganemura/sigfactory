# frozen_string_literal: true

require "test_helper"
require "sigfactory/confirmed"
require "sigfactory/reflect"
require "sigfactory/booted/denials"

# Which findings check calls certain. The process that the names are asked of
# is written here, but for the last tests, which ask the booted shop.
class ConfirmedTest < Minitest::Test
  DENIALS = Sigfactory::Facts::Denials.new(
    methods: [%w[customer note number save], %w[find_by where], %w[label], %w[add_column create_table execute]],
    types: { "Order" => [[0], [1]], "OrdersController" => [[2], [1]], "OAuthController" => [[2], [1]], "Anything" => [nil, [1]], "ActiveRecord::Migration" => [[3], [1]] },
    constants: %w[Ordr Later]
  )

  def test_a_method_the_process_lacks
    assert_equal "no_method", missing("Order", "nubmer", "class Desk\n  def go(order) = order.nubmer\nend\n")
    assert_equal "no_method", missing("singleton(::Order)", "unpaid", "class Desk\n  def go = Order.unpaid\nend\n")
    assert_nil missing("Order", "number", "class Desk\n  def go(order) = order.number\nend\n"), "the process has it, so the signature leaves it out"
    assert_nil missing("Anything", "nubmer", "class Desk\n  def go(one) = one.nubmer\nend\n"), "a method_missing may answer"
    assert_nil missing("Net::HTTP", "strat", "class Desk\n  def go(http) = http.strat\nend\n"), "nobody asked about a class of a library"
  end

  def test_a_method_that_code_may_give_one_object
    text = "class Desk\n  def go(order) = order.badge\nend\n"
    lending = "module Badges\n  def badge = 1\nend\nDesk.new.then { |desk| desk.extend(Badges) }\n"
    assert_equal "no_method", missing("Order", "badge", text)
    assert_nil missing("Order", "badge", text, "app/models/badges.rb": lending)
    assert_nil missing("Order", "badge", text, "app/models/badges.rb": "def Order.badge = 1\none = Order.new\ndef one.badge = 1\n")
    assert_nil missing("Order", "badge", text, "app/models/badges.rb": "one.define_singleton_method(:badge) { 1 }\n")
    # A module of a library spells its methods in no text of the app.
    ["def go = extend(MonitorMixin)\n", "class Shelf\n  def go = self.class.include(Comparable)\nend\n", "Order.include(kind)\n", "def go(names) = names.each { |name| define_singleton_method(name) { 1 } }\n", "def go(name) = self.class.send(:attr_reader, name)\n",
     "def go(name) = singleton_class.attr_accessor(name)\n", "def go(code) = Order.class_eval(code)\n", "module Words\n  include Comparable\nend\ndef go(one) = one.extend(Words)\n",
     "module NumberHelper\nend\ndef go = extend(ActionView::Helpers::NumberHelper)\n", "def go = send(:extend, Comparable)\n"].each { |code| assert_nil missing("Order", "badge", text, "lib/later.rb": code), code }
    ["class Shelf\n  include Comparable\n  extend Forwardable\nend\n", "module Helps\n  def self.included(base) = base.extend(ClassMethods)\n  module ClassMethods\n  end\nend\n", "module Own\nend\ndef go = extend(Own)\n",
     "def go = Module.new { extend ActiveSupport::Concern }\n", "module Words\n  extend ActiveSupport::Concern\n  include More\nend\nmodule More\nend\ndef go = extend(Words)\n",
     "def go = define_method(:other) { 1 }\n", "%w[a b].each { |name| define_method(name) { 1 } }\n", "list.prepend(\"a\")\n"].each { |code| assert_equal "no_method", missing("Order", "badge", text, "lib/later.rb": code), code }
    # A file that runs later may open the class, a class below it, or an object.
    ["class Later\n  def badge = 1\nend\n", "class << desk\n  def badge = 1\nend\n", "define_method(:badge) { 1 }\n", "refine(Order) { def badge = 1 }\n", "Order.class_eval(\"def badge = 1\")\n",
     "%w[bad].each { |one| define_method(\"\#{one}ge\") { 1 } }\n", "attr_accessor :badge\n"].each { |code| assert_nil missing("Order", "badge", text, "lib/later.rb": code), code }
    assert_equal "no_method", missing("Order", "badge", text, "app/a.rb": "raise \"no badge here\"\n", "test/a_test.rb": "def badge = 1\n")
  end

  def test_a_name_that_a_query_gives
    text = "class Desk\n  def go(order) = order.total\nend\n"
    assert_nil missing("Order", "total", text, "app/models/order.rb": "Order.select(\"sum(price) AS total\")\n")
  end

  def test_a_method_the_code_asks_for
    assert_nil missing("Order", "badge", "class Desk\n  def go(order) = order.respond_to?(:badge) && order.badge\nend\n")
    assert_nil missing("Order", "badge", "class Desk\n  def go(order)\n    if defined?(Badges)\n      order.badge\n    end\n  end\nend\n")
    assert_nil missing("Order", "badge", "class Desk\n  def go(order)\n    order.badge\n  rescue NoMethodError\n    1\n  end\nend\n")
    assert_nil missing("Order", "badge", "class Desk\n  def go(order) = (order.badge if Rails.env.staging?)\nend\n")
    assert_nil missing("Order", "badge", "class Desk\n  def go(order)\n    return unless Rails.env.staging?\n\n    order.badge\n  end\nend\n")
  end

  # A block of a class body, or of a library, may run on another object.
  def test_a_call_on_self_in_a_block
    assert_equal "no_method", missing("Order", "badge", "class Order\n  def go = badge\nend\n")
    assert_nil missing("Order", "badge", "class Order\n  def go = tap { badge }\nend\n")
    assert_nil missing("Order", "badge", "class Order\n  setting { badge }\nend\n")
  end

  def test_an_action_the_controller_lacks
    routes = "Rails.application.routes.draw do\n  resources :orders\nend\n"
    assert_equal "no_action", by("config/routes.rb", 2, 2, "Ruby::NoMethod", "Type `::OrdersController` does not have method `edit`", "config/routes.rb" => routes)
    assert_nil by("config/routes.rb", 2, 2, "Ruby::NoMethod", "Type `::OrdersController` does not have method `label`", "config/routes.rb" => routes)
    assert_nil by("config/routes.rb", 2, 2, "Ruby::NoMethod", "Type `::Order` does not have method `edit`", "config/routes.rb" => routes)
  end

  # Rails renders a template of the action's name where no method has it.
  def test_an_action_that_is_only_a_template
    routes = "Rails.application.routes.draw do\n  resources :orders\nend\n"
    one = Shop.facts.namespaces.fetch(0)
    controllers = [one.with(name: "OrdersController", superclass: "ApplicationController"), one.with(name: "ApplicationController", superclass: "ActionController::Base")]
    of = lambda do |path, texts = {}, held: controllers|
      facts = Shop.facts.with(denials: DENIALS, namespaces: held, templates: [Data.define(:path).new(path: path)])
      rules(facts, { "config/routes.rb" => routes }.merge(texts)).by(diagnostic("config/routes.rb", 2, 2, "Ruby::NoMethod", "Type `::OrdersController` does not have method `edit`"))
    end
    assert_nil of.("app/views/orders/edit.html.erb")
    assert_nil of.("app/views/application/edit.html.erb"), "a controller above it has the template"
    assert_equal "no_action", of.("app/views/customers/edit.html.erb")
    oauth = Shop.facts.with(denials: DENIALS, templates: [Data.define(:path).new(path: "app/views/oauth/edit.html.erb")], namespaces: [one.with(name: "OAuthController", superclass: "ActionController::Base")])
    assert_nil rules(oauth, { "config/routes.rb" => routes }).by(diagnostic("config/routes.rb", 2, 2, "Ruby::NoMethod", "Type `::OAuthController` does not have method `edit`")), "an acronym names the folder"
    assert_equal "no_action", of.("app/views/orders/edited.html.erb")
    assert_nil of.("app/views/customers/edit.html.erb", { "app/a.rb" => "def self.local_prefixes = [\"customers\"]\n" }), "code names another folder"
    assert_nil of.("app/views/customers/edit.html.erb", { "app/a.rb" => "class OrdersController\n  append_view_path \"themes\"\nend\n" }), "code adds a folder"
    assert_nil of.("app/views/customers/edit.html.erb", held: [controllers.fetch(0)]), "a library's controller stands above it"
  end

  def test_a_migration
    migration = ->(body, superclass = "ActiveRecord::Migration[8.1]") { "class AddView < #{superclass}\n  def change\n    create_view :totals\n  end\n#{body}end\n" }
    of = ->(text) { missing("AddView", "create_view", text, path: "db/migrate/1_add_view.rb") }
    assert_equal "no_method", of.(migration.(""))
    assert_nil of.(migration.("  include Views\n"))
    assert_nil of.(migration.("  def create_view(name) = execute(name)\n"))
    assert_nil of.(migration.("", "ViewMigration"))
  end

  # The app is booted without its tests, so what a test library adds is not
  # in the process.
  def test_nothing_in_a_test_is_confirmed
    assert_nil missing("Order", "nubmer", "class DeskTest\n  def go(order) = order.nubmer\nend\n", path: "test/desk_test.rb")
  end

  def test_a_constant
    unknown = ->(text, name: "Ordr", **others) { by("app/models/desk.rb", *at(text, name), "Ruby::UnknownConstant", "Cannot find the declaration of constant: `#{name}`", "app/models/desk.rb" => text, **others) }
    text = "class Desk\n  def go = Ordr.new\nend\n"
    assert_equal "no_constant", unknown.(text)
    assert_nil unknown.("require \"ordr\"\n#{text}")
    assert_nil unknown.(text, "lib/tasks/a.rake": "Ordr = Struct.new(:a)\n")
    assert_nil unknown.(text.gsub("Ordr", "Known"), name: "Known"), "some module or gem has the name"
    assert_nil unknown.("LEFT, Ordr = 1, 2\n#{text}")
    assert_nil unknown.(text, Gemfile: "gem \"ordr_kit\", group: :production\n"), "a gem that is not installed here may hold it"
    assert_nil unknown.(text, Gemfile: "gem \"rails\"\nif ENV[\"HOSTED\"]\n  gem \"reports\"\nend\n"), "a gem that is not always there"
    assert_nil unknown.(text, Gemfile: "gem \"reports\" if ENV[\"HOSTED\"]\n")
    assert_nil unknown.(text, "config/a.rb": "TRACED = defined?(Ordr)\n")
  end

  # A gem of the group production is in the Gemfile and not in the process.
  def test_a_bundle_that_leaves_a_gem_out
    refute Sigfactory::Reflect::Denials.gem_left_out?
    held = Gem.loaded_specs.delete("minitest")
    assert Sigfactory::Reflect::Denials.gem_left_out?
    assert_empty Sigfactory::Reflect::Denials.absent(["Ordr"], [])
    assert_equal({ methods: [], types: {} }, Sigfactory::Reflect::Denials.answered(["String"]))
  ensure
    Gem.loaded_specs["minitest"] = held if held
  end

  def test_what_a_query_may_not_find
    ["Order.find_by(number: 1).note", "Order.where(number: 1).first.note", "order = Order.find_by(number: 1)\norder.note", "@order = Order.find_by(number: 1)\n@order.note"].each do |code|
      assert_equal "nothing_found", nils(code), code
    end
    # Each of these asks, or gets the value in a way that may hold no nil.
    ["order = Order.find_by(number: 1)\nreturn if order.nil?\norder.note", "order = Order.find_by(number: 1) || Order.new\norder.note",
     "order = Order.find_by(number: 1)\norder ||= Order.new\norder.note", "order = Order.find_by(number: 1)\norder&.save\norder.note",
     "(order = Order.find_by(number: 1)) or return\norder.note", "Order.first.note", "Order.where(number: 1).first(2).note", "order.note",
     "Order.find_by(number: 1).note rescue nil", "@order.note"].each do |code|
      assert_nil nils(code), code
    end
    assert_nil nils("@order = Order.find_by(number: 1)\n@order.note", "  def ready = @order.present?\n"), "another method asks"
    assert_nil nils("@order = Order.find_by(number: 1)\n@order.note", "  def set = @order = Order.new\n"), "another method writes"
    # The lookup may stand on a record that the lines around know.
    ["Order.create!(number: 1)\nOrder.find_by(number: 1).note", "return unless Order.exists?(number: 1)\nOrder.find_by(number: 1).note",
     "order = Order.find_by(number: 1)\ncheck!(order)\norder.note", "order = Order.find_by(number: 1)\norder => Order\norder.note"].each do |code|
      assert_nil nils(code), code
    end
    # What runs ahead may write the row, leave the method, or check, and a
    # guard may read the value under another name.
    ["Customer.create!\nOrder.find_by(number: 1).note", "ensure_order(1)\nOrder.find_by(number: 1).note", "order = Order.find_by(number: 1)\nmissing = order == nil\nreturn if missing\norder.note",
     "order = Order.find_by(number: 1)\nfound = order\nreturn unless found\norder.note", "return unless Order.find_by(number: 1)\nOrder.where(number: 1).first.note",
     "ids = Order.where(number: 1).map(&:id)\nreturn if ids.empty?\nOrder.find_by(number: 1).note", "made = Order.new(number: 1)\nmade.save!\nOrder.find_by(number: 1).note",
     "customer.orders.create!(number: 1)\nOrder.find_by(number: 1).note", "order = Order.find_by(number: 1)\nChecks.present(order)\norder.note",
     "Order.find_by(number: 1).note if params[:number]"].each { |code| assert_nil nils(code), code }
    %w[rescue].push("rescue => error", "rescue StandardError").each do |line|
      text = "class Desk\n  def go\n    Order.find_by(number: 1).note\n  #{line}\n    nil\n  end\nend\n"
      assert_nil by("app/models/desk.rb", 3, 29, "Ruby::NoMethod", "Type `(::Order | nil)` does not have method `note`", "app/models/desk.rb" => text), line
    end
    assert_nil nils("Order.find_by(number: 1).note", "  def check = Order.exists?(number: 1)\n"), "another method of the file asks for the record"
    assert_nil nils("@order = Order.find_by(number: 1)\nreturn unless order\n@order.note", "  attr_reader :order\n"), "a reader of the variable"
    assert_nil nils("Order.find_by(number: 1).note", "  def all = Order.create!(number: 1) && go\n"), "the caller made the record"
    assert_nil nils("Order.find_by(number: 1).note", "  before_action :check, only: :go\n"), "something names the method"
    assert_nil nils("`rake orders`\nOrder.find_by(number: 1).note"), "a command may write the row"
    assert_equal "nothing_found", nils("puts params[:number]\norder = Order.find_by(number: params[:number])\norder.note"), "these write nothing"
    assert_nil nils("Order.find_by(id: item.order_id).note"), "a key of another record"
    inside = "class Desk\n  def go = Order.find_by(number: 1).note\nend\n"
    assert_nil by("app/controllers/desk.rb", *at(inside, "note"), "Ruby::NoMethod", "Type `(::Order | nil)` does not have method `note`", "app/controllers/desk.rb" => inside), "a callback may have checked"
    assert_nil nils("Order.find_by(number: 1).note", "  def self.find_by(**) = Order.new\n"), "a method of the app's own"
  end

  def test_what_the_text_alone_settles
    assert_equal "deprecated", by("app/models/desk.rb", 1, 0, "Ruby::DeprecatedReference", "The method is deprecated", "app/models/desk.rb" => "go\n")
    assert_equal "syntax", by("app/models/desk.rb", 1, 0, "Ruby::SyntaxError", "SyntaxError: unexpected", "app/models/desk.rb" => "class Desk\n")
    assert_equal "not_checked", by("test/desk_test.rb", 1, 0, "Sigfactory::NotChecked", "scarp could not check this code")
    assert_equal "signature", by("sig/desk.rbs", 1, 0, "RBS::UnknownTypeName", "Cannot find type `Ordr`")
    assert_equal "signature", by("sig/desk.rbs", 1, 0, "Sigfactory::FalseSignature", "Desk#go takes no argument")
  end

  # What the types alone say. An argument too many stands on a signature that
  # may be behind the def.
  def test_what_nothing_confirms
    text = "class Desk\n  def go(order) = order.customer.name\nend\n"
    assert_nil by("app/models/desk.rb", *at(text, "name"), "Ruby::NoMethod", "Type `(::Customer | nil)` does not have method `name`", "app/models/desk.rb" => text)
    assert_nil by("app/models/desk.rb", *at(text, "order.customer"), "Ruby::ArgumentTypeMismatch", "Cannot pass a value of type `::Order` as an argument of type `::Integer`", "app/models/desk.rb" => text)
    many = "class Desk\n  def go(label) = label.one(1, 2)\nend\n"
    assert_nil by("app/models/desk.rb", *at(many, "2"), "Ruby::UnexpectedPositionalArgument", "Unexpected positional argument", "app/models/desk.rb" => many, "app/models/label.rb" => "class Label\n  def one(a, b = 1) = a + b\nend\n")
  end

  def test_a_column_the_model_lacks
    model = Shop.facts.models.find { _1.name == "Order" }
    text = "class Desk\n  def go = Order.where(totl: 1)\nend\n"
    of = lambda do |name, path: "app/models/desk.rb", **others|
      diagnostic = diagnostic(path, *at(text, "totl"), "Ruby::UnresolvedOverloading", "Order has no column #{name}.").with(model: "Order", kind: "missing_column", name: name)
      rules(Shop.facts.with(models: [model], denials: DENIALS), { path => text }.merge(others.transform_keys(&:to_s))).by(diagnostic)
    end
    assert_equal "no_attribute", of.("totl")
    assert_nil of.("note"), "a writer of the model takes the key"
    assert_nil of.("orders"), "a key may name a table"
    assert_nil of.("totl", path: "db/migrate/1_a.rb"), "a migration knows another schema"
    assert_nil of.("totl", "app/models/a.rb": "Order.select(\"price as totl\")\n")
    assert_nil of.("totl", "app/models/order.rb": "class Order\n  self.ignored_columns += [\"totl\"]\nend\n"), "the table still has it"
    wider = "class Desk\n  def go = Order.from(sums).where(totl: 1)\nend\n"
    diagnostic = diagnostic("app/models/desk.rb", *at(wider, "totl"), "Ruby::UnresolvedOverloading", "Order has no column totl.").with(model: "Order", kind: "missing_column", name: "totl")
    assert_nil rules(Shop.facts.with(models: [model], denials: DENIALS), { "app/models/desk.rb" => wider }).by(diagnostic), "a query of another table"
    twice = "class Desk\n  def go = Order.joins(customer: :orders).where(orders_customers: { note: 1 })\nend\n"
    diagnostic = diagnostic("app/models/desk.rb", *at(twice, "orders_customers"), "Ruby::UnresolvedOverloading", "Order has no column orders_customers.").with(model: "Order", kind: "missing_column", name: "orders_customers")
    assert_nil rules(Shop.facts.with(models: [model], denials: DENIALS), { "app/models/desk.rb" => twice }).by(diagnostic), "the alias of a table"
    buyers = "class Desk\n  def go = Order.with_buyers.where(buyers: 1)\nend\n"
    diagnostic = diagnostic("app/models/desk.rb", *at(buyers, "buyers: 1"), "Ruby::UnresolvedOverloading", "Order has no column buyers.").with(model: "Order", kind: "missing_column", name: "buyers")
    scope = "class Order\n  scope :with_buyers, -> { joins(\"INNER JOIN customers buyers ON buyers.id = orders.customer_id\") }\nend\n"
    assert_nil rules(Shop.facts.with(models: [model], denials: DENIALS), { "app/models/desk.rb" => buyers, "app/models/order.rb" => scope }).by(diagnostic), "SQL of a scope names it"
  end

  def test_the_booted_shop
    denials = Shop.facts.denials
    refute denials.denies?("Order", singleton: false, name: "customer")
    refute denials.denies?("Order", singleton: false, name: "note="), "a column's writer is defined with the first record"
    refute denials.denies?("Order", singleton: false, name: "puts"), "a private method counts"
    refute denials.denies?("Order", singleton: true, name: "where")
    refute denials.denies?("ActiveRecord::Migration", singleton: false, name: "add_index"), "the connection answers it"
    refute denials.denies?("NoSuchClass", singleton: false, name: "nubmer")
    assert denials.denies?("Order", singleton: false, name: "nubmer")
    assert denials.denies?("Order", singleton: true, name: "customer")
    assert denials.denies?("ActiveRecord::Migration", singleton: false, name: "create_view")
  end
  # The command prints what it confirmed first and fails on that alone. The
  # shelf holds both kinds, and JSON says of each finding what confirms it.
  def test_check_fails_on_the_confirmed_findings_alone
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      open = "app/services/desk.rb:2:40: [error] Type `(::Order | nil)` does not have method `total`\n"
      sure = "app/services/desk.rb:3:45: [error] Type `(::Order | nil)` does not have method `note`\n"
      path = "app/services/desk.rb"
      Probe.write(dir, path, "class Desk\n  def last = Customer.first!.last_order.total\nend\n")
      args = ["check", "--no-baseline", path]
      status, out, err = Shop.sigfactory(dir, *args)
      assert_equal [0, Shop.not_confirmed(open), "0 diagnostics, 1 not confirmed\n"], [status, out, err]
      assert_equal 1, Shop.sigfactory(dir, *args, "--strict").first

      Probe.write(dir, path, "class Desk\n  def last = Customer.first!.last_order.total\n  def text(note) = Order.find_by(note: note).note\nend\n")
      assert_equal [1, "#{sure}\n#{Shop.not_confirmed(open)}", "1 diagnostic, 1 not confirmed\n"], Shop.sigfactory(dir, *args)
      status, out, = Shop.sigfactory(dir, *args, "--json")
      assert_equal [1, [[2, nil], [3, "nothing_found"]]], [status, out.lines.map { JSON.parse(_1).values_at("line", "confirmed_by") }]

      assert_equal 0, Shop.sigfactory(dir, "baseline").first
      status, out, = Shop.sigfactory(dir, "check", "--strict", path)
      assert_equal [0, ""], [status, out], "the shelf holds both"
    end
  end

  private

  def nils(code, rest = "")
    lines = code.lines
    text = "class Desk\n  def go\n#{lines.map { "    #{_1.chomp}\n" }.join}  end\n#{rest}end\n"
    by("app/models/desk.rb", lines.size + 2, lines.last.index("note") + 4, "Ruby::NoMethod", "Type `(::Order | nil)` does not have method `note`", "app/models/desk.rb" => text)
  end

  def missing(type, name, text, path: "app/models/desk.rb", **others)
    shown = type.start_with?("singleton") ? type : "::#{type}"
    line = text.lines.rindex { _1.match?(/(?<!def |:)\b#{name}\b/) }
    by(path, line + 1, text.lines[line].rindex(name), "Ruby::NoMethod", "Type `#{shown}` does not have method `#{name}`", { path => text }, **others)
  end

  def at(text, name)
    line = text.lines.index { _1.include?(name) }
    [line + 1, text.lines[line].index(name)]
  end

  def by(path, line, column, id, message, texts = {}, **others)
    rules(Shop.facts.with(denials: DENIALS), texts.merge(others.transform_keys(&:to_s))).by(diagnostic(path, line, column, id, message))
  end

  def rules(facts, texts) = Sigfactory::Confirmed.new(facts, -> { texts }) { texts[_1] }

  def diagnostic(path, line, column, id, message)
    Sigfactory::Diagnostic.new(path: path, line: line, column: column, severity: "error", id: id, message: message, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
  end
end
