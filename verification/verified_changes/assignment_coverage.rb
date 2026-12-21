# frozen_string_literal: true

require_relative "method_inputs"

module VerifiedChanges
  module AssignmentCoverage
    BASE = %i[redirect text control union fallback boolean].freeze

    def self.check(root)
      previous = {}
      stages = { baseline: BASE, setter: BASE + [:setter], both: BASE + %i[setter ivar] }
      counts = stages.transform_values do |rules|
        report = MethodInputs.new(rules: rules).report(root)
        current = report[:summaries].to_h { |s| [s[:key], s[:type]] }
        raise "lost or changed summary" unless previous.all? { |key, type| current[key] == type }

        added = current.size - previous.size unless rules.equal?(BASE)
        previous = current
        { methods: current.size, arguments: report[:arguments], added: added }.compact
      end
      { app: File.basename(root), stages: counts }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby assignment_coverage.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::AssignmentCoverage.check(_1) })
end
