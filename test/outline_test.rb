# frozen_string_literal: true

require "test_helper"
require "sigfactory/outline"

# What Outline reads from a Ruby text: each class and module with the
# methods Ruby would report once the text is loaded, its constants, and its
# superclass and mixins as written. Where the text does not settle
# something, it reads nothing for it.
class OutlineTest < Minitest::Test
  def outline(text) = Sigfactory::Outline.of(text).to_h { [_1.name, _1] }

  # Each method as "visibility name parameters", the parameters as
  # Method#parameters gives them, a class method with self. in front.
  def methods_of(text, name)
    outline(text).fetch(name).defined_methods.map do |method|
      parameters = method.parameters.map { [_1.kind, _1.name].compact }
      "#{method.visibility} #{"self." if method.singleton}#{method.name} #{parameters.inspect}"
    end
  end

  def test_written_requires_a_name_after_the_separator
    node = ->(text) { Prism.parse(text).value.statements.body.first }
    assert_nil Sigfactory::Outline.written(node.call("Shop::"))
    assert_nil Sigfactory::Outline.written(node.call("::"))
    assert_equal "::Shop::Order", Sigfactory::Outline.written(node.call("::Shop::Order"))
    assert_equal "Shop::Order", Sigfactory::Outline.written(node.call("Shop::Order"))
  end

  # Ruby makes a def at the top of a file a private method of Object;
  # `def self.x` there is the main object's own, and a def in a block or
  # under a condition is not settled by the text.
  def test_a_def_at_the_top_is_a_private_method_of_object
    text = <<~RUBY
      def sign_in_as(user, password: "secret")
        user
      end

      def self.only_main = 1

      if ENV["CI"]
        def maybe = 1
      end

      [1].each do
        def in_block = 1
      end
    RUBY
    assert_equal [%(private sign_in_as [["req", "user"], ["key", "password"]])], methods_of(text, "Object")
    assert_equal "class", outline(text).fetch("Object").kind
    refute outline("x = 1\n").key?("Object")
  end

  def test_a_name_comes_from_the_nesting_it_is_written_in
    found = outline(<<~RUBY)
      module Shop
        class Receipt
          class Line
          end
        end
        class ::Ledger
        end
        class Admin::Report
          class Page
          end
        end
      end
      class Shop::Refund
      end
      Shop::Note = 1
    RUBY
    # Admin::Report inside Shop is Shop::Admin::Report or Admin::Report,
    # depending on which Admin another file defines.
    assert_equal %w[Shop Shop::Receipt Shop::Receipt::Line Ledger Shop::Refund], found.keys
    assert_equal %w[module class class class class], found.values.map(&:kind)
  end

  def test_a_superclass_and_mixins_are_kept_as_written_with_their_nesting
    found = outline(<<~RUBY).fetch("Shop::OrderTest")
      module Shop
        class OrderTest < ActiveSupport::TestCase
          include Helpers, ::Fixtures
          include Helpers
          extend Macros
          class << self
            include Probes
          end
        end
      end
    RUBY
    reference = Sigfactory::Outline::Reference
    assert_equal reference.new(path: "ActiveSupport::TestCase", nesting: ["Shop"]), found.superclass
    # include A, B puts A first among the ancestors, so B is mixed in first.
    assert_equal [reference.new(path: "::Fixtures", nesting: %w[Shop::OrderTest Shop]), reference.new(path: "Helpers", nesting: %w[Shop::OrderTest Shop])],
                 found.includes
    assert_equal %w[Macros Probes], found.extends.map(&:path)
  end

  def test_extend_self_names_the_module_itself
    assert_equal ["::Shop::Pricing"], outline("module Shop\n  module Pricing\n    extend self\n  end\nend\n").fetch("Shop::Pricing").extends.map(&:path)
  end

  def test_constants_keep_private_ones_apart_and_leave_out_classes
    found = outline(<<~RUBY).fetch("Shop")
      module Shop
        RATES = { domestic: 5 }.freeze
        LIMIT ||= 3
        SECRET = "x"
        private_constant :SECRET
        class Receipt; end
        Point = Struct.new(:x)
      end
    RUBY
    assert_equal %w[LIMIT RATES], found.constants
    assert_equal %w[SECRET], found.private_constants
  end

  def test_parameters_read_as_method_parameters_gives_them
    assert_equal [
      %(public all [["req", "a"], ["req"], ["opt", "b"], ["rest", "c"], ["req", "d"], ["keyreq", "e"], ["key", "f"], ["keyrest", "g"], ["block", "h"]]),
      %(public anonymous [["rest", "*"], ["keyrest", "**"], ["block", "&"]]),
      %(public endless [])
    ], methods_of(<<~RUBY, "Shop")
      module Shop
        def all(a, (x, y), b = 1, *c, d, e:, f: 2, **g, &h); end
        def anonymous(*, **, &); end
        def endless = 1
      end
    RUBY
    assert_equal [
      %(public forward [["rest", "*"], ["keyrest", "**"], ["block", "&"]]),
      %(public lead [["req", "a"], ["rest", "*"], ["keyrest", "**"], ["block", "&"]]),
      %(public none [["nokey"]])
    ], methods_of(<<~RUBY, "Shop")
      module Shop
        def forward(...) = nil
        def lead(a, ...) = nil
        def none(**nil); end
      end
    RUBY
  end

  def test_visibility_follows_each_form_ruby_has
    assert_equal [
      "private a1 []", "private a2 []", "private b1 []", "private b2 []", "public c1 []", "private c2 []", "private c3 []",
      "protected d1 []", "private e1 []", "public e2 []", "private initialize []", "private initialize_copy [[\"req\", \"other\"]]",
      "public self.f1 []", "private self.f2 []"
    ], methods_of(<<~RUBY, "Shop::Receipt")
      module Shop
        class Receipt
          def a1; end
          def a2; end
          private :a1, "a2"
          def b1; end
          def b2; end
          private [:b1, :b2]
          def c1; end
          private def c2; end
          private
          def c3; end
          def initialize_copy(other); end
          def self.f1; end
          protected
          def d1; end
          public
          def initialize; end
          private def e1; end
          def e2; end
          def self.f2; end
          private_class_method :f2
        end
      end
    RUBY
  end

  def test_private_def_self_names_the_instance_method_as_ruby_does
    assert_equal ["private x []", "public self.x []"], methods_of(<<~RUBY, "Shop")
      class Shop
        def x; end
        private def self.x; end
      end
    RUBY
  end

  def test_initialize_is_private_until_made_public
    assert_equal ["public initialize []"], methods_of("class Shop\n  def initialize; end\n  public :initialize\nend\n", "Shop")
  end

  def test_class_methods_come_from_def_self_and_class_shovel_self
    assert_equal [
      "public self.build [[\"rest\", \"args\"]]", "public self.count []", "public self.count= [[\"req\"]]",
      "private self.hidden []", "private self.made []", "public self.reset []"
    ], methods_of(<<~RUBY, "Shop")
      class Shop
        private
        def self.build(*args); end
        class << self
          attr_accessor :count
          def reset; end
          private
          def hidden; end
        end
        private_class_method def self.made; end
      end
    RUBY
  end

  def test_only_instance_attribute_writers_can_change_an_instance_variable
    text = <<~RUBY
      class Shop
        attr_accessor :count
        attr_reader :label
        private attr_writer "price"
        class << self
          attr_accessor :total
        end
      end
    RUBY
    assert_equal [["::Shop", "@count"], ["::Shop", "@price"]], Sigfactory::Outline.attribute_writers(text)
  end

  def test_an_alias_names_the_def_it_copies_while_the_def_holds_its_name
    text = <<~RUBY
      class Crate
        def weight = 1
        alias mass weight
        alias_method :load, :weight
        def label = "a"
        alias tag label
        def label = :b
        alias heavy? missing
        class << self
          def make = new
          alias build make
        end
      end
      module Packing
        def wrap = 1
        alias cover wrap
        def cover = 2
      end
    RUBY
    assert_equal [["::Crate", "build", true, "make"], ["::Crate", "load", false, "weight"], ["::Crate", "mass", false, "weight"]],
                 Sigfactory::Outline.aliases(text)
  end

  def test_the_delegate_lines_of_a_concerns_included_block
    text = <<~RUBY
      module Shop
        module Boxed
          extend ActiveSupport::Concern

          included do
            delegate :label, to: :box, allow_nil: true
            delegate :name, to: :box
            def name = "boxed"
          end
        end

        module Plain
          included do
            delegate :size, to: :box
          end
        end

        module Given
          extend ActiveSupport::Concern

          included do |base|
            delegate :code, to: :box
          end
        end
      end
    RUBY
    assert_equal [["Shop::Boxed", "label", "label", "box", true]], Sigfactory::Outline.included_delegations(text)
  end

  def test_the_names_a_text_may_define_on_the_class_a_block_runs_on
    text = <<~RUBY
      module Shop
        module Overrides
          extend ActiveSupport::Concern
          included do
            def percent = "x"
            attr_accessor :label
            alias_method :rate, :percent
          end
          def own = 1
        end
      end
      Box.class_eval "def size = 2"
      [1].each { def anywhere = 1 }
    RUBY
    assert_equal [%w[anywhere size], { "Shop::Overrides" => %w[label label= percent rate] }, false], Sigfactory::Outline.block_names(text)
    assert_equal [[], { "M" => ["name"] }, false], Sigfactory::Outline.block_names("module M\n  included { define_method(:name) { 1 } }\nend\n")
    assert Sigfactory::Outline.block_names("module M\n  included { define_method(field) { 1 } }\nend\n").last
    assert Sigfactory::Outline.block_names("Box.class_eval \"def \#{field} = 1\"\n").last
    assert Sigfactory::Outline.block_names("def broken(\n").last
    assert_equal [[], {}, false], Sigfactory::Outline.block_names("class Box\n  def own = 1\nend\n")
    made = "M = Module.new do\n  extend ActiveSupport::Concern\n  included { def percent = 1 }\nend\n"
    assert_equal [["percent"], {}, false], Sigfactory::Outline.block_names(made), "a module with no name of its own may be any class's"
  end

  def test_the_delegate_lines_a_text_leaves_in_place
    text = <<~RUBY
      class Shop
        delegate :label, :weigh, to: :box
        delegate :label, to: :@box, prefix: :held, allow_nil: true
        delegate :code, to: :box, allow_nil: maybe?
        delegate :name, to: :box
        def name = "shop"
        class << self
          delegate :count, to: :all
        end
      end
    RUBY
    assert_equal [["::Shop", "code", "code", "box", nil], ["::Shop", "held_label", "label", "@box", true], ["::Shop", "label", "label", "box", false],
                  ["::Shop", "weigh", "weigh", "box", false]],
                 Sigfactory::Outline.delegations(text)
  end

  def test_the_attribute_readers_a_text_leaves_in_place
    text = <<~RUBY
      class Shop
        attr_accessor :count
        attr_reader :label, "size"
        attr_reader :total
        def total = 0
        attr_reader :code
        alias_method :code, :label
        class << self
          attr_reader :open
        end
      end
    RUBY
    assert_equal [["::Shop", "code", "@label"], ["::Shop", "count", "@count"], ["::Shop", "label", "@label"], ["::Shop", "size", "@size"]],
                 Sigfactory::Outline.attribute_readers(text)
  end

  def test_attributes_take_the_visibility_around_them
    assert_equal [
      "public a []", "public a= [[\"req\"]]", "public b []", "private c []", "private c= [[\"req\"]]", "public d= [[\"req\"]]", "private e []"
    ], methods_of(<<~RUBY, "Shop")
      class Shop
        attr_accessor :a
        attr :b
        private attr_accessor :c
        attr_writer "d"
        private
        attr_reader :e
        attr_reader name_of_something
      end
    RUBY
  end

  def test_module_function_makes_a_private_copy_and_a_public_class_method
    assert_equal [
      "private quote [[\"req\", \"parcel\"]]", "private rate []", "public tax []",
      "public self.quote [[\"req\", \"parcel\"]]", "public self.rate []"
    ], methods_of(<<~RUBY, "Pricing")
      module Pricing
        def rate; end
        module_function :rate
        module_function
        def quote(parcel); end
        public
        def tax; end
      end
    RUBY
  end

  # A class kept the name as it was before Ruby 4.1, and a module never did.
  def test_an_alias_of_the_definition_the_name_has_is_what_this_ruby_makes_of_it
    %w[class module].each_with_index do |kind, index|
      name = "AliasedAgain#{index}"
      text = "#{kind} #{name}\n  def price = 1\n  private alias_method :cost, :price\n  alias cost price\nend\n"
      eval(text, TOPLEVEL_BINDING)
      read = Sigfactory::Outline.of(text).first.defined_methods.find { _1.name == "cost" }

      assert_equal Object.const_get(name).private_method_defined?(:cost) ? "private" : "public", read.visibility, text
    end
  end

  def test_an_alias_copies_the_method_with_its_visibility
    assert_equal [
      "public cost [[\"req\", \"parcel\"]]", "private fee [[\"req\", \"parcel\"]]", "public name [[\"rest\", \"*\"], [\"keyrest\", \"**\"], [\"block\", \"&\"]]",
      "private price [[\"req\", \"parcel\"]]",
      "private rate [[\"req\", \"parcel\"]]", "public to_s [[\"rest\", \"*\"], [\"keyrest\", \"**\"], [\"block\", \"&\"]]", "public total [[\"req\", \"parcel\"]]"
    ], methods_of(<<~RUBY, "Quote")
      class Quote
        def rate(parcel); end
        alias cost rate
        private :rate
        alias_method :price, :rate
        alias fee rate
        alias_method :total, :cost
        alias to_s inspect
        alias_method :name, some_name
      end
    RUBY
  end

  # The names are the ones Active Support 8.1 defines for the same class.
  def test_the_attributes_active_support_defines_on_a_class_and_its_instances
    text = <<~RUBY
      class Shop
        private
        class_attribute :a
        class_attribute :b, instance_accessor: false
        class_attribute :c, instance_accessor: false, instance_reader: true
        class_attribute :d, instance_predicate: false, instance_writer: false
        class_attribute :e, instance_reader: false
        class_attribute :f, instance_accessor: nil
        mattr_accessor :m, default: 1
        mattr_accessor :n, instance_accessor: false, instance_reader: true
        cattr_accessor :o, instance_reader: false
        cattr_reader :q
        thread_mattr_accessor :t
        attr_internal :i
        singleton_class.attr_accessor :s
      end
    RUBY
    defined = Sigfactory::Outline.of(text).fetch(0).defined_methods
    assert_equal ["public"], defined.map(&:visibility).uniq
    assert_equal %w[a a= a? c c? d e= i i= m m= o= q t t=], defined.reject(&:singleton).map(&:name)
    assert_equal %w[a a= a? b b= b? c c= c? d d= e e= e? f f= f? m m= n n= o o= q s s= t t=], defined.select(&:singleton).map(&:name)
  end

  def test_an_attribute_whose_options_the_text_does_not_settle_is_the_classs_alone
    text = <<~RUBY
      class Shop
        class_attribute :a, instance_writer: writable?
        cattr_accessor :b, **options
        class_attribute name_of_it
        class_attribute :late if late?
      end
      module Rates
        class_attribute :c
        mattr_reader :d
      end
    RUBY
    names = Sigfactory::Outline.of(text).to_h { |space| [space.name, space.defined_methods.map { "#{"self." if _1.singleton}#{_1.name}" }] }
    assert_equal({ "Shop" => %w[self.a self.a= self.b self.b=], "Rates" => %w[d self.d] }, names)
  end

  def test_the_macros_of_active_support_are_the_ones_redefined_reads
    redefined = Sigfactory::Redefined
    reader = Sigfactory::Outline::Reader
    assert_equal redefined::MACROS.slice(*redefined::BOTH_SIDES).except(:config_accessor), reader::SHARED_ATTRIBUTES
    assert_equal redefined::MACROS.select { |name, _| name.start_with?("attr_internal") }, reader::INTERNAL_ATTRIBUTES
  end

  # Another definer of the name in the text takes the reader's place.
  def test_an_attribute_that_a_class_attribute_replaces_is_no_reader_of_a_variable
    text = "class Shop\n  attr_accessor :a, :b\n  class_attribute :a\n  alias b inspect\nend\n"
    assert_equal [], Sigfactory::Outline.attribute_readers(text)
  end

  def test_undef_and_remove_method_take_a_method_away
    assert_equal ["public kept []"], methods_of(<<~RUBY, "Shop")
      class Shop
        def a; end
        def b; end
        def c; end
        def kept; end
        undef a
        remove_method :b
        undef_method "c"
      end
    RUBY
  end

  def test_a_later_def_replaces_an_earlier_one
    assert_equal ["public total [[\"req\", \"tax\"]]"], methods_of(<<~RUBY, "Shop")
      class Shop
        def total; end
        private :total
        def total(tax); end
      end
    RUBY
  end

  def test_struct_and_data_make_classes_with_their_members
    found = outline(<<~RUBY)
      module Shop
        Dimensions = Struct.new(:width, :height, keyword_init: true) do
          def area = width * height
        end
        Parcel = Data.define(:weight) do
          include Measured
        end
        class Box < Struct.new(:size)
          def big? = size > 3
        end
        Loose = Struct.new(*FIELDS)
        Named = Struct.new("Named", :a)
        Odd = Data.define(:a, keyword_init: true)
      end
    RUBY
    record = Sigfactory::Facts::Record
    assert_equal record.new(kind: "struct", fields: %w[width height], keyword_init: true, plain_super: false), found.fetch("Shop::Dimensions").record
    assert_equal record.new(kind: "data", fields: %w[weight], keyword_init: nil, plain_super: false), found.fetch("Shop::Parcel").record
    assert_equal record.new(kind: "struct", fields: %w[size], keyword_init: nil, plain_super: false), found.fetch("Shop::Box").record
    assert_equal ["Struct", ["Shop"]], found.fetch("Shop::Dimensions").superclass.deconstruct
    # The block's constants are the ones around the call, not the class's.
    assert_equal [Sigfactory::Outline::Reference.new(path: "Measured", nesting: ["Shop"])], found.fetch("Shop::Parcel").includes
    assert_equal ["public area []"], methods_of(<<~RUBY, "Shop::Dimensions")
      module Shop
        Dimensions = Struct.new(:width, keyword_init: true) do
          def area = width
        end
      end
    RUBY
    assert_equal %w[Loose Named Odd], found.fetch("Shop").constants
  end

  # define_method's name and parameters are values, a def in a block runs
  # when the block does, and a def under a condition may not run at all.
  def test_what_the_text_does_not_settle_is_left_out
    assert_equal ["public plain []"], methods_of(<<~RUBY, "Shop")
      class Shop
        define_method(:made) { |x| x }
        included do
          def in_block; end
        end
        if ENV["FAST"]
          def conditional; end
        end
        def other.x; end
        def plain; end
      end
    RUBY
  end

  # The methods are held to what Active Support's delegate defines when
  # the text is loaded, in the shop's bundle, which has Active Support.
  def test_delegate_defines_what_active_support_defines
    Shop.require!(self)
    text = <<~RUBY
      class Probe
        private

        attr_reader :content
        delegate :fragment, :title=, to: :content
        delegate :size, to: :content, prefix: true
        delegate :kind, to: :content, prefix: :item, private: true
        class << self
          delegate :store, to: :itself
        end
      end
    RUBY
    report = <<~'RUBY'
      require "active_support"
      require "active_support/core_ext/module/delegation"
      eval($stdin.read)
      %i[public private].each do |visibility|
        [Probe, Probe.singleton_class].each do |owner|
          owner.send(:"#{visibility}_instance_methods", false).sort.each do |name|
            puts "#{visibility} #{"self." if owner.singleton_class?}#{name} #{owner.instance_method(name).parameters.map { _1.map(&:to_s) }.inspect}"
          end
        end
      end
    RUBY
    output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-rbundler/setup", "-e", report, stdin_data: text, chdir: Shop::DIR, unsetenv_others: true)
    assert status.success?, output
    assert_equal output.lines(chomp: true).sort, methods_of(text, "Probe").sort
    assert_equal [], methods_of("class Probe\n  delegate :skipped, to: target\nend\n", "Probe")
  end

  # Ruby itself says what the macros of Forwardable define.
  def test_forwardable_defines_what_ruby_defines
    text = <<~RUBY
      class Probe
        extend Forwardable
        private
        def_delegators :@log, :info, "warn", :title=, :[], :__send__, *%i[debug error]
        def_delegator :@log, :level
        def_instance_delegator :@log, :level, :log_level
        delegate [:size, "first"] => :@list, last: :@list
        instance_delegate %i[min max] => :@list
        protected def_delegators(:@list, :sum, :tally)
        private def_delegator :@list, :pop, :take_one
        class << self
          extend Forwardable
          def_delegators :new, :info
        end
      end
      module Settings
        extend SingleForwardable
        private
        def_delegators :store, :get, :put
        def_delegator :store, :clear, :reset
        def_single_delegators :store, :keys
        delegate size: :store
      end
      class Both
        extend SingleForwardable, Forwardable
        def_delegators :store, :get
        def_single_delegator :store, :put
      end
    RUBY
    report = <<~'RUBY'
      require "forwardable"
      eval($stdin.read)
      [Probe, Settings, Both].flat_map { [_1, _1.singleton_class] }.each do |owner|
        %i[public protected private].each do |visibility|
          owner.send(:"#{visibility}_instance_methods", false).sort.each do |name|
            puts "#{visibility} #{"self." if owner.singleton_class?}#{name} #{owner.instance_method(name).parameters.map { _1.map(&:to_s) }.inspect}"
          end
        end
      end
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-e", report, stdin_data: text)
    assert status.success?, output
    # Ruby 3.4's own file names the parameters, and a later one does not.
    kinds = ->(lines) { lines.map { |line| line.gsub(/\["(\w+)", "[^"]*"\]/, '\1') }.sort }
    assert_equal kinds.call(output.lines(chomp: true)), kinds.call(%w[Probe Settings Both].flat_map { methods_of(text, _1) })
    # Active Support's delegate is another one, and a name of no literal is skipped.
    assert_equal [], methods_of("class Probe\n  delegate size: :@list\n  def_delegators :@list, *NAMES\n  def_delegator :@list, name\n  def_delegators\nend\n", "Probe")
  end

  def test_a_hook_block_defines_its_classes_and_constants_where_it_is_written
    hooked = <<~RUBY
      module Shop
        ActiveSupport.on_load(:action_text_content) do
          class Embed
            KIND = "embed"
            def kind = KIND
          end
          LIMIT = 3
          def on_the_hook_base; end
        end
        Other.on_load(:x) do
          class Skipped; end
        end
      end
      Rails.application.config.to_prepare do
        module Shop::Prepared; end
      end
      Rails.application.config(1).to_prepare do
        class Shop::NotHooked; end
      end
    RUBY
    found = Sigfactory::Outline.of(hooked, hooks: %w[ActiveSupport.on_load Rails.application.config.to_prepare]).to_h { [_1.name, _1] }
    assert_equal %w[Shop Shop::Embed Shop::Prepared], found.keys.sort
    assert_equal [%w[LIMIT], []], [found.fetch("Shop").constants, found.fetch("Shop").defined_methods]
    assert_equal [%w[KIND], %w[kind]], [found.fetch("Shop::Embed").constants, found.fetch("Shop::Embed").defined_methods.map(&:name)]
    assert_equal %w[Shop], outline(hooked).keys
  end

  def test_references_are_the_constants_named_with_their_nesting
    found = Sigfactory::Outline.references(<<~RUBY).map { [_1.path, _1.nesting] }
      module Shop
        class Label < Base
          LIMIT = Tracking::Page.url_for(::Net::HTTP)
          def run = record::Field
        end
        class Admin::Report; Rows; end
      end
    RUBY
    assert_equal [
      ["Base", ["Shop"]], ["Tracking::Page", ["Shop::Label", "Shop"]], ["::Net::HTTP", ["Shop::Label", "Shop"]],
      ["Rows", ["Shop::Admin::Report", "Shop"]]
    ], found
    assert_equal [], Sigfactory::Outline.references("class Shop\n  def broken(\nend\n")
  end

  # Only the booted app can say which class `Migration[8.1]` gives, so the
  # call is kept as written, with the number, for Reflect to make. Any
  # other argument may run code of its own, and is no reference.
  def test_a_constant_called_with_one_number_is_a_reference_and_a_superclass
    text = <<~RUBY
      module Shop
        class AddNotes < ActiveRecord::Migration[ 8.1 ]
        end
        class Other < Base[version]
        end
        class Plain < Versions[8, 1]
        end
      end
    RUBY
    assert_equal ["ActiveRecord::Migration[8.1]", ["Shop"]], Sigfactory::Outline.references(text).map { [_1.path, _1.nesting] }.find { _1.first.end_with?("]") }
    found = outline(text)
    assert_equal "ActiveRecord::Migration[8.1]", found.fetch("Shop::AddNotes").superclass.path
    assert_equal ["Base[version]", "Versions[8, 1]"], [found.fetch("Shop::Other").superclass.path, found.fetch("Shop::Plain").superclass.path]
    assert_equal 1, Sigfactory::Outline.references(text).count { _1.path.end_with?("]") }
  end

  def test_tags_are_the_names_called_on_the_tag_builder
    text = <<~RUBY
      module Badges
        def badge(label)
          tag.status_badge(label, class: "badge") { tag.span(label) }
          view.tag.ignored
          tag(:div).ignored
          tag.Upper
        end
      end
    RUBY
    assert_equal %w[span status_badge], Sigfactory::Outline.tags(text)
    assert_equal [], Sigfactory::Outline.tags("tag.broken(\n")
  end

  def test_a_text_that_does_not_parse_defines_nothing
    assert_equal({}, outline("class Shop\n  def broken(\nend\n"))
  end
  # A write whose value reads the same variable on the same self, and an
  # operator write. A read of another variable, a read in a def of the
  # value, and `||=` are none.
  def test_self_writes_are_the_writes_whose_value_reads_the_variable
    text = <<~RUBY
      class Shelf
        def sort(other)
          @rows = @rows.where(kept: true)
          @rows = other.rows
          @count += 1
          @mark ||= :new
          @box = Class.new { def box = @box }
          @tags = [@tags, @rows].compact
        end
      end
    RUBY
    assert_equal [[3, "@rows"], [5, "@count"], [8, "@tags"]], Sigfactory::Outline.self_writes(text)
    assert_equal [[3, "@rows", "@rows"], [4, "@rows", "@rows"], [5, "@count", "@count"], [8, "@tags", "@rows"], [8, "@tags", "@tags"]].reject { _1 == [4, "@rows", "@rows"] },
                 Sigfactory::Outline.variable_reads(text)
  end

  # A write of a variable is any assignment of it, a target of several, or
  # instance_variable_set with its name as a literal. A read, another
  # variable, and a computed name are no write of it. A write on self in a
  # class is on that class's object; one on another receiver is on none.
  def test_writes_are_the_named_variables_the_text_assigns
    text = <<~RUBY
      class Stamp
        def press(other, name)
          @_seal = :wax
          @_ink ||= :red
          @_count += 1
          @_left, @_right = 1, 2
          other.instance_variable_set(:@_page, 3)
          instance_variable_set("@_sheet", 4)
          instance_variable_set(name, 5)
          @_read
        end
      end
    RUBY
    names = %w[@_seal @_ink @_count @_left @_right @_page @_sheet @_read @_gone]
    assert_equal [["@_count", "Stamp"], ["@_ink", "Stamp"], ["@_left", "Stamp"], ["@_page", nil], ["@_right", "Stamp"], ["@_seal", "Stamp"], ["@_sheet", "Stamp"]],
                 Sigfactory::Outline.writes_on(text, names).sort_by(&:first)
    assert_empty Sigfactory::Outline.writes_on(text, %w[@_read])
    assert_empty Sigfactory::Outline.writes_on("@_seal = (", %w[@_seal])
  end

  # A write in a module, at the top, in class << self, or in a block
  # that can run on another object is on no class's object. A class
  # nested in another is named with its nesting.
  def test_a_write_on_another_self_has_no_class
    text = <<~RUBY
      @_ink = 0
      module Ledger
        def keep = @_ink = 1
        class Page
          def turn = @_ink = 2
          class << self
            def tear = @_ink = 3
          end
          def copy = Page.class_eval { @_ink = 4 }
          def make = Class.new { def ink = @_ink = 5 }
          def each_line = [1].each { @_ink = 6 }
        end
      end
    RUBY
    # Seven writes: at the top, in the module, in class << self, in the
    # blocks of class_eval and Class.new, and two on a Page.
    assert_equal({ nil => 5, "Ledger::Page" => 2 }, Sigfactory::Outline.writes_on(text, %w[@_ink]).map(&:last).tally)
  end

  # An alias copies what Ruby finds first, a prepended module included.
  # An attribute writer writes the variable with no text that names it.
  def test_attribute_writers_write_the_variable_they_name
    writes = ->(line) { Sigfactory::Outline.writes_on("class Desk\n  #{line}\nend\n", %w[@_seal]) }
    ["attr_writer :_seal", "attr_accessor \"_seal\"", "attr_internal_writer :seal", "attr_accessor(*%i[_ink _seal])",
     "NAMES = %i[_seal].freeze\n  attr_writer(*NAMES)", "%i[_seal].each { attr_writer _1 }", "send(:attr_writer, :_seal)",
     "attr_writer :\"_sea\\l\""].each do |line|
      assert_equal [["@_seal", "Desk"]], writes.(line), line
    end
    assert_equal [["@_seal", nil]], Sigfactory::Outline.writes_on("Desk.attr_writer :_seal\n", %w[@_seal])
    assert_equal [["@_seal", nil]], writes.("def a = public_send(:instance_variable_set, :@_seal, 7)")
    assert_empty writes.("def a = instance_variable_get(:@_seal)")
    ["attr_reader :_seal", "attr_writer :seal", "attr_internal_reader :seal", "def _seal = 1"].each { |line| assert_empty writes.(line), line }
  end

  # A write under a name that the text computes counts for the variables
  # that the text spells, and for no other.
  def test_a_reflective_writer_takes_each_variable_that_its_text_spells
    slots = %w[@_request @cache @routes]
    possible = ->(text) { Sigfactory::Outline.writes_on(text, slots, possible: true).uniq }
    [
      "obj.method(:instance_variable_set).call(slot, 7)",
      'obj.method("instance_variable_set").call(slot, 7)',
      "Kernel.instance_method(:instance_variable_set).bind_call(obj, slot, 7)",
      "obj.singleton_class.alias_method(:write_slot, :instance_variable_set)",
      "alias write_slot instance_variable_set",
      'method("instance_" "variable_set").call(slot, 7)',
      'self.method("in" "stance_" "variable_set").call(slot, 7)',
      'obj.method("instance_variable_\\x73et")',
      "obj.instance_variable_set(slot, 7)",
      "obj.public_send(:instance_variable_set, slot, 7)",
      "obj.send(:instance_variable_set, *args)"
    ].each do |source|
      assert_empty possible.call(source), source
      ["%w[cache]", ":cache", "\"@ca\#{rest}\"", "\"@cac\" \"he\""].each { |given| assert_equal [["@cache", nil]], possible.call("slot = #{given}\n#{source}"), "#{given} #{source}" }
      assert_equal [["@_request", nil]], possible.call("slot = :request\n#{source}"), source
    end
    assert_equal [["@cache", nil]], possible.call("obj.public_send(:instance_variable_set, :@cache, 7)")
    # The whole name counts wherever it stands, but for a read.
    assert_equal [["@cache", nil]], possible.call("SLOTS = %w[@cache].freeze")
    assert_empty possible.call("obj.instance_variable_get(:@cache)")
    assert_empty possible.call("obj.instance_variable_set(:@other, 7)")
    assert_empty possible.call("obj.instance_variable_get(slot)")
    assert_empty possible.call("# instance_variable_set")
    assert_empty Sigfactory::Outline.writes_on("slot = :cache\nobj.instance_variable_set(slot, 7)", slots)
  end

  # A string that is run as Ruby writes what its code writes, on any
  # object, and a block may run on the object that the method called with
  # it chooses. A core iterator on a literal keeps self.
  def test_a_string_of_code_and_a_block_may_write_on_another_object
    possible = ->(line) { Sigfactory::Outline.writes_on("class Desk\n  def go(obj, name) = #{line}\nend\n", %w[@_seal @_ink], possible: true).uniq.sort_by(&:first) }
    ["obj.instance_eval('@_seal = 7')", "obj.instance_eval(\"@_seal = \#{name}\")", "obj.instance_eval(\"@_\#{name}al = 7\")", "eval('self.then { @_seal = 7 }')",
     "obj.class.class_eval(\"def \#{name} = @_seal = 7\")", "obj.class.define_method(:go) { @_seal = 7 }", "obj.each { @_seal = 7 }",
     "on(obj) { @_seal = 7 }"].each { |line| assert_equal [["@_seal", nil]], possible.(line), line }
    assert_equal [["@_ink", nil]], possible.("%i[_ink].each { |name| obj.instance_eval(\"@\#{name} = 7\") }")
    assert_empty possible.("obj.instance_eval(\"@\#{name} = 7\")")
    assert_equal [["@_seal", "Desk"]], possible.("[1].each { @_seal = 7 }")
    ["'@_seal is dry'", "\"see @_seal\"", "\"\#{name}@example.com\"", "obj.instance_eval(\"@_\#{name}x = 7\")"].each { assert_empty possible.(_1), _1 }
  end

  def test_prepended_names_the_classes_a_module_may_be_prepended_to
    text = <<~RUBY
      class Own
        prepend Marked
      end
      class Lonely
        class << self
          prepend Marked
        end
      end
      class Single
        singleton_class.prepend(Marked)
      end
      class Included
        include Marked
      end
      Outside.prepend(Marked)
      Opened.class_eval { def x = 1 }
      Sent.send(:prepend, Marked)
    RUBY
    assert_equal %w[Lonely Opened Outside Own Sent Single], Sigfactory::Outline.prepended(text)
  assert_empty Sigfactory::Outline.prepended("class Plain\n  include Marked\nend\n")
  assert_equal %w[Plated], Sigfactory::Outline.prepended("module Plated\n  prepend Marked\nend\n")
  # A hook prepends to whichever class includes the module.
  [
    "module Hooked\n  def self.included(base) = base.prepend(Marked)\nend\n",
    "module Hooked\n  included do\n    prepend Marked\n  end\nend\n",
    "module Hooked\n  def self.included(base)\n    base.send(:prepend, Marked)\n  end\nend\n",
    "prepend Marked\n"
  ].each { assert_equal [Sigfactory::Outline::ANY_CLASS], Sigfactory::Outline.prepended(_1), _1 }
  assert_empty Sigfactory::Outline.prepended("class Box\n  def call(other) = other.send(:width)\nend\n")
end

  # A class is mixed where its statement names a superclass, a body or a
  # def of it calls include, extend, or prepend on self, another class
  # names it as a superclass, or the text mixes a module into it, or may,
  # from outside.
  def test_mixed_names_the_classes_that_are_not_plain
    text = <<~RUBY
      class Plain
        def initialize = @_ink = 1
      end
      class Child < Base
      end
      class Extended
        def initialize = extend(Inks)
      end
      class Included
        include Inks
      end
      class Opened
        class << self
          include Inks
        end
      end
      Outside.include(Inks)
      Reopened.class_eval { }
      Sent.send(:include, Inks)
      Made = Class.new(Maker)
      module Inks
        include Ink
      end
    RUBY
    assert_equal %w[Base Child Extended Included Maker Opened Outside Reopened Sent], Sigfactory::Outline.mixed(text)
    assert_empty Sigfactory::Outline.mixed("class Plain < Object\nend\n")
    # One that only names a superclass has nothing mixed in.
    below = "class Low < High\nend\n\nclass Mixer < High\n  include Loud\nend\n"
    assert_equal %w[High Low Mixer], Sigfactory::Outline.mixed(below)
    assert_equal %w[Mixer], Sigfactory::Outline.mixed(below, bases: false, below: false)
    assert_empty Sigfactory::Outline.mixed("class Plain (\n")
  end

  # A call of a method is a call by its name on any receiver, a write of
  # an attribute, or send, public_send, __send__, or method with the name
  # as a literal, and the name of a writer as a symbol, which any code may
  # send. A def of the name and a computed name are no call.
  def test_with_can_temporarily_replace_the_application
    [
      "Rails.with(application: 7) {}",
      "Shop::Application.superclass.module_parent.with(application: 7) {}",
      "target&.with(**opts) {}",
      "target.with(*args) {}",
      "with(key => 7) {}",
      "def pass(...) = target.with(...)",
      "Object.instance_method(:with).bind_call(target, application: 7) {}",
      "target.public_send(:with, **opts) {}",
      "Rails.try(:with, application: 7) {}",
      "Rails.try!(\"with\", locale: :en) {}",
      ":with.to_proc.call(Rails, application: 7) {}",
      "Rails.then(&:with)",
      "run(Rails, %i[with], application: 7)",
      "def_delegator :target, :with",
      "Rails.instance_eval(\"with(application: 7) { }\")",
      "code = \"\#{target}.with(application: 7) { }\"",
      "Rails.instance_eval(\"self.application = 7\")",
      "Rails.instance_eval <<~CODE\n  send(:with, application: 7) { }\nCODE",
      "Rails.public_send(name, application: 7) {}",
      "Rails.try(name, **opts) {}",
      "Rails.send(\"wi\#{rest}\", *args) {}",
      "Rails.method(name)",
      "name = WORDS.first\nname.to_proc.call(Rails, application: 7) { }",
      "Rails.instance_eval(File.read(path))",
      "eval(code, binding)",
      "Rails.send(key + '=', 7)",
      "NAME = \"\#{KEY}=\"",
      "name = \"\#{key}=\"\nRails.send(name, 7)",
      "alias_method :put, name",
      "delegate(*NAMES, to: :target)",
      "[Rails].each(&name.to_sym)",
      "%w[a with].each { |name| Rails.send(name, application: 7) { } }",
      "Rails.public_send(\"\#{key}=\", 7)",
      "Rails.with_options(application: 7) { with { } }",
      "def with(**given) = super(application: 7)"
    ].each { |text| assert Sigfactory::Outline.calls(text, %w[application=]).any?, text }
    ["mock.with(value)", "target.with(locale: :en) {}", "rescue_from Odd, with: :odd", "STOPWORDS = %w[was with www]", "values.each(&block)", "arg.split(\"=\")", "Rails.instance_eval { root }", "url + \"?q=\"", "\"\#{url}?q=\"", "delegate :name, to: :target", "validates :name, format: { with: /a/ }", "notice = \"Come with (or without) us\"", "record.send(name)", "record.public_send(\"\#{name}_changed?\", **opts)", "record.try(:name)", "record.send(name, 1)", "target.without(application: 7)", "Rails.application"].each do |text|
      refute Sigfactory::Outline.calls(text, %w[application=]).any?, text
    end
  end

  def test_calls_are_the_named_methods_the_text_calls
    text = <<~RUBY
      class Hand
        def press!(stamp) = stamp
        def over(stamp, other, name)
          stamp.set_seal!(other)
          self.seal = other
          stamp.public_send(:ink!, other)
          stamp.send("count!", 1)
          stamp.method(:dab!)
          stamp.send(name, 2)
          [:wipe!]
        end
      end
    RUBY
    names = %w[set_seal! seal= ink! count! dab! press! wipe! gone!]
    assert_equal %w[set_seal! seal= ink! count! dab! wipe!], Sigfactory::Outline.calls(text, names)
    assert_empty Sigfactory::Outline.calls("stamp.set_seal!(", %w[set_seal!])
  end

  # bare_outside: false leaves out a call with no receiver written outside
  # every class and module body, as a test's block holds one; a call with a
  # receiver, and one in a class or module body, still count.
  def test_calls_can_leave_out_bare_calls_outside_every_body
    text = <<~RUBY
      describe "a crate" do
        it { process(box) }
        it { mailer.flush(box) }
      end
      module Helpers
        def again = process(box)
      end
    RUBY
    assert_equal %w[process flush], Sigfactory::Outline.calls(text, %w[process flush])
    assert_equal %w[process flush], Sigfactory::Outline.calls(text, %w[process flush], bare_outside: false)
    assert_equal %w[flush], Sigfactory::Outline.calls(text.sub(/module Helpers.*end\n/m, ""), %w[process flush], bare_outside: false)
  end

  # A block that runs on another self, a FactoryBot definition, whose
  # blocks hand a name on to the record they build, and a def outside
  # every block, which every object answers, still count a bare call.
  def test_calls_count_a_bare_call_whose_self_may_be_a_record
    ["it { crate.instance_eval { process } }", "FactoryBot.define do\n  factory :crate do\n    after(:build) { process }\n  end\nend",
     "Class.new(Crate) do\n  def again = process\nend", "def again = process", "describe Crate do\n  Crate.class_eval { process }\nend"].each do |text|
      assert_equal %w[process], Sigfactory::Outline.calls(text, %w[process], bare_outside: false), text
    end
    assert_empty Sigfactory::Outline.calls("describe Crate do\n  def again = process\n  it { again }\nend", %w[process], bare_outside: false)
  end

  # A module can call on its self what its body calls, writes, defines,
  # or spells as a symbol, on any receiver, over every place it is
  # opened; one that sends a name it does not spell may call any.
  def test_module_calls_are_what_each_module_can_call_on_its_self
    text = <<~RUBY
      module Stamped
        module Inked
          def dab = ink(self.color ||= 1)
          before_save :dry
        end
      end
      class Desk
        module Drawer
          def open(name) = public_send(name)
        end
      end
      module Stamped::Inked
        def wipe; end
      end
    RUBY
    found = Sigfactory::Outline.module_calls(text)
    assert_equal %w[before_save color color= dab dry ink wipe], found.fetch("Stamped::Inked").sort
    assert_equal %w[before_save color color= dab dry ink], found.fetch("Stamped").sort
    assert_nil found.fetch("Desk::Drawer")
    assert_equal({}, Sigfactory::Outline.module_calls("class Desk\nend\n"))
  end
  # A def straight in a block that the caller names as run once is no
  # def in a block; one in a block inside it, one in another block, and
  # one in a module that does not extend the named module still are.
  def test_block_defs_leave_out_the_defs_of_a_block_that_runs_once
    text = <<~RUBY
      module Stamped
        extend ActiveSupport::Concern
        class_methods do
          def latest = 1
          def each_stamp
            [1].each { def inner = 2 }
          end
        end
        included do
          def hooked = 3
        end
      end
      module Plain
        class_methods do
          def other = 1
        end
      end
    RUBY
    assert_equal [4, 5, 6, 10, 15], Sigfactory::Outline.block_defs(text)
    assert_equal [6, 10, 15], Sigfactory::Outline.block_defs(text, once: ["ActiveSupport::Concern#class_methods"])
    assert_equal [4, 5, 6, 10, 15], Sigfactory::Outline.block_defs(text.sub("extend ActiveSupport::Concern", "extend Stamping"), once: ["ActiveSupport::Concern#class_methods"])
  end

  def test_the_defs_of_a_class_that_a_block_opens
    text = <<~RUBY
      Later.run do
        class Desk::Tray
          def one = 1
          class << self
            def two = 2
          end
          [1].each { def three = 3 }
          def four
            def five = 5
          end
          def other.six = 6
        end
        def seven = 7
      end
      module Office
        Spot = Data.define(:x) do
          def eight = 8
        end
        Later.run { Late = Struct.new(:x) { def nine = 9 } }
      end
      class Plain
        def ten = 10
      end
    RUBY
    assert_equal [[3, ["Desk::Tray"]], [5, ["Desk::Tray"]], [8, ["Desk::Tray"]], [17, ["Office::Spot", "Spot"]]], Sigfactory::Outline.opened_in_blocks(text)
    assert_empty Sigfactory::Outline.opened_in_blocks("def (")
    # A constant beside such a class opens nothing.
    assert_equal [[2, ["Spot"]]], Sigfactory::Outline.opened_in_blocks("LIMIT = 1; Spot = Struct.new(:x) do\n  def far = x\nend\n")
  end

  def test_the_names_a_text_opens
    opened = ->(text) { Sigfactory::Outline.opened(text).compact.sort }
    assert_equal %w[A B C D E F G], opened.("class X::A; end; module B; end; C = 1; X::D ||= 2; E, X::F = 1, 2; X.const_set(:G, 1)")
    assert_equal [nil], Sigfactory::Outline.opened("X.const_set(name, 1)")
    assert_equal [nil], Sigfactory::Outline.opened("X.send(:const_set, name, 1)")
    assert_empty Sigfactory::Outline.opened("class (")
  end

  def test_the_defs_of_a_module_that_call_super
    text = <<~RUBY
      module Mark
        def one = super
        def two = [1].map { super() }
        def three = 3 # super
        class Desk
          def four = super
        end
        def self.five = super
      end
    RUBY
    assert_equal [2, 3, 8], Sigfactory::Outline.module_supers(text)
    assert_empty Sigfactory::Outline.module_supers("def one = super")
    assert_empty Sigfactory::Outline.module_supers("module A def super (")
  end

  # The statements a class body runs with literal arguments, and the
  # files the text requires at its top, which every class of the text
  # notes as run where it is written.
  def test_a_class_notes_the_literal_statements_it_runs_and_the_requires_of_its_file
    text = "require \"rails/test_help\"\n\nclass Stamp\n  fixtures :all\n  fixtures name\n  helper(:a, \"b\", 1) { nil }\n  self.fixture_paths = [\"x\"]\n  setup :prepare\nend\n"
    assert_equal ["fixtures :all", "require \"rails/test_help\"", "setup :prepare"], outline(text).fetch("Stamp").ran.sort
  end

  # Active Support's Object#with calls the writer of each keyword.
  def test_calls_reads_the_writers_that_with_runs
    names = ["zone_default=", "zone=", "dispatch"]
    ["Time.with(zone_default: nil) { read }", "Time.with \"zone_default\": nil do read end", "Time&.with(other: 1, zone_default: nil) { read }"].each do |body|
      assert_equal ["zone_default="], Sigfactory::Outline.calls("def a\n#{body}\nend", names), body
    end
    ["Time.with(**given) { read }", "Time.with(*given) { read }", "Time.with *given do read end", "Time.with(name => nil) { read }", "def b(...) = Time.with(...)", "Time.public_send(\"with\", **given) { read }", "Time.send(:with, zone_default: nil) { read }", "render(\"with\")",
     "Time.method(:with).call(**given) { read }", "alias_method :put, :with", "alias put with"].each do |body|
      assert_equal %w[zone_default= zone=], Sigfactory::Outline.calls("class Clock\n#{body}\nend", names), body
    end
    ["expects(:open).with { |*args, **| args }", "receive(:a).with(1, name: 2)", "rescue_from Odd, with: :odd"].each do |body|
      assert_empty Sigfactory::Outline.calls("class Clock\n#{body}\nend", names), body
    end
  end

  # A writer is reached without a call of its name too: by an assignment
  # in another form, by an alias, and by a method of the name that hands
  # super another value.
  def test_calls_names_each_way_to_reach_a_writer
    names = ["request=", "set_request!", "dispatch"]
    ["def a(pair) = (self.request, @rest = pair)", "def a = self.request ||= 7", "alias_method :swap, :request=",
     "alias swap request=", %q(alias_method :swap, :"reque\x73t="), "define_method(:swap, instance_method(:request=))", "delegate :request=, to: :other",
     "def request=(value)\n  super(7)\nend", "def request=(value)\n  value = 7\n  super\nend", "def request=(*v)\n  v[0] = 7\n  super\nend",
     %q(def a = send("req" "uest=", 7)), %q(def a = send("req#{"uest="}", 7))].each do |body|
      assert_equal ["request="], Sigfactory::Outline.calls("class Depot\n#{body}\nend", names), body
    end
    assert_equal ["dispatch"], Sigfactory::Outline.calls("class Depot\nalias_method :run, :dispatch\nend", names)
    assert_equal ["set_request!"], Sigfactory::Outline.calls("class Depot\ndef set_request!(value) = super(7)\nend", names)
    ["def request=(value)\n  log\n  super\nend", "def request=(*)\n  log\n  super\nend", %q(def a = send("req" "uest", 7)), "EVENTS = [:dispatch]", "def a = request", "def dispatch = nil"].each do |body|
      assert_empty Sigfactory::Outline.calls("class Depot\n#{body}\nend", names), body
    end
  end

  def test_the_defs_that_ruby_may_read_late_or_never
    assert_equal [3], Sigfactory::Outline.after_return("def one = 1\nreturn if big\ndef two = 2\n")
    assert_empty Sigfactory::Outline.after_return("def one\n  return 1\nend\ndef two = 2\n")
    assert_equal [3, 4], Sigfactory::Outline.after_return("alias a b\nreturn if big\nalias c d\nCrate.alias_method(:e, :f)\n")
    early = ->(body) { Sigfactory::Outline.called_early("class Box\n#{body}\ndef title = 1\nend") }
    ["EMPTY = new", "EMPTY = Box.new(1)", "EMPTY = title", "ALL = [1].map { self.new(_1) }"].each { assert_equal [3], early.(_1), _1 }
    ["EMPTY = Tag.new", "EMPTY = 1", "def self.make = new"].each { assert_empty early.(_1), _1 }
  end

  def test_the_defs_of_a_class_that_call_super
    text = "class Box\n  def a = super\n  def b = 1\n  def self.c = super()\nend\nmodule Loud\n  def d = super\nend\n"
    assert_equal [2, 4], Sigfactory::Outline.class_supers(text)
    assert_equal [7], Sigfactory::Outline.module_supers(text)
  end

  # The booted app says what a mixer on a constant did, and so on the
  # parameter of a block that runs over constants written out.
  def test_which_mixers_the_booted_app_can_say_the_hosts_of
    known = ->(text) { Sigfactory::Outline.boot_mixers(text, Set["One", "Two"]).size }
    ["One.include(Kept)", "[One, Shop::Two].each { |host| host.include(Kept) }", "[One].each do |host|\n  host.include Kept\n  host.before_action :go\nend",
     "[One].each { |host| host.include(Kept) if ENV['x'] }"].each { |text| assert_equal 1, known.(text), text }
    ["host.include(Kept)", "[One, Three].each { |host| host.include(Kept) }", "[One, other].each { |host| host.include(Kept) }", "[].each { |host| host.include(Kept) }", "list.each { |host| host.include(Kept) }",
     "[One].each { |host| host = other\nhost.include(Kept) }", "[One].each { |host| host, two = both\nhost.include(Kept) }", "[One].each { |host| go { |host| host.include(Kept) } }", "[One].each { |host| binding.local_variable_set(:host, 1)\nhost.include(Kept) }",
     "[One].each { |host| eval(line)\nhost.include(Kept) }", "[One].each { |host| host.new.extend(Kept) }", "[One].each { |(host, two)| host.include(Kept) }", "[One].each { |host = other| host.include(Kept) }", "[One].each { |*host| host.include(Kept) }",
     "[One].each { |two, host| host.include(Kept) }", "[One].map { |host| host.include(Kept) }", "[*One].each { |host| host.include(Kept) }"].each { |text| assert_equal 0, known.(text), text }
  end

  # allocate runs no initialize, so a variable the library sets there is nil.
  def test_a_text_that_allocates_names_the_class_where_it_shows_one
    of = ->(text) { Sigfactory::Outline.allocated(text) }
    assert_equal ["Order"], of.("Order.allocate.new_record?")
    assert_equal ["Order"], of.("Shop::Order.allocate")
    assert_equal [nil], of.("def self.bare = allocate")
    assert_equal [nil], of.("kind.allocate")
    assert_equal [nil], of.("Order.public_send(:allocate)")
    assert_empty of.("# allocate a blob\nOrder.new")
  end

  def test_a_text_spells_the_same_names_one_at_a_time_as_all_at_once
    text = "%i[size].each { define_method(_1) }\nset(\"@_req\#{rest}\")\nsend(\"open\")\n"
    names = %w[size open shut @_request @request]
    tree = Prism.parse(text).value
    assert_equal %w[size open @_request], Sigfactory::Outline.spelled_names(tree, names)
    assert_equal %w[size open @_request], names.flat_map { Sigfactory::Outline.spelled_in(text, [_1]) }
    changed = +"send(:shut)\n"
    assert_empty Sigfactory::Outline.spelled_in(changed, ["open"])
    changed << "send(:open)\n"
    assert_equal ["open"], Sigfactory::Outline.spelled_in(changed, ["open"])
  end

  def test_empty_interpolation_is_only_a_possible_name
    ['"Hea#{}ders"', ':"Hea#{(nil)}ders"', '"Hea#{begin end}ders"'].each do |source|
      node = Prism.parse(source).value.statements.body.first
      assert_nil Sigfactory::Outline.spelled(node)
      assert_equal "Headers", Sigfactory::Outline.spelled(node, nil_as_empty: true)
    end
    ['nil', '"Hea#{suffix}ders"', '"Hea#{log; nil}ders"'].each do |source|
      node = Prism.parse(source).value.statements.body.first
      assert_nil Sigfactory::Outline.spelled(node, nil_as_empty: true)
    end
  end

  def test_literal_interpolation_can_group_one_expression
    read = ->(source) { Sigfactory::Outline.spelled(Prism.parse(source).value.statements.body.first) }
    [
      '"Hea#{("ders")}"',
      ':"Hea#{begin "ders" end}"',
      '"Hea#{(begin ("d" "ers") end)}"'
    ].each do |source|
      assert Sigfactory::Outline.hides_name?(source)
      assert_equal "Headers", read.call(source)
    end
    [
      '"Hea#{(suffix)}"',
      '"Hea#{(log; "ders")}"',
      '"Hea#{begin "ders" rescue fallback end}"',
      '"Hea#{begin "ders" ensure log end}"'
    ].each { |source| assert_nil read.call(source), source }
  end
end
