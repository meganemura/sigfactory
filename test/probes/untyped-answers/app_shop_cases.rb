# frozen_string_literal: true

# A call by a common name, as `x.present?`, has a type on a value with none
# where no body of the app or its libraries gives another. Here the app gives
# each name a body of its own, each in another way, so no name of these keeps
# its type; the last ones are names it leaves alone.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/models/crate.rb" => <<~RUBY,
    class Crate
      LABELS = %i[start_with? end_with?]
      Lid = Struct.new(:present?, :width)
      def self.flag(name) = define_method(name) { 3 }
      flag :empty?
      alias_method :any?, :object_id
      def none? = @none
      def one? = (1 if @one)
      delegate :all?, to: :lid
      class_eval "def zero? = 4"
      LABELS.each { |label| define_method(label) { 5 } }
      def method_missing(name, ...) = name == :negative? ? 6 : super
      def respond_to_missing?(name, all) = name == :negative? || super
      def lid = @lid ||= Lid.new(2, 3)
    end
  RUBY
  "app/models/crate_reader.rb" => <<~RUBY
    class CrateReader
      def held(x) = x.present?
      def bare(x) = x.empty?
      def some(x) = x.any?
      def nothing(x) = x.none?
      def single(x) = x.one?
      def naught(x) = x.zero?
      def opened(x) = x.start_with?("a")
      def closed(x) = x.end_with?("a")
      def below(x) = x.negative?
      def missing(x) = x.nil?
      def kind(x) = x.is_a?(String)
      def ended(x) = x.key?(:a)
      def counted(x) = x.to_i
      def perhaps(x) = x&.nil?
      def picked(x) = x.key?(:a) { return 1 }
    end
  RUBY
} }.freeze
CASES = [
  ["a member of a Struct", nil, "2", "CrateReader#held"],
  ["a macro of the app", nil, "3", "CrateReader#bare"],
  ["an alias", nil, "8", "CrateReader#some"],
  ["a def that gives a variable", nil, "nil", "CrateReader#nothing"],
  ["a def that may give nil", nil, "nil", "CrateReader#single"],
  ["a string of code", nil, "4", "CrateReader#naught"],
  ["a name of a list", nil, "5", "CrateReader#opened"],
  ["another name of the list", nil, "5", "CrateReader#closed"],
  ["a method_missing", nil, "6", "CrateReader#below"],
  ["a name left alone", nil, "false", "CrateReader#missing"],
  ["a name left alone with an argument", nil, "true", "CrateReader#kind"],
  ["a name left alone after a safe call", nil, "nil", "CrateReader#perhaps"]
].freeze
