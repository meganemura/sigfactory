# frozen_string_literal: true

require_relative "short_circuit"
require_relative "../table_closure/chain/preserve"

class ReadSites < ShortCircuit
  attr_reader :sites, :applied

  def initialize(body, mode = :free, domain = DOMAIN)
    super(body, domain)
    @mode = mode
    @sites = {}.compare_by_identity
    reads = ResponseRoute.nodes(body).grep(Prism::LocalVariableReadNode)
    @groups = reads.group_by { @guards.guard(_1) }.select { |k, v| k.is_a?(Symbol) && v.size > 1 }
  end

  def eligible? = !@groups.empty?

  def mark(node, role)
    return unless node
    ResponseRoute.nodes(node).grep(Prism::LocalVariableReadNode).each { |read| @sites[read] = role }
  end

  def paths(node, env, share)
    case node
    when Prism::CallNode
      mark(node.receiver, :receiver)
      mark(node.arguments, :argument)
      simple = node.receiver && !node.safe_navigation? && !node.arguments && !node.block && !node.attribute_write?
      if simple && @mode == :predicates && %i[nil? !].include?(node.name)
        @applied = true
        return paths(node.receiver, env, share).map do |value, state|
          test = node.name == :nil? ? value == "nil" : FALSEY.include?(value)
          [test.to_s, state]
        end.uniq
      end
      if simple && @mode == :stable_call && node.receiver.is_a?(Prism::LocalVariableReadNode)
        local = @guards.guard(node.receiver)
        if local.is_a?(Symbol)
          key = [local, node.name]
          return @domain.map { [_1, env] } unless share
          if env.key?(key)
            @reused = true
            return [[env.fetch(key), env]]
          end
          return @domain.map { [_1, env.merge(key => _1)] }
        end
      end
      if simple && (@mode == :stress || (@mode == :identity && (Chain::Preserve::IDENTITY - %i[each tap]).include?(node.name)))
        @applied = true
        return paths(node.receiver, env, share)
      end
    when Prism::LocalVariableReadNode
      @sites[node] = :direct
    when Prism::StatementsNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode,
         Prism::AndNode, Prism::OrNode, Prism::ParenthesesNode, nil
      # The base evaluator visits the selected children.
    else
      mark(node, :other)
    end
    super
  end

  def breakdown(counts)
    return counts[:unsupported] += 1 if scope == :opaque_return
    direct_pair = false
    receiver_pair = false
    @groups.each_value do |reads|
      roles = reads.map { @sites.fetch(_1, :discarded) }
      roles.each { |role| counts[[:read, role]] += 1 }
      direct_pair ||= roles.include?(:direct) && roles.include?(:receiver)
      receiver_pair ||= roles.count(:receiver) >= 2
    end
    counts[:direct_and_receiver] += 1 if direct_pair
    counts[:two_receivers] += 1 if receiver_pair
    visits = @groups.values.map { |reads| reads.count { @sites.key?(_1) } }.max
    counts[[:visited, [visits, 2].min]] += 1
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      next unless ResponseRoute.nodes(body).any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      free = new(body)
      next unless free.eligible?
      free.classify
      free.breakdown(counts)
      { free: free, identity: new(body, :identity), predicates: new(body, :predicates),
        stable_call: new(body, :stable_call), stress: new(body, :stress) }.each do |mode, model|
        result = model.classify
        counts[[mode, result.first]] += 1
        counts[[mode, :reuse]] += 1 if model.reused
        counts[[mode, :applied]] += 1 if model.applied
        counts[[mode, :reduced]] += 1 unless (model.types(share: false) - model.types).empty?
        next unless result.first == :extra
        counts[[mode, :survived]] += 1 if new(body, mode, DOMAIN + ["::Fresh"]).classify == result
        counts[[mode, :replaced]] += 1 if free.classify == result
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ReadSites.measure(Input.read(root), counts) }
  p counts
end
