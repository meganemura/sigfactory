# frozen_string_literal: true

# Only counts and switches may cross from a target into the history.
module TestCallCounts
  KINDS = %w[typed interface untyped error].freeze
  SWITCHES = %w[check_tests infer_types check_templates].freeze

  def self.extract(report)
    counts = (KINDS + %w[total files unread]).to_h do |name|
      number = report.fetch(name)
      raise ArgumentError unless number.is_a?(Integer) && number >= 0

      [name, number]
    end
    raise ArgumentError unless counts.values_at(*KINDS).sum == counts["total"]
    raise ArgumentError if counts["unread"] > counts["files"]

    SWITCHES.each do |name|
      value = report.fetch(name)
      raise ArgumentError unless [true, false].include?(value)

      counts[name] = value
    end
    counts
  end
end
