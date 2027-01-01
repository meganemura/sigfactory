# frozen_string_literal: true

# The stats report names unread files. Neither the sample artifact nor the
# public history may carry those names or free text from a target.
module ValueCounts
  def self.from_stats(report)
    return { "reason" => "unsupported" } if report.fetch("total").nil?

    unread = report.fetch("unread")
    raise ArgumentError unless unread.is_a?(Array)

    extract(report.merge("unread" => unread.size))
  end

  def self.extract(report)
    reason = report["reason"]
    return { "reason" => reason } if %w[unsupported file_count_mismatch stats_failed].include?(reason)

    counts = %w[typed total files unread templates_left_out].to_h do |key|
      n = report.fetch(key)
      raise ArgumentError unless n.is_a?(Integer) && n >= 0

      [key, n]
    end
    typed, total, files, unread = counts.values_at("typed", "total", "files", "unread")
    raise ArgumentError if typed > total || unread > files || (files == unread && total.positive?)

    if unread.positive?
      counts["reason"] = "unread_files"
    elsif total.zero?
      counts["reason"] = "no_places"
    else
      counts["percentage"] = typed * 10_000 / total / 100.0
    end
    counts
  end
end
