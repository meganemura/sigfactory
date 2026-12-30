# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Where types come from bodies, a parameter with no type gets an interface
# of the methods that every run of its body calls on it, and the callers
# have the last word: one that surely passes a value without them is
# refused, one that may pass nil lets nil through, and any other line takes
# the interface away. The
# classes here are invented; the shop boots with them.
class InterfacesShopTest < Minitest::Test
  GREETING = <<~RUBY
    class Greeting
      def heading(person) = "Dear \#{person.name},"

      def opening(person)
        return "Hello," if person.nil?

        "Hello \#{person.name},"
      end

      def closing(person) = heading(person)

      def guess(person) = "Bye \#{person.name}"

      def some(person, short) = short ? "Bye" : person.name

      def plain(person) = person.nil? ? "Hello" : "Dear \#{person}"

      def saved(person)
        person.name
      rescue NoMethodError
        "nobody"
      end

      def card(person) = GreetingCard.new(person)

      def note(person) = GreetingNote.new(person)

      def signed(person) = Customer.transaction { person.name }

      def titled(person) = @long ? person.name + person.title : person.name

      def strict(person, short) = short ? fail("no") : person.name

      def shown(person, full: false)
        person.name
        person.shoe_size if full
      end

      def kept(person) = person.transaction { person.save! }

      def words(text)
        text.upcase + text.strip
      end
    end
  RUBY
  # A text that the check leaves out may answer a raise in place of Ruby.
  QUIET = <<~RUBY
    class QuietCard < GreetingCard
      def fail(*) = :ok
    end
  RUBY
  # A card never runs its initialize, and a note does.
  CARD = <<~RUBY
    class GreetingCard
      def self.new(person) = allocate

      def initialize(person) = person.name
    end
  RUBY
  NOTE = <<~RUBY
    class GreetingNote
      def initialize(person) = person.name
    end
  RUBY
  STARTER = <<~RUBY
    class GreetingStart
      def self.right = Greeting.new.heading(Customer.first!)

      def self.wrong = Greeting.new.heading(Order.new)

      def self.none = Greeting.new.opening(nil)

      def self.handed = Greeting.new.closing(Customer.first!)

      def self.maybe = Greeting.new.guess(Customer.find_by(id: 1))

      def self.asked = Greeting.new.some(7, true)

      def self.text = Greeting.new.words("a")

      def self.short = Greeting.new.shown(Customer.new)

      def self.full = Greeting.new.shown(Customer.new, full: true)

      def self.titled = Greeting.new.titled(Order.new)

      def self.kept = Greeting.new.kept(Customer.first!)

      def self.unlike = Greeting.new.guess(Order.new)

      # A library that holds one may call it, so its calls here are not all of them.
      def self.shelved = Rails.cache.write("greeting", Greeting.new)
    end
  RUBY

  # Active Record raises for the target of a belongs_to that is of another
  # class, so the class is what these bodies ask for.
  BASKET = <<~RUBY
    class Basket
      def place(customer) = Order.create!(customer: customer)

      def drop(coupon) = Order.new(coupon: coupon)

      def swap(customer) = Order.new(customer: customer)

      def measured(customer)
        customer.shoe_size
        customer.email
        Order.create!(customer: customer)
      end

      def noted(row) = Comment.create!(commentable: row, body: "a")

      def listed(customer) = Order.where(customer: customer)

      def tried(customer)
        Order.create!(customer: customer)
      rescue ActiveRecord::AssociationTypeMismatch
        nil
      end
    end
  RUBY
  BASKET_START = <<~RUBY
    class BasketStart
      def self.right = Basket.new.place(Customer.first!)

      def self.maybe = Basket.new.place(Customer.find_by(id: 1))

      def self.none = Basket.new.drop(nil)

      def self.wrong = Basket.new.swap(Coupon.new)

      # A library that holds one may call it, so its calls here are not all of them.
      def self.shelved = Rails.cache.write("basket", Basket.new)
    end
  RUBY

  def test_empty_hash_given_to_select
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
      Probe.write(dir, "app/models/editor.rb", <<~APP)
        module SelectableFields
          def edit(fields: {})
            filtered(fields)
          end

          private

          def filtered(fields)
            fields.select { |key, value| key && value }
          end
        end

        class Editor
          include SelectableFields

          def extended(value)
            value.test_label
          end

          def guarded(value)
            value.upcase
          end
        end
      APP
      Probe.write(dir, "test/editor_test.rb", <<~APP)
        require "test_helper"
        class EditorTest < ActiveSupport::TestCase
          test "empty" do
            Editor.new.edit(fields: { title: "abc" })
            Editor.new.edit(fields: {})
            Editor.new.edit(fields: 7)
            assert_raises(NoMethodError) { Editor.new.guarded(7) }
            Editor.new.extended(7)
          end
        end

        class Numeric
          def test_label
            "number"
          end
        end
      APP
      Probe.write(dir, "sig/rspec.rbs", <<~RBS)
        module RSpec
          def self.describe: (*untyped) ?{ () -> untyped } -> untyped
          module Core
            class ExampleGroup
            end
          end
        end
      RBS
      Probe.write(dir, "spec/models/editor_spec.rb", <<~SPEC)
        RSpec.describe Editor do
          context "a nested group" do
            it "passes a number" do
              Editor.new.edit(fields: 7)
            end
          end
        end
      SPEC
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      signature = File.read(File.join(dir, "sig/sigfactory/selectable_fields.rbs"))
      assert_match(/editor_test\.rb:6:.*Integer/, out, err)
      assert_match(/editor_spec\.rb:4:.*Integer/, out, err)
      refute_match(/editor_test\.rb:[78]:/, out, err)
      assert_includes signature, "def edit: (?fields: ::Sigfactory::_Needs_select)"
      refute_match(/Empty hash/, out, err)
    end
  end

  def test_a_parameter_handed_to_a_belongs_to_takes_its_class
    shop do |dir|
      Probe.write(dir, "app/models/basket.rb", BASKET)
      Probe.write(dir, "app/models/basket_start.rb", BASKET_START)
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_match(/^gave \d+ parameters? an interface of what the body needs, 1 one of what the object needs, 4 the class that a library or a check takes, 5 the type of the place it is handed on to; \d+ more take any value$/, out)
      # The writer takes nil and false too, and a value that answers the
      # methods on every way is neither. A polymorphic writer takes any
      # record, a query takes keys and lists, and what tried takes comes
      # back from it. The two calls of place pass a customer or nil, and no
      # false.
      assert_equal({ "place" => "::Customer? customer", "drop" => "(::Coupon | false)? coupon", "swap" => "(::Customer | false)? customer",
                     "measured" => "(::Customer & ::Sigfactory::_Needs_shoe_size) customer", "noted" => "untyped row", "listed" => LISTED_CUSTOMERS + " customer",
                     "tried" => "untyped customer" }, File.read(File.join(dir, "sig/sigfactory/basket.rbs")).scan(/def (\w+): \((.*?)\) \?\{/).to_h)
      _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/models/basket_start.rb:8:35: [error] Cannot pass `Coupon` as `customer`: `Basket#swap` needs a value of class `Customer`"], after.lines.grep(/basket/).map(&:chomp)
    end
  end

  # What a query takes for the customer of an order.
  LISTED_CUSTOMERS = "(::Customer | ::Array[::Customer] | ::Customer::ActiveRecord_Relation | ::Customer::ActiveRecord_AssociationRelation | " \
                     "::Customer::ActiveRecord_Associations_CollectionProxy | ::Hash[(::Symbol | ::String), untyped])?"

  # A body that only hands its parameter on keeps its callers to what the
  # place takes, as create! and find_by say it of their own calls.
  SIGNUP = <<~RUBY
    class Signup
      def generate!(name:, email: nil) = Customer.create!(name: name, email: email)

      def found(code) = Coupon.find_by(code: code)

      def twice(name) = [found(name), Customer.create!(name: name)]

      def loud(name)
        Customer.create!(name: name)
        name.upcase
      end

      def maybe(name)
        Customer.create!(name: name) if rand > 0.5
      end

      def logged(name) = Rails.logger.info(name)

      def whose(customer) = Order.create!(customer: customer)

      def symbol!(name) = Customer.create!(name: name)

      def nothing!(name) = Customer.create!(name: name)

      def number!(name) = Customer.create!(name: name)

      def rescued!(name) = Customer.create!(name: name)

      def spare!(name = "Aki") = Customer.create!(name: name)

      def blank!(name = nil) = Customer.create!(name: name)

      def again!(name) = generate!(name: name)

      def listed(names) = Customer.where(name: names)

      def tidied(names)
        tidy!(names)
        Customer.where(name: names)
      end

      def tidy!(names) = names.is_a?(Array) && names.map!(&:to_s)

      def counted!(name)
        seen = [1]
        seen << 2
        Customer.create!(name: name)
      end
    end
  RUBY
  SIGNUP_START = <<~RUBY
    class SignupStart
      def self.right = Signup.new.generate!(name: "Aki", email: nil)

      def self.symbol = Signup.new.symbol!(:aki)

      def self.none = Signup.new.nothing!(Customer.first!.email)

      def self.number = Signup.new.number!(7)

      def self.rescued = (Signup.new.rescued!(8) rescue nil)
    end
  RUBY

  # What a query takes for a name of a customer.
  LISTED = "(::String | ::Array[(::String | nil | ::Range[(::String | nil)])] | ::Set[(::String | nil | ::Range[(::String | nil)])] | " \
           "::Range[(::String | nil)] | ::ActiveRecord::Relation)?"

  def test_a_parameter_that_is_only_handed_on_takes_what_the_place_takes
    shop do |dir|
      Probe.write(dir, "app/models/signup.rb", SIGNUP)
      Probe.write(dir, "app/models/signup_start.rb", SIGNUP_START)
      # A def above answers no call that finds the one below, and one below may answer for the one above.
      Probe.write(dir, "app/models/signup_root.rb", "class SignupRoot\n  def stamp(row) = 1\nend\n")
      Probe.write(dir, "app/models/signup_low.rb", "class SignupLow < SignupRoot\n  def stamp(row) = row.name\nend\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_match(/^gave \d+ parameters an interface of what the body needs, 1 one of what the object needs, 1 the class that a library or a check takes, 11 the type of the place it is handed on to; \d+ more take any value$/, out)
      # A code has a type of the app's own, so its place says nothing.
      # symbol!, nothing!, number!, and rescued! have calls that the checker
      # reads, so they take what those pass, and their bodies are refused for
      # it. blank! hands its default on, and create! takes no nil for a name.
      assert_equal({ "generate!" => "name: ::String, ?email: nil", "again!" => "::String name", "twice" => "::String name", "spare!" => "?::String name",
                     "whose" => "::Customer? customer", "loud" => "::Sigfactory::_Needs_upcase name", "found" => "untyped code", "maybe" => "untyped name",
                     "logged" => "untyped name", "blank!" => "?untyped name", "symbol!" => "::Symbol name", "nothing!" => "::String | nil name",
                     "number!" => "::Integer name", "rescued!" => "::Integer name",
                     # A list may be changed ahead of the query, and then only
                     # its class is sure. What seen holds is not known, and
                     # create! is called on none of it.
                     "listed" => "#{LISTED} names",
                     "tidied" => "(::String | ::Array[untyped] | ::Set[untyped] | ::Range[(::String | nil)] | ::ActiveRecord::Relation)? names", "tidy!" => "untyped names", "counted!" => "::String name" },
                   File.read(File.join(dir, "sig/sigfactory/signup.rbs")).scan(/def ([\w!]+): \((.*?)\) \?\{/).to_h)
      assert_equal ["untyped row", "::Sigfactory::_Needs_name row"], %w[root low].map { File.read(File.join(dir, "sig/sigfactory/signup_#{_1}.rbs"))[/def stamp: \((.*?)\)/, 1] }
      # No part of a Symbol or a number is a String, and create! refuses
      # them there too.
      Probe.write(dir, "app/models/signup_plain.rb", "class SignupPlain\n  def self.symbol = Customer.create!(name: :aki)\n\n  def self.number = Customer.create!(name: 7)\nend\n")
      _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal <<~TEXT, after.lines.grep(/signup/).join
        app/models/signup.rb:21:45: [error] Customer.name takes String, not Symbol.
        app/models/signup.rb:23:23: [error] Cannot find compatible overloading of method `create!` of type `singleton(::Customer)`
        app/models/signup.rb:25:45: [error] Customer.name takes String, not Integer.
        app/models/signup.rb:27:46: [error] Customer.name takes String, not Integer.
        app/models/signup_plain.rb:2:43: [error] Customer.name takes String, not Symbol.
        app/models/signup_plain.rb:4:43: [error] Customer.name takes String, not Integer.
      TEXT
    end
  end

  # The classes of the parameters that an instance variable keeps.
  STORED = <<~RUBY
    class StoredEnvironment
      def initialize(env, label)
        @env, @label = env, label
      end

      def self.from(env) = new(env, "x").address

      def self.nothing = new(nil, JSON.parse("1"))

      def address = @env.address

      def heading = "\#{@label}"
    end

    class StoredTurned
      attr_accessor :env

      def initialize(env) = @env = env

      def turn(other) = self.env = other

      def address = @env.address
    end

    class StoredMailer < ActionMailer::Base
      def receipt(person)
        keep(person)
        mail(to: @person.email)
      end

      private

      def keep(person)
        @person = person
        @person.name
      end
    end
  RUBY

  def test_a_parameter_is_read_on_through_the_variable_that_keeps_it
    shop do |dir|
      Probe.write(dir, "app/models/stored_environment.rb", STORED[/\Aclass StoredEnvironment.*?^end\n/m])
      Probe.write(dir, "app/models/stored_turned.rb", STORED[/^class StoredTurned.*?^end\n/m])
      Probe.write(dir, "app/mailers/stored_mailer.rb", STORED[/^class StoredMailer.*?^end\n/m])
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_match(/an interface of what the body needs, 2 one of what the object needs/, out)
      # `new(nil, ...)` raises nothing, so it lets nil through and gets no
      # line. A call of an attribute writer may store another value.
      assert_equal ["::Sigfactory::_Needs_address? env, ::Sigfactory::_Needs_to_s label", "::Sigfactory::_Needs_address env", "untyped env", "::Sigfactory::_Needs_name person"], stored(dir)
      _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty after.lines.grep(/stored_/)
    end
  end

  def stored(dir)
    texts = %w[stored_environment stored_turned stored_mailer].to_h { [_1, File.read(File.join(dir, "sig/sigfactory/#{_1}.rbs"))] }
    # The overload that callers use, and not the one for the body.
    [["stored_environment", "initialize"], ["stored_environment", "self.from"], ["stored_turned", "initialize"], ["stored_mailer", "keep"]].map do |file, name|
      texts.fetch(file)[/def #{Regexp.escape(name)}: .*(?:\n +\| .*)*/].lines.find { !_1.include?("for_the_body_alone") }.to_s[/\((.*?)\) (?:\?\{|->)/, 1]
    end
  end

  # Each model hands its parameter to a belongs_to, and something else than
  # the writer that Active Record made for that class may take the value.
  TAKEN = {
    "sound_order" => "  def self.give(x) = new(customer: x)\n",
    "topped_order" => "  def self.give(x) = new(customer: x)\n",
    "topped_order_below" => ["ToppedOrder", "  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\n"],
    "same_order" => "  def self.give(x) = new(customer: x)\n",
    "same_order_below" => ["SameOrder", "  belongs_to :customer, optional: true\n"],
    "mixed_order" => "  def give(x)\n    self.customer = x\n  end\n",
    "mixed_order_below" => ["MixedOrder", "  attribute :customer_type, :string\n  belongs_to :customer, polymorphic: true\n"],
    "composed_order" => "  composed_of :customer, class_name: \"String\", mapping: { note: :to_s }, allow_nil: true, converter: ->(value) { value.to_s }\n  def self.give(x) = new(customer: x)\n",
    "tested_order" => "  def self.give(x) = new(customer: x)\n",
  }.freeze

  def test_the_class_of_an_association_that_every_model_below_takes
    shop do |dir|
      TAKEN.each do |name, (above, body)|
        above, body = "ApplicationRecord", "  self.table_name = \"orders\"\n  belongs_to :customer\n#{above}" if body.nil?
        Probe.write(dir, "app/models/#{name}.rb", "class #{name.split("_").map(&:capitalize).join} < #{above}\n#{body}end\n")
      end
      # Nothing loads this class when the app boots.
      Probe.write(dir, "test/tested_order_test.rb", "class TestedOrderBelow < TestedOrder\n  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\nend\n")
      assert_equal %w[same_order sound_order], given(dir)

      # The class changes in code that runs after the boot.
      Probe.write(dir, "app/models/same_order.rb", File.read(File.join(dir, "app/models/same_order.rb")).sub(/^end/, "  def self.turn = belongs_to(:customer, class_name: \"Coupon\", foreign_key: :coupon_id)\nend"))
      assert_equal %w[sound_order], given(dir)
    end
  end

  # The checker reads the template as a method of its view, and gives a line
  # of it with no column.
  def test_a_template_that_passes_nil_takes_away_only_the_interface_it_reaches
    shop do |dir|
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "Sigfactory.check_templates = true\n", mode: "a")
      Probe.write(dir, "app/models/row_text.rb", "class RowText\n  def one(row) = row.id.to_s\n\n  def two(row) = row.id.to_s\nend\n")
      Probe.write(dir, "app/controllers/rows_controller.rb", <<~CODE)
        class RowsController < ActionController::Base
          def show
            @given = Customer.first if params[:a]
          end

          def other = (RowText.new.one(JSON.parse("1")); RowText.new.two(JSON.parse("1")); head(:ok))
        end
      CODE
      Probe.write(dir, "app/views/rows/show.html.erb", "<p>\n<%= RowText.new.one(@given) %></p>\n")
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      written = File.read(File.join(dir, "sig/sigfactory/row_text.rbs"))
      assert_match(/def two: \(::Sigfactory::_Needs\w+ row\)/, written)
      refute_match(/def one: \(::Sigfactory::_Needs\w+ row\)/, written)
    end
  end

  # The models whose parameter has the class of the association.
  def given(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    TAKEN.keys.select { |name| File.read(File.join(dir, "sig/sigfactory/#{name}.rbs")).match?(/^  def (?:self\.)?give: \(\(::Customer \| false\)\? x\)/) }.sort
  end

  def shop
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/greeting.rb", GREETING)
      Probe.write(dir, "app/models/greeting_card.rb", CARD)
      Probe.write(dir, "app/models/greeting_note.rb", NOTE)
      Probe.write(dir, "app/models/greeting_start.rb", STARTER)
      Probe.write(dir, "lib/quiet_card.rb", QUIET)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      yield dir
    end
  end

  # What each method takes in its first overload for the callers.
  def greeting(dir)
    File.read(File.join(dir, "sig/sigfactory/greeting.rbs")).scan(/def (\w+): (.*(?:\n +\| .*)*)/).to_h do |name, overloads|
      [name, overloads.split(/\n +\| /).filter_map { _1[/\A\((.*?)\) \?\{/, 1] }.first]
    end
  end

  TITLED = [[38, "name"], [52, "title"], [67, "name"]].map { |column, name| "app/models/greeting.rb:30:#{column}: [error] Type `(::Order & ::Order::_Unsaved)` does not have method `#{name}`" }.freeze

  def lines(out) = out.lines.grep(/greeting/).map(&:chomp)

  def test_a_parameter_gets_what_its_body_asks_and_the_callers_are_held_to_it
    shop do |dir|
      config = File.join(dir, Sigfactory::Init::CONFIG)
      typed = File.read(config)
      without = typed.sub("Sigfactory.infer_types = true\n", "")
      File.write(config, without)
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      plain = greeting(dir)
      assert_equal "untyped person", plain.fetch("heading")
      refute_path_exists File.join(dir, "sig/sigfactory/_needs.rbs")
      _status, before, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty lines(before)
      File.write(config, typed)

      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_match(/^gave \d+ parameters an interface of what the body needs, 1 one of what the object needs, 4 the type of the place it is handed on to; \d+ more take any value$/, out)
      # A value that has no name surely ends heading and closing, nil goes
      # through opening, and guess takes nil since a caller may pass it, though
      # its body does not. some and strict ask only where short is no true, so what
      # true comes with is any value. Nothing is said of saved, which
      # takes the exception. The calls of kept and titled say the class, so titled
      # is refused where an order has no such method. note hands its value to an initialize, and
      # card to a new that never runs one, so card takes any value, as plain
      # does. signed asks in a block that runs
      # once. guess's body may meet nil, so an overload that no
      # caller fits lets it.
      assert_equal({ "card" => "top person", "closing" => "::Sigfactory::_Needs_name person", "guess" => "::Sigfactory::_Needs_name? person", "heading" => "::Sigfactory::_Needs_name person", "kept" => "::Customer person",
                     "note" => "::Sigfactory::_Needs_name person", "opening" => "(::Sigfactory::_Needs_name & ::Object)? person", "plain" => "::Sigfactory::_Needs_nil_p_and_to_s person", "saved" => "untyped person", "shown" => "::Sigfactory::_Needs_name person, ?full: (false | nil)", "signed" => "::Sigfactory::_Needs_name person", "some" => "top person, true short", "strict" => "top person, true short", "titled" => "::Order & ::Order::_Unsaved person",
                     "words" => "::Sigfactory::_Needs_strip_and_upcase text" }, greeting(dir))
      needs = File.read(File.join(dir, "sig/sigfactory/_needs.rbs"))
      assert_includes File.read(File.join(dir, "sig/sigfactory/greeting.rbs")), <<~RBS.gsub(/^/, "  ")
        def guess: (::Sigfactory::_Needs_name? person) ?{ (?) -> untyped } -> ::String
                 | (untyped person) { (?) -> ::Sigfactory::for_the_body_alone } -> ::String
      RBS
      # Any value may go to plain, and its body calls nil? and to_s, which
      # every object answers.
      assert_includes needs, "  interface _Needs_nil_p_and_to_s\n    def nil?: (?) -> untyped\n    def to_s: (?) -> untyped\n  end\n"
      # What a flag says is an overload of its own.
      assert_includes File.read(File.join(dir, "sig/sigfactory/greeting.rbs")), <<~RBS.gsub(/^/, "  ")
        def shown: (untyped person, ?full: top) { (?) -> ::Sigfactory::for_the_body_alone } -> untyped
                 | (::Sigfactory::_Needs_name person, ?full: (false | nil)) ?{ (?) -> untyped } -> untyped
                 | (::Sigfactory::_Needs_name_and_shoe_size person, ?full: top) ?{ (?) -> untyped } -> untyped
        def signed: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> untyped
        def some: (untyped person, top short) { (?) -> ::Sigfactory::for_the_body_alone } -> untyped
                | (top person, true short) ?{ (?) -> untyped } -> untyped
                | (::Sigfactory::_Needs_name person, top short) ?{ (?) -> untyped } -> untyped
      RBS
      assert_includes needs, "  type for_the_body_alone = bot\n"
      assert_includes needs, "  interface _Needs_strip_and_upcase\n    def strip: (?) -> untyped\n    def upcase: (?) -> untyped\n  end\n"

      _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal [*TITLED,
                    "app/models/greeting_start.rb:4:40: [error] Cannot pass `Order` as `person`: `Greeting#heading` needs a value that answers `name`",
                    "app/models/greeting_start.rb:18:18: [error] `Greeting#shown` takes no such call: `person` has to be a value that answers `name`, and `shoe_size` too when `full` is true",
                    "app/models/greeting_start.rb:24:39: [error] Cannot pass `Order` as `person`: `Greeting#guess` needs a value that answers `name`"], lines(after)
      counted = ->(printed) { printed.reject { _1.start_with?("Not confirmed") }.sort }
      assert_equal counted.(before.lines), counted.(after.lines - lines(after).map { "#{_1}\n" })

      # The checker by itself reads what is written in the same way.
      itself = Sigfactory::Project.open(dir)
      itself.reading(Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS)).libraries.loaded.select { Sigfactory::Signatures::STANDARD_LIBRARIES.include?(_1) })
      said = itself.diagnostics(every: true).map(&:first)
      assert_empty said.map(&:message).grep(/stopped/)
      assert_equal [4, 18, 24], said.select { _1.path == "app/models/greeting_start.rb" && !before.include?(_1.message) }.map(&:line)

      rows = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::RESULTS))).fetch("interfaces").select { _1.fetch("owner") == "::Greeting" && !%w[full short].include?(_1.fetch("parameter")) }.to_h { [_1.fetch("method"), _1] }
      assert_equal ["name"], rows.fetch("heading").fetch("asks")
      assert_equal ["nil"], rows.fetch("opening").fetch("passes")
      assert_equal [["nil"], "untyped"], rows.fetch("guess").values_at("passes", "body")
      assert_equal "no method is called on it on every way through the body", rows.fetch("saved").fetch("reason")
      assert_equal %w[interface object untyped], %w[heading opening guess].map { rows.fetch(_1).fetch("body") }
      # Any object goes through plain, so its parameter is no gap.
      assert_equal [true, "::Sigfactory::_Needs_nil_p_and_to_s", nil], rows.fetch("plain").values_at("any", "takes", "reason")
      assert_equal [true, "top", nil], rows.fetch("card").values_at("any", "takes", "reason")
      refute rows.fetch("saved").key?("any")

      # A parameter with an interface alone is listed apart from the untyped
      # ones. One that takes any value, or has a class, is in neither list.
      status, out, err = Shop.sigfactory(dir, "untyped", "--all")
      assert_equal 0, status, err
      known, left = out.lines(chomp: true).select { _1.match?(/\AGreeting parameter person of method (?:heading|opening|saved|plain|titled|shown)\b/) }.partition { _1.include?(" has an interface alone, ") }
      assert_equal ["heading has an interface alone, ::Sigfactory::_Needs_name", "opening has an interface alone, (::Sigfactory::_Needs_name & ::Object)?",
                    "shown has an interface alone, ::Sigfactory::_Needs_name or ::Sigfactory::_Needs_name_and_shoe_size"], known.map { _1[/(?<=method ).*(?=, since its class is not known: )/] }
      assert_equal "the value passed at app/models/greeting.rb:10 is untyped", known.first[/(?<=known: ).*/]
      assert_equal ["Greeting parameter person of method saved:"], left.map { _1[/.*?:/] }
      _, out, = Shop.sigfactory(dir, "untyped", "--json")
      heading = out.lines.map { JSON.parse(_1) }.select { _1["owner"] == "Greeting" && _1["subject"] == "parameter person of method heading" }
      assert_equal [{ "owner" => "Greeting", "subject" => "parameter person of method heading", "interface" => "::Sigfactory::_Needs_name", "reason" => "the value passed at app/models/greeting.rb:10 is untyped" }], heading

      # The setting is part of the key of what is kept, so turning it off
      # takes the interfaces away again.
      File.write(config, without)
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_equal plain, greeting(dir)
      refute_path_exists File.join(dir, "sig/sigfactory/_needs.rbs")
    end
  end
end
