# frozen_string_literal: true

# Count source call sites with a unique declaration in the public inventory.
# Emit only inventory keys and totals. No source locations or application names.
require "json"
require "rbs"

module RailsInlineCalls
  def self.key(declaration)
    declaration.delete_prefix("::").sub(".", "::<<self#")
  end

  def self.report(inventory, files)
    rows = inventory.fetch("rows").group_by { _1["key"] }
    rows.delete(nil)
    candidates = rows.select { |_, entries| entries.any? { _1["visibility"] == "public" } }
    counts = {sites: 0, matched: 0, ambiguous: 0, outside: 0, unresolved: 0}
    hits = Hash.new { |h, k| h[k] = {sites: 0, untyped_result: 0, unchecked: 0} }
    missing = 0
    seen = {}
    files.each do |file|
      path = file.fetch("path")
      raise ArgumentError, "duplicate source file" if seen.key?(path)

      seen[path] = true
      if file.fetch("status") != "typed" || !file["calls"].is_a?(Array)
        missing += 1
        next
      end
      file["calls"].each do |call|
        next if call["built"]

        counts[:sites] += 1
        declarations = Array(call["method_decls"]).map { key(_1) }.uniq
        if declarations.empty?
          counts[:unresolved] += 1
        elsif declarations.none? { candidates.key?(_1) }
          counts[:outside] += 1
        elsif declarations.size > 1 || !candidates.fetch(declarations.first).one?
          counts[:ambiguous] += 1
        else
          counts[:matched] += 1
          entry = hits[declarations.first]
          entry[:sites] += 1
          if call["kind"] != "typed" || !call["return_type"]
            entry[:unchecked] += 1
          elsif call["return_type"] == "untyped"
            entry[:untyped_result] += 1
          end
        end
      end
    end
    result = {commit: inventory.fetch("commit"), files: files.size, missing:, counts:, methods: hits.sort.to_h}
    targets = inventory.fetch("rows").flat_map { _1.fetch("comparisons", {}).keys }.uniq
    unless targets.empty?
      result[:targets] = targets.to_h { |sha| [sha, by_version(sha, candidates, hits)] }
    end
    result
  end

  # Inspect the outer result only. A block or a parameter may have its
  # own return type, and a site does not tell us which overload applies.
  def self.result_kind(row)
    types = row["types"]
    return :unknown unless types.is_a?(Array) && !types.empty?

    kinds = types.map do |type|
      return :unknown unless type.is_a?(String)

      signature = RBS::Parser.parse_method_type(type, require_eof: true)
      return :unknown unless signature

      case signature.type.return_type
      when RBS::Types::Bases::Any then :untyped
      when RBS::Types::Bases::Top then :top
      when RBS::Types::Bases::Void then :void
      else :other
      end
    end
    kinds.uniq.one? ? kinds.first : :mixed
  rescue RBS::ParsingError
    :unknown
  end

  def self.review_status(entries, expected)
    return :not_checked unless entries
    return :review if entries.any? { _1["status"] != expected }

    :no_difference_found
  end

  # Only uniquely matched sites have an inventory row to compare. Count a
  # site once, including when several helpers differ or call super.
  def self.by_version(sha, candidates, hits)
    bodies = Hash.new(0)
    local = Hash.new(0)
    constants = Hash.new(0)
    results = Hash.new(0)
    hits.each do |key, totals|
      row = candidates.fetch(key).first
      status = row.dig("comparisons", sha) || "unreported"
      bodies[status] += totals[:sites]
      next unless status == "same"

      results[result_kind(row)] += totals[:untyped_result] if totals[:untyped_result].positive?
      local[review_status(row.dig("local_calls", sha), "same")] += totals[:sites]
      constants[review_status(row.dig("local_constants", sha), "same_syntax")] += totals[:sites]
    end
    {bodies:, local_calls_on_same_body: local, local_constants_on_same_body: constants,
     untyped_results_on_same_body: results}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby rails_inline_calls.rb INVENTORY.json < CALL_FILES.json" unless ARGV.size == 1
  inventory = JSON.parse(File.read(ARGV.first))
  report = RailsInlineCalls.report(inventory, JSON.parse($stdin.read))
  puts JSON.pretty_generate(report)
  exit 1 if report[:files].zero? || report[:missing].positive?
end
