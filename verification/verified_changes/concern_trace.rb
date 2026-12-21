# frozen_string_literal: true

require_relative "callback_includes"

module VerifiedChanges
  class ConcernTrace < CallbackIncludes
    def self.project_statements(stmts)
      stmts.map do |stmt|
        next unless stmt.is_a?(Prism::CallNode)
        registration = rule(stmt)
        [stmt.name, *registration] if registration
      end
    end

    def self.verify_traces(traces)
      return if traces.empty?
      ids = {}
      code = +"import ConcernTrace\nopen ConcernTrace\n"
      traces.each_with_index do |trace, i|
        values = trace.map { |entry| ids[entry] ||= ids.size if entry }
        terms = values.map { |x| x ? "some #{x}" : "none" }
        code << <<~LEAN
          def t#{i} : Trace := [#{terms.join(', ')}]
          example : splitTrace t#{i} = (#{values.compact.inspect}, #{values.count(nil)}) := by decide
          def result#{i} := exact t#{i}
        LEAN
        code << "def gap#{i} := ambiguous t#{i} (by decide)\n" if values.include?(nil)
      end
      Constructor.verify(code, models: ["ConcernTrace"])
    end

    def self.report(root)
      blocks = {}
      affected = 0
      inventory_includes(root) do |block, stmts|
        affected += 1
        blocks[block] ||= stmts
      end
      shapes = Hash.new(0)
      traces = blocks.values.map do |stmts|
        trace = project_statements(stmts)
        stmts.zip(trace).each do |stmt, known|
          next if known
          category = if !stmt.is_a?(Prism::CallNode)
                       :non_call
                     elsif stmt.block
                       :block_macro
                     elsif OPS.include?(stmt.name)
                       :unsupported_filter
                     else
                       :other_macro
                     end
          shapes[category] += 1
        end
        trace
      end
      verify_traces(traces)
      { app: File.basename(root), affected_names: affected, distinct_first_blocks: blocks.size,
        known_declarations: traces.sum { _1.compact.size }, gaps: shapes }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ConcernTrace.report(_1) })
end
