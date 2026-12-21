# frozen_string_literal: true

require_relative "reload_source"

module ReloadAlias
  extend self

  EXPRESSIONS = {"record.marker" => "retained", "reader.first&.marker" => "nextRead"}.freeze

  def extract(source)
    ast = Prism.parse(source)
    return unless ast.success? && ast.value.statements.body.one?
    method = ast.value.statements.body.first
    return unless method.is_a?(Prism::DefNode) && method.body.is_a?(Prism::StatementsNode)
    result = method.body.body.last
    return unless result.is_a?(Prism::ArrayNode)
    reads = result.elements.last
    return unless reads.is_a?(Prism::ArrayNode) && reads.elements.size.between?(0, 16)
    expressions = reads.elements.map(&:slice)
    return unless expressions.all? { EXPRESSIONS.key?(_1) }
    template = <<~RUBY
      def observe(scope, held)
        record = held
        reader = scope
        answer = view(scope, held)
        [answer, [#{expressions.join(", ")}]]
      end
    RUBY
    return unless Prism.parse(template).value === ast.value

    expressions.map { EXPRESSIONS.fetch(_1) }
  end

  def compare(before, after, caller_source)
    inside = ReloadSource.extract(before, "scope.reset.first!")
    outside = extract(caller_source)
    return {status: :unverified} unless inside && outside && inside == ReloadSource.extract(after, "held.reload")

    lines = ["import RelationFirst", "open Sigfactory.RelationFirst"]
    cases = ReloadSource::CASES.transform_values do |db|
      returned = ReloadDiff.report(0, db, inside, lines)
      aliases = ReloadDiff.report(0, db, outside, lines)
      {returned: returned[:changed], aliases: aliases[:changed]}
    end
    i, o = [inside, outside].map { |keys| "[#{keys.map { ".#{_1}" }.join(",")}]" }
    same = cases.values.all? { |diff| diff.values.all?(&:empty?) }
    claim = "(∀ m db, boundary (viaRelation m db) #{i} #{o} = boundary (viaRecord m db) #{i} #{o})"
    lines << "example : #{same ? '' : '¬ '}#{claim} := by"
    lines << "  simp only [boundaryExact, ← safeReads, callerEquivalent]"
    lines << "  decide"
    SelectorReplay.verify(lines)
    {status: same ? :preserved_pair : :changed_pair, cases: cases}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: reload_alias.rb BEFORE.rb AFTER.rb CALLER.rb" unless ARGV.size == 3
  report = ReloadAlias.compare(*ARGV.map { File.read(_1) })
  p report
  exit(report[:status] == :preserved_pair ? 0 : 1)
end
