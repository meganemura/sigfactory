# frozen_string_literal: true

require "test_helper"

# The texts of an app with the methods of its own macros written out as
# defs, and the macros that have to stay as they are.
class WrittenOutTest < Minitest::Test
  TEXTED = <<~RUBY
    module Texted
      def has_text(name, strict: strict_by_default)
        class_eval <<~CODE, __FILE__, __LINE__ + 1
          # The text, or a new one.
          def \#{name}
            text_\#{name} || build_text_\#{name}
          end

          def \#{name}?
            text_\#{name}.present?
          end
        CODE

        has_one :"text_\#{name}"
      end
    end
  RUBY
  PLACED = <<~RUBY
    module Placed
      def placed_in(parent, through:)
        define_method :place do
          send(parent)
        end

        define_method :"\#{parent}_mates" do |*others|
          # Without this one.
          place.send(through).excluding(self, *others)
        end

        private :place
      end
    end
  RUBY
  PAGE = "class Page < ApplicationRecord\n  has_text :body # shown\n  def title = 1\nend\n"
  LEAF = "class Leaf < ApplicationRecord\n  placed_in :book, through: :leaves\nend\n"
  PLACES = {
    %w[Page body] => ["texted.rb", 5], %w[Page body?] => ["texted.rb", 9],
    %w[Leaf place] => ["placed.rb", 3], %w[Leaf book_mates] => ["placed.rb", 7]
  }.freeze

  def test_the_defs_of_a_string_stand_behind_the_call
    found = written({ "texted.rb" => TEXTED, "page.rb" => PAGE })

    assert_equal <<~RUBY, found["page.rb"]
      class Page < ApplicationRecord
        has_text :body; def body; text_body || build_text_body; end; def body?; text_body.present?; end # shown
        def title = 1
      end
    RUBY
    assert_equal <<~RUBY, found["texted.rb"]
      module Texted
        def has_text(name, strict: strict_by_default)
          "_".to_sym










          has_one :"text_\#{name}"
        end
      end
    RUBY
  end

  def test_a_block_becomes_a_def_that_calls_what_the_block_sends
    found = written({ "placed.rb" => PLACED, "leaf.rb" => LEAF })

    assert_equal <<~RUBY, found["leaf.rb"]
      class Leaf < ApplicationRecord
        placed_in :book, through: :leaves; def place; self.book; end; def book_mates(*others) place.leaves.excluding(self, *others); end; private :place
      end
    RUBY
    assert_equal PLACED.lines.size, found["placed.rb"].lines.size
    refute_includes found["placed.rb"], "define_method"
  end

  # Each of these gives a method another body, or runs the macro another
  # time, or gives a parameter another value.
  def test_a_macro_stays_where_its_calls_do_not_say_all
    {
      "a call in a method" => { "again.rb" => "class Page\n  def self.turn = placed_in(:other, through: :leaves)\nend\n" },
      "a call on another object" => { "again.rb" => "Leaf.placed_in(:other, through: :leaves)\n" },
      "a send of a computed name" => { "again.rb" => "class Page\n  def self.turn(name) = Leaf.send(name, :other)\nend\n" },
      "its name as a value" => { "again.rb" => "NAMES = %i[placed_in]\n" },
      "an argument that is no symbol" => { "leaf.rb" => LEAF.sub(":book", "PARENT") },
      "code behind the call" => { "leaf.rb" => LEAF.sub(":leaves", ":leaves if true") },
      "a second def of the name" => { "again.rb" => "class Page\n  def self.placed_in(parent, through:) = nil\nend\n" },
      "a write of the parameter" => { "placed.rb" => PLACED.sub("    define_method :place do", "    parent = :other; define_method :place do") },
      "a constant of the module" => { "placed.rb" => PLACED.sub("send(parent)", "SIZE") },
      "a constant of the module in a string" => { "placed.rb" => PLACED.sub("define_method :place do\n      send(parent)\n    end", "class_eval \"def place = Size.new\", __FILE__, __LINE__") },
      "a local of the block among its parameters" => { "placed.rb" => PLACED.sub("|*others|", "|*others; place|") },
      "a call in a template" => { "_leaf.html.erb" => "def template\nLeaf.placed_in(:other, through: :leaves)\nend\n" },
      "a call in a template that is not read" => { "_leaf.html.haml" => "%p\n  = Leaf.placed_in(:other, through: :leaves)\n" },
      "a send in a template that is not read" => { "_leaf.html.haml" => "%p\n  = Leaf.send(name, :other)\n" },
      "a definer under a condition" => { "placed.rb" => PLACED.sub("    private :place", "    define_method(:other) { 1 } if parent") }
    }.each do |why, texts|
      assert_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }.merge(texts)), why
    end
  end

  def test_ruby_has_to_say_that_the_macro_made_the_method
    assert_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }, places: PLACES.merge(%w[Leaf place] => ["leaf.rb", 3]))
    assert_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }, places: PLACES.except(%w[Leaf place]))
  end

  # A library can run a macro again by a name that it computes. The defs of
  # has_text say every symbol they read in their own name, so the same name
  # is the same def.
  def test_a_library_that_may_run_the_macro
    assert_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }, callers: { "Placed.placed_in" => [%w[a b]] })
    assert_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }, callers: {})
    refute_empty written({ "placed.rb" => PLACED, "leaf.rb" => LEAF }, callers: { "Placed.placed_in" => [[], [nil]] })
    refute_empty written({ "texted.rb" => TEXTED, "page.rb" => PAGE }, callers: { "Texted.has_text" => [nil] })
  end

  def test_the_macros_whose_callers_are_asked
    assert_equal %w[Texted.has_text Placed.placed_in], Sigfactory::WrittenOut.asked([TEXTED, PLACED, PAGE])
  end

  private

  def written(texts, places: PLACES, callers: Hash.new { [] })
    placed = ->(owner, name) { places[[owner, name]]&.then { |path, line| Sigfactory::Facts::Place.new(path:, line:) } }
    Sigfactory::WrittenOut.of(texts, callers, placed)
  end
end
