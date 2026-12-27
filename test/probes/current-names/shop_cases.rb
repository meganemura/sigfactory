# frozen_string_literal: true

# Each pair starts in an empty execution context. The first class to
# read marker supplies the instance for both classes sharing that key.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/first_context.rb" => "class FirstContext < ActiveSupport::CurrentAttributes\n  def marker = 42\nend\n",
    "app/models/second_context.rb" => "class SecondContext < ActiveSupport::CurrentAttributes\n  def self.name = FirstContext.name\n  def marker = 'text'\nend\n",
    "app/models/third_context.rb" => "class ThirdContext < ActiveSupport::CurrentAttributes\n  def marker = 'text'\nend\n",
    "app/models/context_example.rb" => <<~RUBY
      class ContextExample
        def run
          FirstContext.marker
          SecondContext.marker
        end

        def reverse
          SecondContext.marker
          FirstContext.marker
        end

        def control = ThirdContext.marker
      end
    RUBY
  }
}.freeze
CASES = [
  ["the first class claimed the key", nil, "42", "SecondContext.marker"],
  ["the second class claimed the key", nil, "'text'", "FirstContext.marker"],
  ["the first caller", nil, "42", "ContextExample#run"],
  ["the reverse caller", nil, "'text'", "ContextExample#reverse"],
  ["a distinct key", nil, "'text'", "ContextExample#control"],
  ["an independent instance", nil, "'text'", "SecondContext#marker"],
  ["another independent instance", nil, "42", "FirstContext#marker"]
].freeze
