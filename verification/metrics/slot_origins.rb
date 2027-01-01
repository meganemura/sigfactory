# frozen_string_literal: true

require_relative "../targets/declaration_coverage"

# Compare the same source inventory with signatures from two fresh runs.
# Use TypeBreakdown's positions, including the shapes decided by a delegate.
class SlotOrigins < Sigfactory::TypeBreakdown
  def compare(rules:, generated:, hand:)
    before, known = inventory(rules)
    after, present = inventory(generated + hand)
    _, direct = inventory(hand)
    gained = present - known
    { total: after.size, rules: (present & known).size, direct: (gained & direct).size,
      indirect: (gained - direct).size, untyped: (after - present).size,
      overlap: (known & present & direct).size, lost: ((known & after) - present).size,
      only_before: (before - after).size, only_after: (after - before).size,
      **interface_counts(generated, hand, after) }
  end

  private

  # A fresh run can lack the generated interfaces a hand signature names.
  # Count these references separately without changing the presence metric.
  def interface_counts(generated, hand, places)
    declared = Set.new
    methods = Hash.new { |hash, key| hash[key] = [] }
    variables = {}
    generated.each do |text|
      interfaces(RBS::Parser.parse_signature(text).last, RBS::Namespace.root, declared) if text.include?("_Needs_")
    end
    hand.each do |text|
      declarations = RBS::Parser.parse_signature(text).last
      interfaces(declarations, RBS::Namespace.root, declared)
      collect(declarations, "", methods, variables)
    end

    missing = Set.new
    affected = Set.new
    check = lambda do |key, slot, type|
      next unless places.include?([key, slot])

      names = needs(type) - declared
      next if names.empty?

      missing.merge(names)
      affected << [key, slot]
    end
    methods.each do |key, functions|
      functions.each do |function|
        check.call(key, nil, function.return_type)
        parameter_types(function).each { |slot, type| check.call(key, slot, type) }
      end
    end
    variables.each { |(owner, name), type| check.call(owner, ["ivar", name.to_s], type) }
    { missing_interfaces: missing.size, affected_places: affected.size }
  end

  def interfaces(declarations, namespace, declared)
    declarations.each do |node|
      case node
      when RBS::AST::Declarations::Interface
        declared << node.name.with_prefix(namespace)
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        interfaces(node.members, node.name.with_prefix(namespace).to_namespace, declared)
      end
    end
  end

  def needs(type)
    names = Set.new
    names << type.name if type.is_a?(RBS::Types::Interface) && type.name.to_s.start_with?("::Sigfactory::_Needs_")
    type.each_type { |child| names.merge(needs(child)) }
    names
  end

  def inventory(signatures)
    @places = @variables.map { |owner, name| [owner, ["ivar", name.to_s]] }.to_set
    missing = Set.new
    counts = measure(signatures) { |key, slot| missing << [key, slot] }.fetch(:total)
    raise ArgumentError, "missing or invalid signatures" unless counts

    present = @places - missing
    unless missing.subset?(@places) && counts[:total] == @places.size && counts[:typed] + counts[:interface] == present.size
      raise "slot identities disagree with the declaration counts"
    end

    [@places, present]
  end

  def slots(key, shapes, mappings, functions)
    super.tap do |positions|
      @places << [key, nil]
      positions.each { |slot| @places << [key, slot] }
    end
  end
end
