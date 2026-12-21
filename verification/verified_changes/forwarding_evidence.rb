# frozen_string_literal: true

require_relative "direct_reader"

module VerifiedChanges
  # Each non-symbol slot is a reviewed definition identifier. For local
  # definitions use the pair of lexical owner and exact Prism definition.
  class ForwardingEvidence
    Unknown = BehavioralDiff::Unknown

    def self.check(before, after, name, column, left:, right:, after_column: column)
      ids = {}
      index = ->(key) { ids[key] ||= ids.size }
      good = true
      projections = [before, after].zip([left, right]).map do |text, evidence|
        source = DirectReader.new(text, partial: true)
        steps, field, = source.path(name)
        path = steps.map do |step|
          expected = [source.owner, source.methods_by_name.fetch(step).slice]
          chain = evidence.fetch(step) { raise Unknown, "missing lookup" }
          raise Unknown, "invalid chain" unless chain.is_a?(Array)
          good &&= chain.find { _1 != :miss } == expected
          slots = chain.map do |slot|
            case slot
            when :miss, :blocked then "some .#{slot}"
            when nil then "none"
            when Array then "some (.body #{index.call(slot)})"
            else raise Unknown, "invalid slot"
            end
          end
          "⟨#{index.call(expected)}, [#{slots.join(', ')}]⟩"
        end
        [source, steps.last, field, "[#{path.join(', ')}]"]
      end
      (a, last, field, l), (b, final, target, r) = projections
      raise Unknown, "different field or owner" unless [a.owner, a.kind, field] == [b.owner, b.kind, target]
      code = +"import ReaderPath\nopen ReaderPath\ndef lhs : List Step := #{l}\ndef rhs : List Step := #{r}\n"
      code << "example : (passes lhs && passes rhs) = #{good} := by decide\n"
      if good
        code << <<~LEAN
          theorem via {α : Type} {x y : α} (u v : α) (same : x = y) {l r}
              (hl : FitsPath lhs l) (hr : FitsPath rhs r) :
              run x u lhs l = run y v rhs r :=
            preserve u v same (by decide) (by decide) hl hr
        LEAN
      end
      Constructor.verify(code, models: %w[Lookup PartialLookup ReaderPath])
      raise Unknown, "changed or unresolved forwarding target" unless good
      raise Unknown, "different terminal reader" unless a.field(last) == b.field(final)
      DirectReader.validate_column(column, after_column)
      DirectReader.templates([column])
      { status: :conditional, field: field, review: "Validate chain evidence, field lookup, loaded cell and decoder" }
    rescue Unknown => e
      { status: :unknown, review: e.message }
    end
  end
end
