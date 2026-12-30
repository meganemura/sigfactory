# frozen_string_literal: true

require "test_helper"

# Rails gives a test below ActionController::TestCase the route helpers of
# its controller. Each file below is one test, and its calls end in a method
# that a String has not, so a helper that is declared is refused for that
# method and one that is not for its own name.
class ControllerTestsTest < Minitest::Test
  APP = {
    "app/controllers/application_controller.rb" => <<~RUBY,
      class ApplicationController < ActionController::Base
      end
    RUBY
    "app/controllers/orders_controller.rb" => <<~RUBY,
      class OrdersController < ApplicationController
        def show = head(:ok)
      end
    RUBY
    "app/controllers/admin/orders_controller.rb" => <<~RUBY,
      module Admin
        class OrdersController < ApplicationController
          def show = head(:ok)
        end
      end
    RUBY
    "app/controllers/kept_controller.rb" => <<~RUBY,
      class KeptController < ApplicationController
        def initialize(store = nil)
          super()
          @store = store
        end
        def show = head(:ok)
      end
    RUBY
    # The app gives the names of helpers methods of its own: a class that no
    # test and no controller is below or above keeps its name to itself, and
    # a module does not.
    "app/models/labels.rb" => <<~RUBY,
      class Labels
        def order_path(id) = id
        def coupon_path = 1
      end
    RUBY
    "test/support/label_printer.rb" => <<~RUBY,
      class LabelPrinter
        def order_path(id) = id
      end
    RUBY
    "app/models/coupon_labels.rb" => <<~RUBY,
      module CouponLabels
        def coupon_path = 1
      end
    RUBY
    "config/routes.rb" => <<~RUBY
      Rails.application.routes.draw do
        resources :orders, only: :show
        resources :customers, only: :show
        resource :coupon, only: :show
      end
    RUBY
  }.freeze
  CALL = 'test("a") { order_path(3).pending? }'
  GIVEN = "pending?"
  REFUSED = "order_path"

  # The file of a test, with the one name that is refused in it, nil where none is.
  TESTS = {
    "orders_controller_test" => ["class OrdersControllerTest < ActionController::TestCase\n  #{CALL}\nend\n", GIVEN],
    "url_test" => ["class UrlTest < ActionController::TestCase\n  tests OrdersController\n  test(\"a\") { order_url(3).pending? }\nend\n", GIVEN],
    "admin/orders_controller_test" => ["class Admin::OrdersControllerTest < ActionController::TestCase\n  #{CALL}\nend\n", GIVEN],
    "told_test" => ["module Admin\n  class ToldTest < ActionController::TestCase\n    tests OrdersController\n    #{CALL}\n  end\nend\n", GIVEN],
    "misspelled_test" => ["class MisspelledTest < ActionController::TestCase\n  tests OrdersController\n  test(\"a\") { ordr_path(3) }\nend\n", "ordr_path"],
    "main_app_test" => ["class MainAppTest < ActionController::TestCase\n  tests OrdersController\n  test(\"a\") { main_app }\nend\n", "main_app"],
    "polymorphic_test" => ["class PolymorphicTest < ActionController::TestCase\n  tests OrdersController\n  test(\"a\") { polymorphic_path([:root]) }\nend\n", "polymorphic_path"],
    "coupon_test" => ["class CouponTest < ActionController::TestCase\n  tests OrdersController\n  test(\"a\") { coupon_path }\nend\n", nil],
    "nowhere_test" => ["class NowhereTest < ActionController::TestCase\n  #{CALL}\nend\n", REFUSED],
    "computed_test" => ["class ComputedTest < ActionController::TestCase\n  tests \"orders\"\n  #{CALL}\nend\n", REFUSED],
    "kept_controller_test" => ["class KeptControllerTest < ActionController::TestCase\n  #{CALL}\nend\n", REFUSED],
    "above_test" => ["class AboveTest < ActionController::TestCase\n  tests OrdersController\n  #{CALL}\nend\nclass BelowTest < AboveTest\n  tests KeptController\nend\n", REFUSED],
    "answering_test" => ["class AnsweringTest < ActionController::TestCase\n  tests OrdersController\n  def method_missing(name, *) = 3\n  test(\"a\") { customer_path(3).even? }\nend\n", nil],
    "model_test" => ["class ModelTest < ActiveSupport::TestCase\n  #{CALL}\nend\n", REFUSED]
  }.freeze

  # What in any file of the tests takes the helpers away from all of them.
  MOVED = {
    "with_routing { |set| set.draw { } }" => true,
    "@controller = KeptController.new" => true,
    "@controller ||= KeptController.new" => true,
    "@routes, other = given" => true,
    "attr_accessor :controller" => true,
    "test.instance_variable_set(:@controller, nil)" => true,
    "test.instance_variable_set(\"@controller\", nil)" => true,
    "test.controller = nil" => true,
    "def before_setup = nil" => true,
    "setup(prepend: true) { order_path(3) }" => true,
    "setup(**options) { order_path(3) } # prepend" => true,
    "skip_callback :setup, :before, :setup_controller_request_and_response" => true,
    "Rails.application.routes.draw { get \"/a\" => \"a#b\" }" => true,
    "module Told\n  extend ActiveSupport::Concern\n  included { tests KeptController }\nend" => true,
    "OtherTest.tests KeptController" => true,
    "class OtherTest < ActionController::TestCase\n  tests KeptController\nend" => false,
    "@controller.show" => false,
    "setup(:sign_in) { @order = 1 }" => false,
    "tests = [1]\ntests.prepend(2)" => false,
    "assert_recognizes({ controller: \"orders\", action: \"show\" }, \"/orders/3\")" => false
  }.freeze

  def test_a_controller_test_answers_the_helpers_of_the_named_routes
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write(dir, APP)
      write(dir, TESTS.to_h { |name, (text, _)| ["test/controllers/#{name}.rb", text] })
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers")
      found = TESTS.keys.to_h { |name| [name, out[%r{^test/controllers/#{name}\.rb:.*does not have method `([\w?]+)`}, 1]] }
      assert_equal TESTS.transform_values(&:last), found, out + err
      # Only the tests load LabelPrinter, so the booted app does not show it.
      # A declaration that a person writes of it makes it no library's class.
      write(dir, "sig/label_printer.rbs" => "class LabelPrinter\n  def order_path: (untyped id) -> untyped\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers/orders_controller_test.rb")
      assert_includes out, "does not have method `pending?`", err
      _, left, = Shop.sigfactory(dir, "untyped", "--all")
      assert_match(/KeptController has an initialize of its own, so a test may have no controller/, left)
      assert_match(/sigfactory does not see which controller it tests/, left)
      write(dir, "test/support/moved.rb" => "module Moved\n  def use = @controller = KeptController.new\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers/orders_controller_test.rb")
      assert_includes out, "does not have method `order_path`", err
      File.delete(File.join(dir, "test/support/moved.rb"))
      write(dir, "app/controllers/guessing_controller.rb" => "class GuessingController < ApplicationController\n  def method_missing(name, *) = name.end_with?(\"_path\") ? 3 : super\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers/orders_controller_test.rb")
      assert_includes out, "does not have method `order_path`", err
    end
  end

  # A method that has the name of a route helper, by the file that has it, and
  # whether a test of a controller still answers the helper: only where no
  # test and no controller can have that method. Any other is untyped, since the
  # test may answer that method or the helper.
  PLACES = {
    "none" => [nil, "", "helper"],
    "customer" => ["app/models/customer_place.rb", "class CustomerPlace < ApplicationRecord\n  def customer_path = 1\nend", "helper"],
    "plain" => ["app/models/plain_place.rb", "class PlainPlace\n  def plain_path = 1\nend", "helper"],
    "above_plain" => ["app/models/above_place.rb", "class AbovePlace\n  def above_plain_path = 1\nend\nclass BelowPlace < AbovePlace\nend", "helper"],
    "own" => ["app/models/own_place.rb", "class OwnPlace\n  def self.own_path = 1\nend", "helper"],
    "struct" => ["app/models/struct_place.rb", "class StructPlace < Struct.new(:a)\n  def struct_path = 1\nend", "untyped"],
    "library" => ["app/models/library_place.rb", "class LibraryPlace < StringIO\n  def library_path = 1\nend", "untyped"],
    "controller" => ["app/controllers/place_controller.rb", "class PlaceController < ApplicationController\n  def controller_path = 1\nend", "untyped"],
    "module" => ["app/models/module_place.rb", "module ModulePlace\n  def module_path = 1\nend", "untyped"],
    "one" => ["app/models/one_place.rb", "class OnePlace\n  def one(test)\n    def test.one_path = 1\n  end\nend", "untyped"],
    "defined" => ["app/models/defined_place.rb", "class DefinedPlace\n  define_method(:defined_path) { 1 }\nend", "untyped"],
    "evaluated" => ["app/models/evaluated_place.rb", "class EvaluatedPlace\n  def on(test) = test.instance_eval(\"def evaluated_path = 1\")\nend", "untyped"],
    "metaclass" => ["app/models/metaclass_place.rb", "class MetaclassPlace\n  class << self\n    def metaclass_path = 1\n  end\nend", "helper"],
    # Who runs the block has the method.
    "kept" => ["app/models/kept_place.rb", "class KeptPlace\n  GIVE = proc do\n    def kept_path = 1\n  end\nend", "untyped"],
    "handed" => ["app/models/handed_place.rb", "class HandedPlace\n  def self.give = lambda { |_| def handed_path = 1 }\nend", "untyped"],
    # `class` opens what the constant holds, and that may be a test.
    "assigned" => ["test/support/assigned_place.rb", "Above = ActiveSupport::TestCase\nclass Above\n  def assigned_path = 1\nend", "untyped"],
    "set" => ["test/support/set_place.rb", "Object.const_set(:Raised, ActiveSupport::TestCase)\nclass Raised\n  def set_path = 1\nend", "untyped"],
    "below_assigned" => ["test/support/below_assigned_place.rb", "Shown = OrdersController\nclass Shown\nend\nclass BelowAssigned < Shown\n  def below_assigned_path = 1\nend", "untyped"],
    "opened" => ["test/support/opened_place.rb", "class Loofah::Scrubber\n  def opened_path = 1\nend", "untyped"],
    "reopened" => ["test/support/reopened_place.rb", "Object.send(*[:const_set, :ReopenedPlace, OrdersController])\nclass ReopenedPlace; def reopened_path = 17; end", "untyped"],
    "repeated" => ["test/support/repeated_place.rb", "class RepeatedPlace; def repeated_path = 17; end", "untyped"],
    # The constant writes above leave even a single loaded definition open.
    "loaded" => ["lib/loaded_place.rb", "class LoadedPlace\n  def loaded_path = 1\nend", "untyped"],
    "nested" => ["lib/nested_place.rb", "module ShippingLabels; class Printer; def nested_path = 1; end; end", "untyped"],
    "inherited" => ["lib/inherited_place.rb", "class InheritedPlace < ActionController::Base; def inherited_path = 1; end", "untyped"],
    "unread" => ["lib/unread_place.rb", "class UnreadPlace\n  def unread_path = 1\nend", "untyped"],
    "object" => ["config/initializers/object_place.rb", "class Object\n  def object_path = 1\nend", "untyped"],
    # The test includes this one, whose own type stands.
    "answered" => ["test/support/answered_place.rb", "module AnsweredPlace\n  def answered_path = 1\nend", "helper"]
  }.freeze

  def test_the_same_file_can_be_loaded_again_after_constant_replacement
    facts = Shop.facts
    controller = Sigfactory::Facts::Namespace.new(name: "OrdersController", kind: "class", superclass: "ActionController::Base",
      includes: [], extends: [], self_type: nil, constants: [], defined_methods: [], record: nil, url_helpers: "paths",
      generated_methods: [], mailer_actions: [], mailer_prefixes: [], prepends: [], gem_methods: [])
    method = Sigfactory::Facts::Method.new(name: "ink_path", singleton: false, visibility: "public", parameters: [])
    space = controller.with(name: "Ink", superclass: nil, url_helpers: nil, defined_methods: [method])
    ink = Sigfactory::Facts::Outside.new(namespace: space, library: nil, app_methods: [method])
    facts = facts.with(namespaces: facts.namespaces + [controller], outside: facts.outside + [ink], route_helpers: facts.route_helpers + ["ink_path"])
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      [":const_set.to_s", "'CONST_SET'.downcase"].each do |name|
        before = "Object.send(#{name}, :Ink, OrdersController)\nload 'lib/ink.rb'"
        texts = {
          "app/controllers/orders_controller.rb" => "class OrdersController < ActionController::Base; end",
          "lib/ink.rb" => "class Ink; def ink_path = 17; end",
          "test/controllers/orders_controller_test.rb" => "#{before}\nclass OrdersControllerTest < ActionController::TestCase; end"
        }
        write(dir, texts)
        written = workspace.written_variables(texts.keys, facts, Shop.declarations)
        outlines = workspace.outlines(facts, texts.keys)
        writer = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, outlines, Sigfactory::Contracts.shipped, written: written)
        writer.files
        routes = writer.send(:controller_test_routes).join
        assert_includes routes, "def order_path:"
        assert_includes routes, "def ink_path: (*untyped, **untyped) ?{ (*untyped) -> untyped } -> untyped"
      end
    end
  end

  def test_only_a_method_that_a_test_or_a_controller_can_have_takes_the_helper_away
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write(dir, APP.slice("app/controllers/application_controller.rb", "app/controllers/orders_controller.rb"))
      write(dir, PLACES.values.filter_map { |path, text, _| [path, text] if path }.to_h)
      # These classes load at boot but live outside the autoload paths.
      # Leave unread_place outside the texts that the checker reads.
      write(dir, "lib/other_places.rb" => "class ReopenedPlace; def mark = 2; end\nclass RepeatedPlace; def repeated_path = 1; end")
      checked = %w[lib/other_places.rb lib/loaded_place.rb lib/nested_place.rb lib/inherited_place.rb]
      steepfile = File.join(dir, "Steepfile")
      File.write(steepfile, File.read(steepfile).sub('check "app"', "check #{checked.map(&:inspect).join(', ')}, \"app\""))
      write(dir, "config/initializers/places.rb" => checked.map { |path|
        "Rails.application.config.after_initialize { require Rails.root.join(#{path.inspect}) }"
      }.join("\n"))
      write(dir, "config/routes/places.rb" => PLACES.keys.map { "get \"/places/#{_1}\", to: \"orders#index\", as: \"#{_1}\"\n" }.join)
      routes = File.join(dir, "config/routes.rb")
      File.write(routes, File.read(routes).sub(/^end\s*\z/, "  draw(:places)\nend\n"))
      calls = PLACES.keys.map { "    #{_1}_path.pending?\n" }.join
      write(dir, "test/controllers/orders_controller_test.rb" => "class OrdersControllerTest < ActionController::TestCase; include AnsweredPlace\n  def test_places\n#{calls}  end\nend\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      write(dir, "sig/answered_place.rbs" => "module AnsweredPlace\n  def answered_path: () -> Integer\nend\n")
      check_places(dir)
      # The same with declarations that a person wrote. A class that only
      # these declare is the app's still, and one that a library defines is
      # not.
      write(dir, "sig/places.rbs" => <<~RBS)
        class CustomerPlace < ApplicationRecord
          def customer_path: () -> Integer
        end
        class PlainPlace
          def plain_path: () -> Integer
        end
        class AbovePlace
          def above_plain_path: () -> Integer
        end
        class BelowPlace < AbovePlace
        end
        class LibraryPlace < StringIO
          def library_path: () -> Integer
        end
        class Loofah::Scrubber
          def opened_path: () -> Integer
        end
      RBS
      check_places(dir)
    end
  end

  # A model that requires a file under lib/ brings a class that no autoloader
  # loads. It is the app's own as much as one under app/, and no test and no
  # controller has its methods. A test that inherits from one has.
  def test_a_class_of_a_file_that_the_app_requires_leaves_the_helper
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write(dir, APP.slice("app/controllers/application_controller.rb", "app/controllers/orders_controller.rb"))
      write(dir,
        "lib/shelf/reader.rb" => "module Shelf\n  class Reader\n    def initialize(base) = @base = base\n    def shelf_path = File.expand_path(@base)\n  end\nend\n",
        "lib/shelf/kept.rb" => "class Kept < ActionController::TestCase\n  def kept_path = 1\nend\n",
        "app/models/shelf_kind.rb" => "require Rails.root.join(\"lib/shelf/reader\").to_s\nclass ShelfKind\n  KINDS = { \"ruby\" => Shelf::Reader }.freeze\nend\n",
        "test/support/kept.rb" => "require \"action_controller/test_case\"\nrequire Rails.root.join(\"lib/shelf/kept\").to_s\n",
        "config/routes/places.rb" => %w[shelf kept].map { "get \"/places/#{_1}\", to: \"orders#index\", as: \"#{_1}\"\n" }.join,
        "test/controllers/orders_controller_test.rb" => "class OrdersControllerTest < ActionController::TestCase\n  def test_places\n    shelf_path.pending?\n    kept_path.pending?\n  end\nend\n")
      routes = File.join(dir, "config/routes.rb")
      File.write(routes, File.read(routes).sub(/^end\s*\z/, "  draw(:places)\nend\n"))
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.check_scripts = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers/orders_controller_test.rb")
      assert_includes out, "test/controllers/orders_controller_test.rb:3:15: [error] Type `::String` does not have method `pending?`", err
      refute_includes out, "kept_path"
    end
  end

  def test_one_place_in_the_tests_that_changes_the_controller_or_the_routes_is_found
    found = MOVED.keys.to_h { |text| [text, !Sigfactory::ControllerTests.moved("test/a_test.rb" => text).nil?] }
    assert_equal MOVED, found
    assert_nil Sigfactory::ControllerTests.moved("app/models/a.rb" => "@controller = 1")
  end

  # What the booted app holds under the name of a helper counts where a
  # controller has it, and for a module where a text names the module.
  def test_a_module_of_a_library_counts_where_a_text_names_it
    spelled = ->(text, held) { Sigfactory::ControllerTests.spelled({ "a.rb" => text }, %w[order_path], { "order_path" => held }) }
    assert_equal({}, spelled.("Web.call", ["Paper::WebHelpers"]))
    assert_equal({ "order_path" => "a.rb" }, spelled.("include Paper::WebHelpers", ["Paper::WebHelpers"]))
    assert_equal({ "order_path" => "a.rb" }, spelled.("Web.call", [""]))
  end

  def test_a_text_that_spells_a_helper_is_found
    names = %w[order_path customer_path]
    spelled = {
      "let(:order_path) { 3 }" => %w[order_path], "send(\"customer_path\")" => %w[customer_path],
      "test.define_singleton_method(:order_path) { }" => %w[order_path], "define_method(\"\#{name}_path\") { }" => names,
      "%w[order_path].each { define_method(_1) { } }" => %w[order_path], "order_path(3)" => [], "redirect_to(\"/order_path\")" => []
    }
    found = spelled.keys.to_h { |text| [text, Sigfactory::ControllerTests.spelled({ "a.rb" => text }, names).keys.sort_by { names.index(_1) }] }
    assert_equal spelled, found
  end

  private

  def check_places(dir)
    _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/controllers")
    lines = out.scan(/^test[^:]*:(\d+):.*method `([\w?]+)`/).to_h { |line, name| [Integer(line), name] }
    found = PLACES.keys.each_with_index.to_h { |name, i| [name, { "pending?" => "helper", nil => "untyped" }.fetch(lines[i + 3])] }
    assert_equal PLACES.transform_values(&:last), found, out + err
  end

  def write(dir, files)
    files.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), text)
    end
  end
end
