# frozen_string_literal: true

require "prism"
require_relative "reload_diff"

module ReloadSource
  extend self

  EXPRESSIONS = {
    "result&.marker" => "immediate",
    "held.marker" => "retained",
    "scope.first&.marker" => "nextRead",
    "held == result" => "sameKey",
    "held.equal?(result)" => "sameInstance"
  }.freeze
  CASES = {missing: nil, same_marker: 0, different_marker: 1}.freeze

  def template(refresh, expressions)
    <<~RUBY
      def view(scope, held)
        result = begin
          #{refresh}
        rescue ActiveRecord::RecordNotFound
          nil
        end
        [#{expressions.join(", ")}]
      end
    RUBY
  end

  def extract(source, refresh)
    ast = Prism.parse(source)
    return unless ast.success? && ast.value.statements.body.one?
    method = ast.value.statements.body.first
    return unless method.is_a?(Prism::DefNode) && method.body.is_a?(Prism::StatementsNode)
    array = method.body.body.last
    return unless array.is_a?(Prism::ArrayNode) && array.elements.size.between?(1, 32)
    expressions = array.elements.map(&:slice)
    return unless expressions.all? { EXPRESSIONS.key?(_1) }
    # Compare the entire tree, rejecting any extra use, escape or rescue.
    return unless Prism.parse(template(refresh, expressions)).value === ast.value

    expressions.map { EXPRESSIONS.fetch(_1) }
  end

  def compare(before, after)
    reads = extract(before, "scope.reset.first!")
    return {status: :unverified} unless reads && reads == extract(after, "held.reload")

    lines = ["import RelationFirst", "open Sigfactory.RelationFirst"]
    cases = CASES.transform_values { ReloadDiff.report(0, _1, reads, lines) }
    same = cases.values.all? { _1[:changed].empty? }
    keys = "([#{reads.map { ".#{_1}" }.join(",")}] : List Read)"
    claim = "(∀ m db, #{keys}.map (project (viaRelation m db)) = #{keys}.map (project (viaRecord m db)))"
    lines << "example : #{same ? '' : '¬ '}#{claim} := by rw [callerEquivalent]; decide"
    SelectorReplay.verify(lines)
    {status: same ? :preserved_return : :changed_return, cases: cases}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: reload_source.rb BEFORE.rb AFTER.rb" unless ARGV.size == 2
  result = ReloadSource.compare(*ARGV.map { File.read(_1) })
  puts "Returned array only under the retained-record assumptions"
  p result
  exit(result[:status] == :preserved_return ? 0 : 1)
end
