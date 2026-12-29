# frozen_string_literal: true

# Rank leads from a private free_refusals.json before changing signatures.
# A source is an investigation lead, never evidence for a particular type.
require "json"
require "digest"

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

  # Use the final typing-list from the same baseline. Match individual
  # gaps: a missing parameter does not make the return type a candidate.
  def evidence(inventory)
    raise ArgumentError, "Expected a final typing-list" if inventory["provisional"]

    # Preserve the original order for bin/typing-list --next note IDs.
    prefix = Digest::SHA256.hexdigest(JSON.generate(inventory))[0, 16]
    index = 0
    leads = {}
    inventory.fetch("files").each_value do |rows|
      rows.each do |row|
        subject = row.fetch("subject")
        row.fetch("missing").each do |gap|
          index += 1
          kind, variable = gap.fetch("slot")
          source = case kind
                   when "result" then "app method ::#{subject} returns untyped"
                   when "ivar" then "instance variable #{variable} of ::#{subject.delete_suffix(" #{variable}")}"
                   else
                     "parameter #{gap["name"]} of ::#{subject}" if gap["name"]
                   end
          next unless source

          entry = row.except("missing").merge("gap" => gap.merge("id" => "#{prefix}-#{index}"))
          (leads[source] ||= []) << entry
        end
      end
    end
    raise ArgumentError, "Inventory count mismatch" unless inventory.fetch("counts").fetch("untyped") == index

    leads
  end

  def plan(report, budget, inventory: nil)
    raise ArgumentError, "Expected a positive source budget" unless budget.positive?
    raise ArgumentError, "Incomplete rename run" unless report.fetch("tydy_failed").zero?

    places = report.fetch("places")
    pending = places.transform_values { required(_1) }.compact
    skipped = places.size - pending.size
    if inventory
      missing = evidence(inventory)
      pending.select! { |_, needs| needs.all? { missing.key?(_1) } }
    end
    excluded = places.size - pending.size - skipped if inventory
    requirements = pending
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
    { evidence: missing&.slice(*choices), sources: choices, predictions: predictions.sort, requirements: requirements.slice(*predictions.sort),
      skipped: skipped, excluded_by_inventory: excluded, outside_budget: pending.size,
      limits: "Private leads only. Assumes every selected source resolves its receivers. Verify declarations and rerun rename checks." }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby typing_forecast.rb FREE_REFUSALS.json BUDGET [TYPING_LIST.json]" unless (2..3).cover?(ARGV.size)
  inventory = JSON.parse(File.read(ARGV[2])) if ARGV[2]
  puts JSON.pretty_generate(TypingForecast.plan(JSON.parse(File.read(ARGV.first)), Integer(ARGV[1], 10), inventory:))
end
