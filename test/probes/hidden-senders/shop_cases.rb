# frozen_string_literal: true

# A private method that calls by the name its parameter holds. Every call of
# it writes a symbol, so the send runs those names alone, and only what they
# define takes a type away. The methods take two arguments each: libraries
# of the shop send names of their own with one, which may run any private
# method that takes one.
# The shop's vendored library mixes modules of its own into Rails, whose
# other methods no text of the app shows, so this copy goes without that.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "vendor/tracking/tracking.rb" => File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__))
      .lines.grep_v(/on_load\(:action_mailer\)/).join,
    "app/models/sent_card.rb" => <<~RUBY,
      class SentCard
        def title = "t"
        def size = 1
        def colour = "red"
        def kind = "k"

        def self.paint(name) = define_method(:colour) { 2 }
        def self.label(name, value) = define_method(:kind) { value }
      end
    RUBY
    "app/models/sent_desk.rb" => <<~RUBY,
      class SentDesk
        def write_kind = card_step(:label, :a, 3)
        def write_colour = card_step(:paint, :a)

        private

          def card_step(step, name, *values)
            [step].each { SentCard.public_send(step, name, *values) }
          end
      end
    RUBY
    "test/lib/sent_card_test.rb" => <<~RUBY
      class SentCardTest < ActiveSupport::TestCase
        test "refuses each side" do
          refuse_side(:first, "a")
          refuse_side(:last, "b")
        end

        private

          def refuse_side(side, name)
            assert_raises(ArgumentError) { SentCard.public_send(side, name) }
          end
      end
    RUBY
  }
}.freeze

CASES = [
  ["a name that a sent method defines", nil, "2", "SentCard#colour"],
  ["a name that a sent method defines with a value", nil, "3", "SentCard#kind"],
  ["a name no sent method defines", nil, "\"t\"", "SentCard#title"],
  ["another name no sent method defines", nil, "1", "SentCard#size"]
].freeze
