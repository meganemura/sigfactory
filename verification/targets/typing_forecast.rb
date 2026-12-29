# frozen_string_literal: true

# Rank leads from a private free_refusals.json before changing signatures.
# A source is an investigation lead, never evidence for a particular type.
require "json"

module TypingForecast
  module_function

  # Keep only named application declarations. Template locals and
  # checker-generated view variables may have no matching Ruby declaration.
  OWNER = /::[A-Z]\w*(?:::[A-Z]\w*)*/
  SOURCE = /\A(?:app method #{OWNER}[#.]\S+ returns untyped|parameter \w+ of #{OWNER}[#.]\w+[!?=]?|instance variable @\w+ of #{OWNER})\z/

  def required(rows)
    return if rows.empty?

    rows.map do |_, _, reason, source, _|
      return unless reason.start_with?("the receiver is untyped") && SOURCE.match?(source)
      return if source.include?("::Sigfactory::")

      source
    end.uniq.sort
  end

  def plan(report, budget)
    raise ArgumentError, "Expected a positive source budget" unless budget.positive?
    raise ArgumentError, "Incomplete rename run" unless report.fetch("tydy_failed").zero?

    places = report.fetch("places")
    pending = places.transform_values { required(_1) }.compact
    skipped = places.size - pending.size
    choices = []
    predictions = []
    # Prefer the largest immediate gain per new source, allowing a pair
    # to clear a shared obstacle. Recompute after every selection.
    until pending.empty? || choices.size == budget
      options = pending.values.uniq.select { _1.size <= budget - choices.size }
      break if options.empty?

      sources, targets = options.map do |group|
        [group, pending.select { |_, needs| (needs - group).empty? }.keys.sort]
      end.min_by { |group, names| [-Rational(names.size, group.size), group.size, group] }
      choices.concat(sources)
      predictions.concat(targets)
      pending = pending.except(*targets).transform_values { _1 - sources }
    end
    { sources: choices, predictions: predictions.sort, skipped: skipped, outside_budget: pending.size,
      limits: "Private leads only. Assumes every selected source resolves its receivers. Verify declarations and rerun rename checks." }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby typing_forecast.rb FREE_REFUSALS.json BUDGET" unless ARGV.size == 2
  puts JSON.pretty_generate(TypingForecast.plan(JSON.parse(File.read(ARGV.first)), Integer(ARGV.last, 10)))
end
