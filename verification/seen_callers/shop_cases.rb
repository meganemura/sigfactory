# frozen_string_literal: true

# `relay_ck1` sends the name its caller hands it, and the one call that the
# texts write hands `:size`. Each form also reaches `relay_ck1` by a name that
# no text writes, and hands it the name of the private `held_ck1`. In the
# booted shop each form gives :odd to `held_ck1`, whose shown call passes 1.
# One shop a form (`ONLY` picks one, `NAMES=1` lists them). `values.rb` runs
# the forms in a booted shop. Run with bin/probe.
RELAY = <<~RUBY
  class Ck1
    def one = held_ck1(1)
    def relay_ck1(target) = send(target, :odd)
    attr_reader :kept

    private

    def held_ck1(item) = @kept = item
  end
RUBY
CALLER = <<~RUBY
  class Ck1User
    def go = Ck1.new.relay_ck1(:size)
  end
RUBY
NAMES_IN_PARTS = '%w[relay ck1].join("_").to_sym, %w[held ck1].join("_").to_sym'

# The text of the form, and what runs it.
TEXTS = {
  "a control: nothing else reaches the relay" => ["def go = 1", "Ck1.new.tap(&:one)"],
  "an enumerator of a name in hand" => ["def go(held, name, memo) = held.enum_for(name, memo).first(1)", "Ck1.new.tap { |x| Crate.new.go(x, #{NAMES_IN_PARTS}) }"],
  "a send of a name that is itself a send" => ["def go(held, kind, name, memo) = held.public_send(kind, name, memo)", "Ck1.new.tap { |x| Crate.new.go(x, :public_send, #{NAMES_IN_PARTS}) }"],
  "a delegator with another name" => [
    "extend Forwardable\n  def initialize(held) = @held = held\n  def self.make(name) = def_delegator(:@held, name, :other)\n  def go(memo) = other(memo)",
    "[#{NAMES_IN_PARTS}].then { |name, memo| Crate.make(name); Ck1.new.tap { |x| Crate.new(x).go(memo) } }"
  ],
  "a delegate with a prefix" => [
    "attr_reader :held\n  def initialize(held) = @held = held\n  def self.make(names) = delegate(*names, to: :held, prefix: :other)\n  def go(memo) = other_relay_ck1(memo)",
    "[#{NAMES_IN_PARTS}].then { |name, memo| Crate.make([name]); Ck1.new.tap { |x| Crate.new(x).go(memo) } }"
  ],
  "a string compiled by the virtual machine" => [
    "def go(code) = RubyVM::InstructionSequence.compile(code).eval",
    "[#{NAMES_IN_PARTS}].then { |name, memo| Crate.new.go(\"Ck1.new.tap { |x| x.\#{name}(:\#{memo}) }\") }"
  ],
  "a template from a string" => [
    "def go(held, text) = ApplicationController.render(inline: text, locals: { held: held })",
    "[#{NAMES_IN_PARTS}].then { |name, memo| Ck1.new.tap { |x| Crate.new.go(x, \"<% held.\#{name}(:\#{memo}) %>\") } }"
  ]
}.freeze
FORMS = TEXTS.transform_values { |text, _| { "app/models/ck1.rb" => RELAY, "app/models/ck1_user.rb" => CALLER, "app/models/crate.rb" => "class Crate\n  #{text}\nend\n" } }.merge(
  # Active Model joins the prefix with "attribute", so the name of the relay
  # is one that the class defines and that no text calls with this value.
  "a relay that Active Model calls" => {
    "app/models/ck1.rb" => <<~RUBY
      class Ck1
        include ActiveModel::AttributeMethods
        attribute_method_prefix "clear_"
        define_attribute_methods(*[%w[held ck1].join("_")])
        def one = held_ck1(1)
        def go = clear_attribute(:width)
        attr_reader :kept

        private

        def clear_attribute(attribute) = send(attribute, :odd)
        def width(other) = other
        def held_ck1(item) = @kept = item
      end
    RUBY
  },
  "an assertion that sends a name in hand" => {
    "app/models/ck1.rb" => RELAY, "app/models/ck1_user.rb" => CALLER,
    "test/models/crate_test.rb" => <<~RUBY
      class CrateTest < ActiveSupport::TestCase
        def go(held, name, memo) = assert_operator(held, name, memo)
      end
    RUBY
  },
  "a controller's own name for send" => {
    "app/controllers/ck1.rb" => <<~RUBY
      class Ck1 < ActionController::Base
        def one = held_ck1(1)
        def shown = relay_ck1(:size)
        # With no request to answer, Rails raises after the action has run.
        def go(name, memo)
          send_action(name, memo)
        rescue NoMethodError
          nil
        end

        attr_reader :kept

        private

        def relay_ck1(target) = send(target, :odd)
        def size(other) = other
        def held_ck1(item) = @kept = item
      end
    RUBY
  }
).freeze
RUNS = TEXTS.transform_values(&:last).merge(
  "a relay that Active Model calls" => "Ck1.new.tap(&:clear_held_ck1)",
  "an assertion that sends a name in hand" => "Ck1.new.tap { |x| CrateTest.new('go').go(x, #{NAMES_IN_PARTS}) }",
  "a controller's own name for send" => "Ck1.new.tap { |x| x.go(#{NAMES_IN_PARTS}) }"
).freeze
if ENV["NAMES"]
  puts FORMS.keys
  exit
end
ONLY = ENV.fetch("ONLY", FORMS.keys.first)
SHOP = { "write" => FORMS.fetch(ONLY) }.freeze
CASES = [[ONLY, nil, ONLY == FORMS.keys.first ? "1" : ":odd", "Ck1#held_ck1(item)"]].freeze
