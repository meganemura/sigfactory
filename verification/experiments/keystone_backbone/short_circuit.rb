# frozen_string_literal: true

require_relative "guards"

class ShortCircuit
  attr_reader :reused
  DOMAIN = %w[false nil true ::Integer ::String ::Symbol ::Other].freeze
  FALSEY = %w[false nil].freeze

  def initialize(body, domain = DOMAIN)
    @domain = domain
    @guards = Guards.new(body)
    @root = body.body
    @steps = []
    returns = ResponseRoute.nodes(body).grep(Prism::ReturnNode)
    if @root.is_a?(Prism::StatementsNode)
      @root.body[0...-1].each do |stmt|
        next unless stmt.is_a?(Prism::IfNode) || stmt.is_a?(Prism::UnlessNode)
        invert = stmt.is_a?(Prism::UnlessNode)
        next if invert ? stmt.else_clause : stmt.subsequent
        next unless stmt.statements&.body&.size == 1
        jump = stmt.statements.body.first
        next unless jump.is_a?(Prism::ReturnNode)
        args = jump.arguments&.arguments || []
        next if args.size > 1
        returns.delete(jump)
        @steps << [stmt.predicate, invert, args.first]
      end
    end
    @unsupported = !returns.empty?
  end

  # Values carry the bindings accumulated only along the evaluated path.
  def paths(node, env, share)
    case node
    when nil then [["nil", env]]
    when Prism::StatementsNode then paths(node.body.last, env, share)
    when Prism::ParenthesesNode then paths(node.body, env, share)
    when Prism::ElseNode then paths(node.statements, env, share)
    when Prism::AndNode, Prism::OrNode
      paths(node.left, env, share).flat_map do |value, state|
        take_right = FALSEY.include?(value) == node.is_a?(Prism::OrNode)
        take_right ? paths(node.right, state, share) : [[value, state]]
      end.uniq
    when Prism::IfNode, Prism::UnlessNode
      paths(node.predicate, env, share).flat_map do |value, state|
        invert = node.is_a?(Prism::UnlessNode)
        other = invert ? node.else_clause : node.subsequent
        branch = FALSEY.include?(value) == invert ? node.statements : other
        paths(branch, state, share)
      end.uniq
    else
      literal = Arguments::LITERALS[node.type]
      return [[literal, env]] if literal
      key = @guards.guard(node)
      return opaque_paths(node, env) unless key.is_a?(Symbol)
      return @domain.map { [_1, env] } unless share
      @reused = true if env.key?(key)
      return [[env.fetch(key), env]] if env.key?(key)
      @domain.map { [_1, env.merge(key => _1)] }
    end
  end

  def opaque_paths(_node, env) = @domain.map { [_1, env] }

  def repeated?(reads)
    reads.map { @guards.guard(_1) }.grep(Symbol).tally.values.any? { _1 > 1 }
  end

  def scope
    return :opaque_return if @unsupported
    @steps.empty? ? :tail_only : :guard_return
  end

  def outputs(share: true)
    return @domain if @unsupported
    live = [{}]
    values = []
    @steps.each do |predicate, invert, expr|
      pending = []
      live.each do |env|
        paths(predicate, env, share).each do |value, state|
          if FALSEY.include?(value) == invert
            values.concat(paths(expr, state, share).map(&:first))
          else
            pending << state
          end
        end
      end
      live = pending.uniq
    end
    live.each { |env| values.concat(paths(@root, env, share).map(&:first)) }
    values.uniq
  end

  def types(share: true)
    outputs(share: share).map { %w[true false].include?(_1) ? "bool" : _1 }.uniq
  end

  def classify
    local = types(share: false)
    exact = types
    raise unless (exact - local).empty?
    Dispatch.classify(exact, known_receiver: local.size == 1)
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      next unless nodes.any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      model = new(body)
      reads = nodes.grep(Prism::LocalVariableReadNode).select { _1.depth.zero? }
      counts[:repeated_text] += 1 if reads.map(&:name).tally.values.any? { _1 > 1 }
      counts[:eligible] += 1 if model.repeated?(reads)
      label = model.classify
      counts[label.first] += 1
      counts[:reused] += 1 if model.reused
      counts[[model.scope, label.first]] += 1
      counts[:narrowed] += 1 unless (model.types(share: false) - model.types).empty?
      next unless label.first == :extra
      counts[:survives] += 1 if new(body, DOMAIN + ["::Fresh"]).classify == label
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ShortCircuit.measure(Input.read(root), counts) }
  p counts
end
