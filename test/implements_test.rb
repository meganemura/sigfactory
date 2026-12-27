# frozen_string_literal: true

require "test_helper"
require "rbs"
require "sigfactory/checker/implements"

# What Implements adds to a Ruby text for the checker: `@implements` on
# the line a block opens on, where Ruby runs the block on a class or module
# that its defs define, and `@type self` on each def of a concern's class
# methods. It moves no line and no column.
class ImplementsTest < Minitest::Test
  ALL = ->(_) { true }

  def test_each_round_asks_again_which_names_are_known
    text = "# #{"." * 210}\nPoint = Data.define(:x) do\n  def sum = x\nend\n"
    assert_same text, annotate(text, known: ->(_) { false })
    assert_includes annotate(text), "do # @implements ::Point"
    assert_same text, annotate(text, known: ->(_) { false })
    text.sub!("Point", "Shape")
    assert_includes annotate(text), "do # @implements ::Shape"
  end

  def annotate(text, known: ALL, self_of: ->(_) { "singleton(::Order)" }, instance_of: ->(_) {}) = Sigfactory::Implements.annotate(text, known, self_of, instance_of)

  def test_path_requires_a_name_after_the_separator
    node = ->(text) { Prism.parse(text).value.statements.body.first }
    assert_nil Sigfactory::Implements.path(node.call("Shop::"))
    assert_nil Sigfactory::Implements.path(node.call("::"))
    assert_equal "Shop::Order", Sigfactory::Implements.path(node.call("::Shop::Order"))
    assert_equal "Shop::Order", Sigfactory::Implements.path(node.call("Shop::Order"))
  end

  # Steep reads a type in a note only where the type's own text is all of it,
  # which the parentheses around a whole union are not part of.
  def test_a_note_holds_no_parentheses_around_the_whole_type
    { "(::Set[untyped] | nil)" => "::Set[untyped] | nil", "(^(untyped) -> ::Array[untyped])" => "^(untyped) -> ::Array[untyped]", "((::A | nil))" => "::A | nil",
      "(::A | ::B) | (::C & ::D)" => "(::A | ::B) | (::C & ::D)", "::Array[(::A | nil)]" => "::Array[(::A | nil)]", "untyped" => "untyped" }.each do |type, bare|
      assert_equal bare, Sigfactory::Implements.bare(type)
      assert_equal "x = 1 # @type var x: #{bare}\n", Sigfactory::Implements.locals("x = 1\n", { 1 => ["x", type] })
      assert_equal "def a # @type self: #{bare}\n", Sigfactory::Implements.noted("def a\n", { 1 => type })
      assert_equal "def a # @type ivar @x: #{bare}\n", Sigfactory::Implements.held("def a\n", { 1 => ["@x", type] })
      assert_equal bare, RBS::Parser.parse_type(bare).location.source
    end
  end

  # What Grape runs on an endpoint has its class as self: the block of a
  # route, a filter, and a helper method. `params do` runs on the scope of
  # the params, and `helpers do` defines its methods in the helpers. A
  # block with code on the line it opens on has no place for a note.
  def test_the_blocks_of_a_grape_api_take_an_endpoint_as_self
    text = <<~RUBY
      class OrdersApi < Grape::API
        helpers do
          def shopper
            Customer.first
          end
        end

        before { shopper }

        params do
          requires :id, type: Integer do
          end
        end
        get ":id" do
          shopper
        end
      end
    RUBY
    known = { "<endpoints:app/api/orders_api.rb>" => "::Grape::Endpoint", "<params:OrdersApi>" => "::Scope", "<endpoint:app/api/orders_api.rb:3>" => "::Helpers1", "<endpoint:app/api/orders_api.rb:8>" => "::Helpers1",
              "<endpoint:app/api/orders_api.rb:14>" => "::Route1" }
    written = Sigfactory::Implements.annotate(text, ->(_) { false }, ->(_) {}, ->(name) { known[name] }, "app/api/orders_api.rb")
    assert_equal ["  helpers do # @implements ::Helpers1", "    def shopper # @type self: ::Helpers1", "  params do # @type self: ::Scope", "  get \":id\" do # @type self: ::Route1"],
      written.lines(chomp: true) - text.lines(chomp: true)
    assert_equal text, Sigfactory::Implements.annotate(text, ->(_) { false }, ->(_) {}, ->(_) {}, "app/api/orders_api.rb")
  end

  # A method named params of another class in the file yields to its own
  # block, and Ruby gives a block's line with no column, so where two blocks
  # open on a line neither is known to be the endpoint's.
  def test_a_block_that_grape_does_not_run_takes_no_endpoint
    text = <<~RUBY
      class OrdersApi < Grape::API
        get(:show) { "ok" }; RESULT = wrap do
          local_label
        end
        Other.class_eval do
          params do
            local_label
          end
        end
        namespace :open do
          params do
            requires :id
          end
        end
      end
      class Local
        def observe
          params do
            local_label
          end
        end
        params do
          local_label
        end
      end
    RUBY
    known = { "<endpoints:app/api/orders_api.rb>" => "::Grape::Endpoint", "<params:OrdersApi>" => "::Scope", "<endpoint:app/api/orders_api.rb:2>" => "::Helpers1" }
    written = Sigfactory::Implements.annotate(text, ->(_) { false }, ->(_) {}, ->(name) { known[name] }, "app/api/orders_api.rb")
    assert_equal [[11, "    params do # @type self: ::Scope"]], written.lines(chomp: true).each_with_index.filter_map { |line, at| [at + 1, line] unless line == text.lines(chomp: true)[at] }
  end

  # A Module.new block that extends Concern and has an included block is
  # named by the path and the line of the included block, which is where
  # Ruby says the block is. Without the path, or where self_of knows no
  # module for it, nothing is written.
  def test_a_module_new_concern_takes_the_self_of_its_stand_in
    text = <<~RUBY
      module Stamped
        def self.[](column)
          Module.new do
            extend ActiveSupport::Concern

            included do
              before_save { column }
            end
          end
        end

        def self.plain = Module.new do
          included do
          end
        end
      end
    RUBY
    asked = [] #: Array[String]
    self_of = ->(name) { asked << name; name == "<concern:app/models/stamped.rb:6>" ? "singleton(::Stand)" : nil }
    written = Sigfactory::Implements.annotate(text, ALL, self_of, ->(_) {}, "app/models/stamped.rb")
    assert_equal text.sub("    Module.new do\n", "    Module.new do # @type self: singleton(::Stand)\n"), written
    assert_equal ["<concern:app/models/stamped.rb:6>"], asked
    assert_equal text, Sigfactory::Implements.annotate(text, ALL, self_of, ->(_) {})
    assert_equal text, Sigfactory::Implements.annotate(text, ALL, ->(_) {}, ->(_) {}, "app/models/stamped.rb")
  end

  def test_a_concerns_class_methods_are_the_modules_and_run_on_its_class
    assert_equal <<~RUBY, annotate(<<~RUBY)
      module Shop
        module Printable
          class_methods do # @implements ::Shop::Printable::ClassMethods
            def printable_count(scope = nil) # @type self: singleton(::Order)
              printable.count
            end

            private

            def hidden # @type self: singleton(::Order)
            end
          end
        end
      end
    RUBY
      module Shop
        module Printable
          class_methods do
            def printable_count(scope = nil)
              printable.count
            end

            private

            def hidden
            end
          end
        end
      end
    RUBY
  end

  # Rails marks its internal methods so. The note takes the comment's place,
  # as the checker reads one only where the comment starts with it.
  def test_a_def_marked_for_rdoc_takes_a_note
    assert_equal <<~RUBY, annotate(<<~RUBY)
      module Printable
        extend ActiveSupport::Concern

        module ClassMethods # @type instance: singleton(::Order)
          def printable_count # @type self: singleton(::Order)
            printable.count
          end

          def listed(name = "# :nodoc:") # by name
            printable
          end
        end
      end
    RUBY
      module Printable
        extend ActiveSupport::Concern

        module ClassMethods
          def printable_count # :nodoc:
            printable.count
          end

          def listed(name = "# :nodoc:") # by name
            printable
          end
        end
      end
    RUBY
  end

  # A concern may write its class methods in a module of its own. RBS knows
  # the module, so it needs no @implements, but its defs run on the class.
  # A module that is not a concern is no promise of who extends it.
  def test_a_concerns_own_class_methods_module_runs_on_its_class
    assert_equal <<~RUBY, annotate(<<~RUBY)
      module Printable
        extend ActiveSupport::Concern

        module ClassMethods
          def printable_count # @type self: singleton(::Order)
            printable.count
          end

          def short ; printable.first # @type self: singleton(::Order)
      end;end
      end

      module Plain
        module ClassMethods
          def plain
          end
        end
      end
    RUBY
      module Printable
        extend ActiveSupport::Concern

        module ClassMethods
          def printable_count
            printable.count
          end

          def short = printable.first
        end
      end

      module Plain
        module ClassMethods
          def plain
          end
        end
      end
    RUBY
  end

  def test_a_class_that_data_define_or_struct_new_makes_takes_the_defs_of_its_block
    assert_equal <<~RUBY, annotate(<<~RUBY)
      module Shop
        Point = Data.define(:x, :y) do |klass| # @implements ::Shop::Point
          def sum = x + y
        end
      end
      Size = Struct.new(:width) do # @implements ::Size
        def double = width * 2
      end
    RUBY
      module Shop
        Point = Data.define(:x, :y) do |klass|
          def sum = x + y
        end
      end
      Size = Struct.new(:width) do
        def double = width * 2
      end
    RUBY
  end

  def test_the_methods_of_an_associations_block_are_its_modules_and_run_on_the_proxy
    proxy = ->(name) { "::Order::ActiveRecord_Associations_CollectionProxy & ::#{name}" }
    assert_equal <<~RUBY, annotate(<<~RUBY, self_of: proxy)
      class Coupon < ApplicationRecord
        has_many :gift_orders, -> { order(:id) } do # @implements ::Coupon::GiftOrdersAssociationExtension
          def paid_total # @type self: ::Order::ActiveRecord_Associations_CollectionProxy & ::Coupon::GiftOrdersAssociationExtension
            sum(:total)
          end
          def newest ; last # @type self: ::Order::ActiveRecord_Associations_CollectionProxy & ::Coupon::GiftOrdersAssociationExtension
      end;end
        has_one :order do
          def total
          end
        end
      end
    RUBY
      class Coupon < ApplicationRecord
        has_many :gift_orders, -> { order(:id) } do
          def paid_total
            sum(:total)
          end
          def newest = last
        end
        has_one :order do
          def total
          end
        end
      end
    RUBY
  end

  # The checker stops on a name no signature declares, a comment there
  # already would swallow the note, and an endless def has no line inside
  # it to say its self on, so its block is left as it is.
  def test_a_block_it_cannot_note_whole_is_left_as_it_is
    texts = [
      "Empty = Data.define(:a) do\nend\n",
      "Point = Data.define(:x) do # a point\n  def sum = x\nend\n",
      "Point = Data.define(:x) { def sum = x }\n",
      "Point = Data.define(:x) do # steep:ignore\n  def sum = x\nend\n",
      "module Labelled\n  class_methods do\n    def prefix = name\n  end\nend\n",
      "module Labelled\n  class_methods do\n    def prefix\n    end\n  end\nend\n"
    ]
    texts.each { assert_equal _1, annotate(_1, self_of: ->(_) {}) }
    assert_equal texts[1], annotate(texts[1])
    assert_equal "Point = Data.define(:x) do\n  def sum = x\nend\n", annotate("Point = Data.define(:x) do\n  def sum = x\nend\n", known: ->(_) { false })
  end

  # A module that one model alone includes runs its methods on that model,
  # private ones too. A def on one line, or with a receiver, is left as it is.
  def test_the_methods_of_a_module_one_model_includes_run_on_the_model
    self_of = ->(name) { name == "Rankable" ? "::Order" : nil }
    assert_equal <<~RUBY, annotate(<<~RUBY, self_of: self_of)
      module Rankable # @type instance: ::Order
        def rank # @type self: ::Order
          siblings.count
        end

        def short = rank

        def self.build
        end

        private
          def siblings # @type self: ::Order
            Order.all
          end
      end

      module Other
        def other
        end
      end
    RUBY
      module Rankable
        def rank
          siblings.count
        end

        def short = rank

        def self.build
        end

        private
          def siblings
            Order.all
          end
      end

      module Other
        def other
        end
      end
    RUBY
  end

  # Ruby runs the block of a callback on an instance, of the class or of
  # whatever includes the concern, where Steep reads the class body's self.
  # A block that opens with a brace or holds a comment is left as it is.
  def test_a_callback_block_runs_on_an_instance
    instance_of = ->(name) { { "OrdersController" => "::OrdersController", "Guarded" => "::ApplicationController & ::Guarded" }[name] }
    assert_equal <<~RUBY, annotate(<<~RUBY, instance_of: instance_of)
      class OrdersController
        before_action only: :show do # @type self: ::OrdersController
          load_order
        end
        after_action { load_order }
        rescue_from KeyError do |error| # @type self: ::OrdersController
          head :not_found
        end
        before_action do # load first
        end
        helper do
        end
      end

      module Guarded
        extend ActiveSupport::Concern

        included do
          content_security_policy do |policy| # @type self: ::ApplicationController & ::Guarded
            policy.script_src :self, *script_hashes
          end
        end

        before_action do
        end
      end
    RUBY
      class OrdersController
        before_action only: :show do
          load_order
        end
        after_action { load_order }
        rescue_from KeyError do |error|
          head :not_found
        end
        before_action do # load first
        end
        helper do
        end
      end

      module Guarded
        extend ActiveSupport::Concern

        included do
          content_security_policy do |policy|
            policy.script_src :self, *script_hashes
          end
        end

        before_action do
        end
      end
    RUBY
  end

  # A block of ActiveSupport.on_load runs on the class that loads under its
  # name: its defs are that class's, and a block with none runs on it.
  def test_a_block_of_on_load_runs_on_the_class_that_loads
    instance_of = ->(name) { { "<on_load:active_record>" => "singleton(::ActiveRecord::Base)", "<on_load:action_mailer>" => "singleton(::ActionMailer::Base)" }[name] }
    assert_equal <<~RUBY, annotate(<<~RUBY, instance_of: instance_of)
      ActiveSupport.on_load :active_record do # @implements ::ActiveRecord::Base
        def archived? = false
      end

      ActiveSupport.on_load(:action_mailer) do # @type self: singleton(::ActionMailer::Base)
        include Stamps
      end

      ActiveSupport.on_load(:unknown) do
        include Stamps
      end
    RUBY
      ActiveSupport.on_load :active_record do
        def archived? = false
      end

      ActiveSupport.on_load(:action_mailer) do
        include Stamps
      end

      ActiveSupport.on_load(:unknown) do
        include Stamps
      end
    RUBY
  end

  # The block of `has_many :items do` in a concern's included block makes
  # its module in the class that includes the concern.
  def test_an_association_block_in_a_concern_is_the_including_models
    instance_of = ->(name) { name == "Listed" ? "::Order" : nil }
    self_of = ->(name) { name == "Order::ItemsAssociationExtension" ? "::LineItem::ActiveRecord_Associations_CollectionProxy & ::Order::ItemsAssociationExtension" : nil }
    assert_equal <<~RUBY, annotate(<<~RUBY, self_of: self_of, instance_of: instance_of)
      module Listed
        extend ActiveSupport::Concern

        included do
          has_many :items do # @implements ::Order::ItemsAssociationExtension
            def first_item # @type self: ::LineItem::ActiveRecord_Associations_CollectionProxy & ::Order::ItemsAssociationExtension
              first
            end
          end
        end
      end
    RUBY
      module Listed
        extend ActiveSupport::Concern

        included do
          has_many :items do
            def first_item
              first
            end
          end
        end
      end
    RUBY
  end

  def test_the_shop_reads_with_its_class_methods_and_its_struct_noted
    printable = File.read(File.join(Shop::DIR, "app/models/order/printable.rb"))
    noted = annotate(printable)
    assert_includes noted, "  class_methods do # @implements ::Order::Printable::ClassMethods\n"
    assert_includes noted, "    def printable_count # @type self: singleton(::Order)\n"
    assert_equal printable.lines.size, noted.lines.size
  end

  # A note about self goes at the end of the line the caller names, and
  # Implements then leaves that line, which has a note already.
  def test_a_note_about_self_goes_at_the_end_of_its_line
    text = "class Parcel\n  validate do\n    label\n  end\n\n  def tidy(a,\n           b)\n  end\nend"
    noted = Sigfactory::Implements.noted(text, { 2 => "::Parcel & ::Parcel::_Unsaved", 7 => "::Parcel", 40 => "::Gone" })
    assert_equal "class Parcel\n  validate do # @type self: ::Parcel & ::Parcel::_Unsaved\n    label\n  end\n\n  def tidy(a,\n           b) # @type self: ::Parcel\n  end\nend", noted
    assert_same text, Sigfactory::Implements.noted(text, {})
  end
end
