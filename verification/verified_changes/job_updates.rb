# frozen_string_literal: true

require_relative "job_receivers"

module VerifiedChanges
  class JobUpdates < JobReceivers
    # Diagnose possible associations by selector. No receiver identity
    # follows from a matching declaration.
    def self.selectors(method, scope)
      return :unknown unless scope.is_a?(Prism::CallNode) && !scope.arguments && !scope.block &&
                             scope.receiver.is_a?(Prism::LocalVariableReadNode)
      writes = method.body.body.grep(Prism::LocalVariableWriteNode).select { _1.name == scope.receiver.name }
      return :unknown unless writes.one? && writes.first.location.end_offset < scope.location.start_offset
      find = writes.first.value
      return :unknown unless find.is_a?(Prism::CallNode) && find.name == :find && !find.block &&
                             find.receiver.is_a?(Prism::CallNode)
      [find.receiver.name, scope.name]
    end

    def self.associations(method, scope, edges)
      names = selectors(method, scope)
      return :unknown if names == :unknown
      names.map do |selector|
        matches = edges.select { _1[:name] == selector.to_s && _1[:kind].to_s == "has_many" }
        next :missing if matches.empty?
        next :unsupported_options if matches.all? { _1[:reason] == "unsupported options" }
        matches.one? ? :unconfirmed_owner : :ambiguous
      end
    end

    def self.report(root)
      models = nil
      gaps = []
      direct = []
      summary = inventory(root) do |route, a, b|
        if route == :direct
          direct << a
        else
          models ||= begin
            files = Dir.glob("app/models/**/*.rb", base: root).to_h { |f| [f, File.read(File.join(root, f))] }
            Schema.scan(files, File.read(File.join(root, "db/schema.rb")))[:models]
          end
          gaps << associations(a, b, models.flat_map { _1[:associations] })
        end
      end
      summary.merge(indirect_gaps: gaps, conditional_removal: direct.map { _1 ? :requires_non_null_load : :nil_possible }.tally)
    end

    def self.verify_updates
      Constructor.verify("import JobUpdate", models: ReaderContracts::MODELS +
        %w[StringifyDelta StringifyCaller RestReceiver JobReceiver JobUpdate])
    end
  end
end

if $PROGRAM_NAME == __FILE__
  VerifiedChanges::JobUpdates.verify_updates
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::JobUpdates.report(_1) })
end
