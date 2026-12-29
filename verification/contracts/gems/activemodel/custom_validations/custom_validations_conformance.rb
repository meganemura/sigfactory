# frozen_string_literal: true

# Runs checks given to validate, as the name of a method, as a block, and
# as a block with a parameter, on a class of its own that includes Active
# Model's validations, and hands the contract what self was, whether the
# record was valid, and how many checks ran. It loads no application.

require_relative "../../../conformance"

# The checks of each case, in order: whether each is asked, adds an error,
# throws :abort, and gives a true value.
CHECKS = {
  "no check" => [],
  "one that gives false" => [[true, false, false, false]],
  "one that gives true" => [[true, false, false, true]],
  "one that adds" => [[true, true, false, true]],
  "one that adds, then one that does not" => [[true, true, false, true], [true, false, false, true]],
  "one that is not asked" => [[false, true, false, true]],
  "abort, then one that adds" => [[true, false, true, false], [true, true, false, true]],
  "one that adds and aborts" => [[true, true, true, false], [true, false, false, true]]
}.freeze

Contracts::Conformance.run("custom_validations", application: false, plan: :required) do |check|
  require "active_model"

  # A class with the checks that the block adds.
  made = lambda do |&checks|
    Class.new do
      include ActiveModel::Validations
      attr_reader :ran, :seen

      def self.name = "SigfactoryNote"
      def look = @seen = self
      def count = @ran = (@ran || 0) + 1
      class_exec(&checks)
    end
  end

  results = check.observing do
    check.holds("a check that adds an error on one run leaves none behind for the next") do
      note = made.call { attr_accessor(:wrong) && validate { errors.add(:base, "wrong") if wrong } }.new
      note.wrong = true
      first = note.valid?
      note.wrong = false
      [first, note.valid?] == [false, true]
    end
    check.holds("a check with prepend: true runs in front of those before it") do
      order = []
      made.call { validate { order << :first }; validate(prepend: true) { order << :second } }.new.valid?
      order == %i[second first]
    end
    check.holds("a before_validation that aborts makes the record invalid with no error, and valid? does not count an error of an after_validation") do
      around = ->(&callbacks) { made.call { include ActiveModel::Validations::Callbacks; validate { true }; class_exec(&callbacks) }.new.then { |note| [note.valid?, note.errors.size] } }
      [around.call { before_validation { throw :abort } }, around.call { after_validation { errors.add(:base, "late") } }] == [[false, 0], [true, 1]]
    end
    check.holds("validate refuses an option that it does not know, as presence:, beside a name") do
      made.call { validate :look, presence: true }
      false
    rescue ArgumentError
      true
    end
    check.holds("validate reads a first name of :after as the kind of callback, and runs no method of that name") do
      order = []
      note = made.call { define_method(:after) { order << :after }; define_method(:look) { order << :look }; validate(:after, :look); validate { order << :check } }.new
      note.valid? && order == %i[check look]
    end
    forms = {
      "method" => made.call { validate :look },
      "block" => made.call { validate { look } },
      "block with a parameter" => made.call { validate { |record| record.equal?(self) && look } }
    }
    selves = forms.transform_values do |model|
      note = model.new
      note.valid?
      note.seen.equal?(note) ? "record" : note.seen.class.name
    end
    valid = CHECKS.transform_values do |checks|
      model = made.call do
        checks.each do |asked, adds, aborts, gives|
          validate(if: -> { asked }) do
            count
            errors.add(:base, "wrong") if adds
            throw :abort if aborts
            gives
          end
        end
      end
      note = model.new
      [checks, note.valid?, note.ran || 0]
    end
    { "self" => selves, "valid" => valid }
  end
  check.saw(results:)
end
