# frozen_string_literal: true

require_relative "bypass"

class PredicateDomains < Bypass
  def union_for(sets)
    sets.flat_map { |allowed| restricted(nil, allowed) }.uniq.sort
  end

  def representatives
    union_for((@domain - FALSEY).map { |value| FALSEY + [value] })
  end

  # Keep a returned opaque truthy operand distinguishable from literals.
  def tagged
    marker = "::OpaqueTruth"
    raise if @domain.include?(marker)
    labels = restricted(nil, FALSEY + [marker])
    if labels.delete(marker)
      labels |= (@domain - FALSEY).map { |v| v == "true" ? "bool" : v }
    end
    labels.sort
  end

  def widths(counts)
    full = types.sort
    raise unless full == representatives && full == tagged
    width = (1..3).find do |size|
      reduced = union_for(@domain.combination(size))
      raise unless (reduced - full).empty?
      reduced == full
    end
    raise unless width
    pinned = union_for(@domain.combination(1))
    if full.size > 1 && pinned.size == 1
      counts[:false_singleton] += 1
      counts[:false_with_predicate] += 1 if applied
      counts[:falsy_pair] += 1 if (restricted(nil, FALSEY) - pinned).any?
      counts[:truth_pair] += 1 if (@domain - FALSEY).combination(2).any? { |pair| (restricted(nil, pair) - pinned).any? }
      counts[:mixed_pair] += 1 if FALSEY.product(@domain - FALSEY).any? { |pair| (restricted(nil, pair) - pinned).any? }
    end
    counts[:opaque] += 1 if scope == :opaque_return
    counts[[:width, width]] += 1
    counts[[:width_with_predicate, width]] += 1 if applied
    counts[[:result, classify.first]] += 1
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      next unless ResponseRoute.nodes(body).any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      model = new(body, :predicates)
      model.widths(counts.fetch(:all))
      model.widths(counts.fetch(:eligible)) if model.eligible?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = { all: Hash.new(0), eligible: Hash.new(0) }
  ARGV.each { |root| PredicateDomains.measure(Input.read(root), counts) }
  p counts
end
