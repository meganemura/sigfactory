# frozen_string_literal: true

require_relative "../../lib/sigfactory/core/translator"

# Count translator sites, including host-specific markers that are not
# stored in Program#havocs. Never export paths, names or source snippets.
module Unreadable
  def self.count(texts, hypotheses: [], rails_generated: [])
    translator = Sigfactory::Semantics::Translator.new(hypotheses:, rails_generated:)
    program = translator.translate(texts.keys.sort.map { texts.fetch(_1) }.join("\n"))
    raise "Translation failed" if program.havocs.any? { _1.reason == "parse_error" }

    seen = {}.compare_by_identity
    lines = {}
    kinds = Hash.new { |table, kind| table[kind] = {} }
    sites = 0
    stack = [program]
    until stack.empty?
      value = stack.pop
      next unless value.is_a?(Data) || value.is_a?(Array) || value.is_a?(Hash)
      next if seen[value]

      seen[value] = true
      case value
      when Sigfactory::Semantics::Havoc, Sigfactory::Semantics::HavocAt
        scope = value.is_a?(Sigfactory::Semantics::HavocAt) ? "host" : "global"
        kind = [scope, value.reason.partition(":").first, value.node_class].join(":")
        lines[value.line] = true
        kinds[kind][value.line] = true
        sites += 1
      when Data, Hash then stack.concat(value.to_h.values)
      when Array then stack.concat(value)
      end
    end
    { hypotheses:, files: texts.size, sites:, lines: lines.size, lines_by_kind: kinds.transform_values(&:size) }
  end
end
