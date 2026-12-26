# frozen_string_literal: true

# The instance variable stays an Integer while a different method answers.
changes = [
  "Stats.define_method(:count) { 'two' }",
  "Stats.class_eval { def count = 'two' }",
  "Stats.prepend(Module.new { def count = 'two' })",
  "Stats.class_eval { undef_method(:count); def method_missing(*) = 'two' }",
  "Stats.class_eval { alias_method :count, :text }",
  "Stats.send(:define_method, :count) { 'two' }",
  "Stats.define_method(:other) { 'two' }",
  "Stats.define_singleton_method(:count) { 'two' }",
  "nil"
]
CASES = ["attr_reader :count", "attr_accessor :count", "attr :count", "attr_reader :other, :count"].product(changes).map do |reader, change|
  source = <<~RUBY
    class Stats
      #{reader}
      def initialize = @count = 1
      def text = 'two'
    end
    class Later
      def go = #{change}
    end
  RUBY
  ["#{reader} with #{change}", source, "Later.new.go; Stats.new.count", "Stats#count"]
end
