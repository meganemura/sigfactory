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

  # Reviewed UnboundMethods and their source bytes must come from the
  # same trusted boot. A new same-owner definition invalidates the pin.
  Pin = Data.define(:entry, :view, :source, :caller_source)

  def depth(receiver, pin)
    return unless pin.is_a?(Pin)
    return unless receiver.public_method(:observe).unbind == pin.entry
    method = receiver.public_method(:view)
    return unless method.unbind == pin.view
    chain = receiver.singleton_class.ancestors
    return unless chain.count(method.owner) == 1
    index = chain.index(method.owner)
    return if chain.take(index).any? do |mod|
      (mod.instance_methods(false) + mod.private_instance_methods(false)).include?(:view)
    end
    [index, chain.length - index - 1]
  rescue NameError, TypeError
    nil
  end

  def checked(left, right, old, new)
    depths = [depth(left, old), depth(right, new)]
    return {status: :unverified} if depths.include?(nil) || old.caller_source != new.caller_source
    return {status: :unverified} unless old.source.frozen? && new.source.frozen? && old.caller_source.frozen? && new.caller_source.frozen?

    analyze(old.source, new.source, old.caller_source, depths)
  end

  def compare(before, after, caller_source)
    analyze(before, after, caller_source, nil)
  end

  private

  def analyze(before, after, caller_source, depths)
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
    if depths
      lines.unshift("import ReloadDispatch")
      chains = depths.each_with_index.map do |(n, tail), id|
        raise ArgumentError unless (n + tail).between?(0, 512)
        "[#{(Array.new(n, 'some .miss') + ["some (.body #{id})"] + Array.new(tail, "none")).join(',')}]"
      end
      lines << <<~LEAN
        open Sigfactory.ReloadDispatch
        example (a b : List Lookup.Slot) (ha : PartialLookup.Fits #{chains.first} a)
            (hb : PartialLookup.Fits #{chains.last} b) :
            #{same ? "" : "¬ "}(∀ m db, run a m db #{i} #{o} = run b m db #{i} #{o}) := by
          simp only [linked #{chains.join(" ")} (by decide) (by decide) a b ha hb,
            ← safeReads, callerEquivalent]
          decide
      LEAN
    end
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
