# frozen_string_literal: true

require_relative "reader_transforms"
require_relative "reader_observations"

module VerifiedChanges
  class EqualityDelta < ReaderTransforms
    Target = Data.define(:owner, :kind, :field, :type, :operand, :literal) do
      def value
        type == :integer_equality ? literal.value : literal.unescaped
      end

      def term
        ReaderObservations.literal_term(type, literal)
      end
    end

    def self.target(text, name, column)
      source = new(text, partial: true)
      field, node = source.expression(name)
      raise Unknown, "expected reader equality" unless node&.name == :==
      type = ReaderObservations.classify(column, node)
      operand = node.arguments&.arguments&.first
      case type
      when :integer_equality, :text_equality then literal = operand
      when :constant_lookup
        definition = { tree: Prism.parse(text).value, method: source.methods_by_name.fetch(name) }
        literal = ReaderObservations.constant_candidate(definition, operand)
        raise Unknown, "unresolved constant" unless column[:kind] == :string && literal
        type = :text_equality
      else raise Unknown, "unsupported equality"
      end
      Target.new(source.owner, source.kind, field, type, operand, literal)
    end

    def self.verify(pairs)
      code = +"import EqualityDelta\nopen EqualityDelta\n"
      rows = pairs.map.with_index do |(a, b), i|
        unless [a.owner, a.kind, a.field, a.type] == [b.owner, b.kind, b.field, b.type]
          raise Unknown, "changed reader or domain"
        end
        changed = a.value != b.value
        expected = changed ? "[(some a#{i}, true, false), (some b#{i}, false, true)]" : "[]"
        code << <<~LEAN
          def a#{i} := #{a.term}
          def b#{i} := #{b.term}
          theorem diff#{i} : witnesses a#{i} b#{i} = #{expected} := by decide
          def exact#{i} := EqualityDelta.complete a#{i} b#{i}
        LEAN
        next [] unless changed
        [{ input: a.value, before: true, after: false }, { input: b.value, before: false, after: true }]
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[LiteralObservation ConstantObservation EqualityDelta]) unless pairs.empty?
      rows
    end

    def self.compare(before, after, name, column)
      pair = [before, after].map { target(_1, name, column) }
      { status: :conditional, witnesses: verify([pair]).first,
        review: "Confirm stable loaded field, comparator, encoding, constant bindings and surrounding edits" }
    rescue Unknown => e
      { status: :unknown, review: e.message }
    end

    def self.inventory(roots)
      pairs = []
      reports = roots.map do |root|
        graph = ReceiverOrigins.new
        graph.declarations(root)
        graph.index(root)
        counts = Hash.new(0)
        Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |file|
          text = File.read(File.join(root, file))
          begin
            source = new(text, partial: true)
          rescue Unknown
            next
          end
          source.methods_by_name.each_key do |name|
            field, node = source.expression(name)
            next unless node&.name == :== && graph.origins(source.owner.to_s, false, field) == [:column]
            col = graph.column(source.owner.to_s, field)
            begin
              a = target(text, name, col)
              loc = a.operand.location
              replacement = a.value.is_a?(Integer) ? (a.value + 1).to_s : (a.value + "_probe").dump
              edited = text.byteslice(0, loc.start_offset) + replacement + text.byteslice(loc.end_offset..)
              b = target(edited, name, col)
              raise Unknown, "unchanged mutation" if a.value == b.value
              pairs << [a, b]
              counts[a.operand.equal?(a.literal) ? :literal : :constant] += 1
            rescue Unknown
              counts[:unknown] += 1
            end
          end
        end
        { app: File.basename(root), counts: counts }
      end
      { reports: reports, synthetic_witnesses: verify(pairs).sum(&:size) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(VerifiedChanges::EqualityDelta.inventory(ARGV))
end
