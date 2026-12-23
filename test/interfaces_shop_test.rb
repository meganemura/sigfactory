# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# With SIGFACTORY_INTERFACES=1, a parameter with no type gets an interface
# of the methods that every run of its body calls on it, and the callers
# have the last word: one that surely passes a value without them is
# refused, and one that may pass such a value takes the interface away. The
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

      def saved(person)
        person.name
      rescue NoMethodError
        "nobody"
      end

      def card(person) = GreetingCard.new(person)

      def note(person) = GreetingNote.new(person)

      def signed(person) = Customer.transaction { person.name }

      def titled(person, long) = long ? person.name + person.title : person.name

      def words(text)
        text.upcase + text.strip
      end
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
    end
  RUBY

  def shop
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/greeting.rb", GREETING)
      Probe.write(dir, "app/models/greeting_card.rb", CARD)
      Probe.write(dir, "app/models/greeting_note.rb", NOTE)
      Probe.write(dir, "app/models/greeting_start.rb", STARTER)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      yield dir
    end
  end

  def with_interfaces
    kept = ENV.fetch("SIGFACTORY_INTERFACES", nil)
    ENV["SIGFACTORY_INTERFACES"] = "1"
    yield
  ensure
    ENV["SIGFACTORY_INTERFACES"] = kept
  end

  def greeting(dir) = File.read(File.join(dir, "sig/sigfactory/greeting.rbs")).scan(/def (\w+): \((.*?)\) \?\{/).to_h

  def lines(out) = out.lines.grep(/greeting/).map(&:chomp)

  def test_a_parameter_gets_what_its_body_asks_and_the_callers_are_held_to_it
    shop do |dir|
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      plain = greeting(dir)
      assert_equal "untyped person", plain.fetch("heading")
      refute_path_exists File.join(dir, "sig/sigfactory/_needs.rbs")
      _status, before, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty lines(before)

      with_interfaces do
        status, _out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        # A value that has no name surely ends heading and closing, nil goes
        # through opening, and nothing is said of guess, whose caller may
        # pass nil, of some, which asks only on one way, and of saved, which
        # takes the exception. note hands its value to an initialize, and
        # card to a new that never runs one. signed asks in a block that runs
        # once. titled asks for a title on one way, so an overload that no caller
        # fits lets its body.
        assert_equal({ "card" => "untyped person", "closing" => "::Sigfactory::_Needs_name person", "guess" => "untyped person", "heading" => "::Sigfactory::_Needs_name person",
                       "note" => "::Sigfactory::_Needs_name person", "opening" => "(::Sigfactory::_Needs_name & ::Object)? person", "saved" => "untyped person", "signed" => "::Sigfactory::_Needs_name person", "some" => "untyped person, untyped short", "titled" => "::Sigfactory::_Needs_name person, untyped long",
                       "words" => "::Sigfactory::_Needs_strip_and_upcase text" }, greeting(dir))
        needs = File.read(File.join(dir, "sig/sigfactory/_needs.rbs"))
        assert_includes File.read(File.join(dir, "sig/sigfactory/greeting.rbs")), <<~RBS.gsub(/^/, "  ")
          def titled: (::Sigfactory::_Needs_name person, untyped long) ?{ (?) -> untyped } -> untyped
                    | (untyped person, untyped long) { (?) -> ::Sigfactory::for_the_body_alone } -> untyped
        RBS
        assert_includes needs, "  type for_the_body_alone = bot\n"
        assert_includes needs, "  interface _Needs_strip_and_upcase\n    def strip: (?) -> untyped\n    def upcase: (?) -> untyped\n  end\n"

        _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
        assert_equal ["app/models/greeting_start.rb:4:40: [error] Cannot pass a value of type `(::Order & ::Order::_Unsaved)` as an argument of type `::Sigfactory::_Needs_name`"], lines(after)
        assert_equal before.lines.sort, (after.lines - lines(after).map { "#{_1}\n" }).sort

        # The checker by itself reads what is written in the same way.
        itself = Sigfactory::Project.open(dir)
        itself.reading(Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS)).libraries.loaded.select { Sigfactory::Signatures::STANDARD_LIBRARIES.include?(_1) })
        said = itself.diagnostics(every: true).map(&:first)
        assert_empty said.map(&:message).grep(/stopped/)
        assert_equal [["app/models/greeting_start.rb", 4]], said.select { _1.message.include?("_Needs_") }.map { [_1.path, _1.line] }

        rows = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::RESULTS))).fetch("interfaces").select { _1.fetch("owner") == "::Greeting" && _1.fetch("parameter") != "long" }.to_h { [_1.fetch("method"), _1] }
        assert_equal ["name"], rows.fetch("heading").fetch("asks")
        assert_equal ["nil"], rows.fetch("opening").fetch("passes")
        assert_equal "the value passed at app/models/greeting_start.rb:10 may have what the body asks for, though its type does not show it", rows.fetch("guess").fetch("reason")
        assert_equal "no method is called on it on every way through the body", rows.fetch("saved").fetch("reason")
        assert_equal %w[interface object untyped], %w[heading opening titled].map { rows.fetch(_1).fetch("body") }
      end

      # The switch is part of the key of what is kept, so turning it off
      # takes the interfaces away again.
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      assert_equal plain, greeting(dir)
      refute_path_exists File.join(dir, "sig/sigfactory/_needs.rbs")
    end
  end
end
