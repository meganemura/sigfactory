# frozen_string_literal: true

require_relative "reader_transforms"

module VerifiedChanges
  class StringifyDelta < ReaderTransforms
    def self.candidate(column, node)
      return unless %i[text string].include?(column[:kind]) && [true, false].include?(column[:required])
      return unless node&.name == :to_s && !node.arguments && !node.safe_navigation? && !node.block
      raw = node.receiver.slice
      tree = Prism.parse(%(#{raw} || ""))
      return unless tree.success? && tree.value.statements.body.one?
      expr = tree.value.statements.body.first
      return unless expr.is_a?(Prism::OrNode) && expr.left.slice == raw &&
                    expr.right.is_a?(Prism::StringNode) && expr.right.unescaped.empty?
      column[:required] ? :preserved : :nil_witness
    end

    def self.verify(results)
      return if results.empty?
      code = +"import StringifyDelta\nopen StringifyDelta\n"
      results.each_with_index do |outcome, i|
        flag = outcome == :preserved ? "(some false)" : "none"
        code << <<~LEAN
          def loaded#{i} := loaded (fun x => x) ⟨.string, #{flag}⟩ rfl
          def caller#{i} := uniform (fun x => x.isNone) #{flag}
          example : (∀ c x, Columns.conforms (Columns.compile ⟨.string, #{flag}⟩) c →
              Columns.read c = some x → stringify x = x) ↔
              #{outcome == :preserved ? "True" : "False"} := by
            exact (uniform (fun x => x) #{flag}).trans (by decide)
          example (x : Text) : stringify x = x.orElse (fun _ => some "") := fallback x
        LEAN
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + ["StringifyDelta"])
    end

    def self.scan(root)
      results = []
      each_transform(root) do |column, node|
        result = candidate(column, node)
        results << result if result
      end
      verify(results)
      { app: File.basename(root), removal: results.tally, fallback_templates: results.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::StringifyDelta.scan(_1) })
end
