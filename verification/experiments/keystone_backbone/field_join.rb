# frozen_string_literal: true

require_relative "field_origins"

class FieldJoin < FieldOrigins
  def initialize(source)
    super(source, locals: true)
    align(FieldOrigins.new(source))
  end

  def calls
    @calls ||= begin
      groups = Hash.new { |h, k| h[k] = [] }
      @scan.defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        body = bodies.first
        nodes = ResponseRoute.nodes(body)
        next if nodes.any? { |n| !n.equal?(body) && [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode].include?(n.class) }
        nodes.grep(Prism::CallNode).each do |call|
          next unless call.receiver.is_a?(Prism::InstanceVariableReadNode) && !call.safe_navigation?
          id = @scan.field(key, call.receiver.name)
          groups[id] << [key, body, call]
        end
      end
      groups.each_value { |list| list.sort_by! { |_, _, call| call.location.start_offset } }
      raise unless groups.keys.sort == demanded.sort
      groups.each { |id, list| raise unless list.map { _1.last.name.to_s }.to_set == @scan.demands.fetch(id) }
      groups
    end
  end

  def gate(key, body, call)
    return unless body.body.is_a?(Prism::StatementsNode)
    stmts = body.body.body
    pos = stmts.index do |s|
      s.equal?(call) || (s.is_a?(Prism::LocalVariableWriteNode) && s.value.equal?(call))
    end
    return unless pos&.positive?
    branch = stmts[pos - 1]
    return unless branch.is_a?(Prism::IfNode) && !branch.subsequent && branch.statements
    name = call.receiver.name
    test = branch.predicate
    test = test.right while test.is_a?(Prism::OrNode)
    return unless test.is_a?(Prism::CallNode) && test.name == :! && !test.safe_navigation? &&
                  !test.arguments && !test.block && test.receiver.is_a?(Prism::InstanceVariableReadNode) &&
                  test.receiver.name == name
    arm = branch.statements.body
    i = arm.rindex { |s| s.is_a?(Prism::InstanceVariableWriteNode) && s.name == name }
    return unless i
    rhs = arm[i].value
    return unless rhs.is_a?(Prism::CallNode) && rhs.name == :new && !rhs.block && !rhs.safe_navigation?
    dest = @scan.origin(rhs, key)
    return unless dest && dest.last == "initialize"
    suffix = arm.drop(i + 1).flat_map { ResponseRoute.nodes(_1) }
    return if suffix.any? { |n| n.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) && n.name == name }
    [dest.first, suffix.grep(Prism::CallNode).size]
  end

  def project(id, mode, **opts)
    f, r, = nil_check(id, :ordinary, **opts)
    calls.fetch(id).map do |key, body, call|
      match = gate(key, body, call)
      local = f
      if match && mode != :prior
        label, intervening = match
        raise unless f.include?(label)
        taken = mode == :no_order || (mode == :barrier && intervening.positive?) ? f : [label]
        skipped = mode == :no_guard ? f : f - %w[false nil]
        local = taken | skipped
      end
      raise unless (local - f).empty?
      allowed = self.class.core.fetch("nil").include?(call.name.to_s) ? local : local & r
      [local, allowed, match]
    end
  end

  def audit_paths(counts)
    calls.each_key do |id|
      %i[prior no_guard no_order barrier stable].each do |mode|
        rows = project(id, mode)
        counts[[mode, :gates]] += rows.count { |r| r.last }
        counts[[mode, :calls_after_store]] += rows.sum { |r| r.last&.last || 0 }
        { read: rows, field: [[rows.flat_map(&:first).uniq, rows.flat_map { _1[1] }.uniq]] }.each do |unit, pairs|
          pairs.each_with_index do |(f, both), i|
            counts[[mode, unit, :without_success]] += 1 if f.one?
            status = if both.empty?
                       :empty
                     elsif f.one?
                       :forward
                     elsif both.one?
                       :extra
                     else
                       :alternative
                     end
            counts[[mode, unit, status]] += 1
            next unless status == :extra
            wide = project(id, mode, unknown: true)
            labels = unit == :read ? wide[i][1] : wide.flat_map { _1[1] }.uniq
            counts[[mode, unit, :kept]] += 1 if labels == both
          end
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| FieldJoin.new(Input.read(root)).audit_paths(counts) }
  counts.each { |k, v| puts "#{k.join(' ')} #{v}" }
end
