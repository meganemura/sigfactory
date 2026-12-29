# frozen_string_literal: true

require_relative "receiver_boundary"

class ExternalBoundary < TracedBoundary
  def initialize(source)
    super(source, stop: :external_call)
    classes = ResponseRoute.nodes(Prism.parse(source).value).grep(Prism::ClassNode)
    @models = classes.filter_map do |node|
      next unless %w[ApplicationRecord ActiveRecord::Base].include?(node.superclass&.slice)
      "::#{node.constant_path.slice.delete_prefix("::")}"
    end.to_set
  end

  def lookup(call, scalar)
    return unless call.receiver.is_a?(Prism::ConstantReadNode) || call.receiver.is_a?(Prism::ConstantPathNode)
    owner = "::#{call.receiver.slice.delete_prefix("::")}"
    return unless @models.include?(owner) && @base.include?(owner)
    case call.name
    when :find_by! then [owner]
    when :find_by then [owner, "nil"]
    when :find then scalar ? [owner] : [owner, "::Array"]
    end
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    sites = @ids.select { |id| !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:external_call] }
    allowed = Set.new.compare_by_identity
    sites.each do |id|
      calls = origins(id)
      allowed.merge(calls)
      kinds = calls.map { |n| n.receiver&.type || :implicit }.uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
      c[:sites] += 1
      c[:query] += 1 if calls.all? { |n| %i[find find_by find_by! where].include?(n.name) }
      c[:mapped] += 1 if calls.all? { |n| lookup(n, false) }
    end
    %i[alone combined scalar].each do |mode|
      table = mode == :alone ? {} : @finite.dup
      loop do
        before = table.size
        @rows.each do |id, edges|
          next if table.key?(id)
          inputs = edges.map do |e|
            call = @calls[e]
            if allowed.include?(call)
              lookup(call, mode == :scalar)
            elsif mode != :alone
              edge_domain(e, table, :ordinary)
            end
          end
          table[id] = inputs.flatten.uniq unless inputs.include?(nil)
        end
        break if before == table.size
      end
      c[[mode, :single]] += table.values.count(&:one?)
      sites.each do |id|
        next unless table.key?(id)
        labels = table[id]
        c[[mode, labels.one? ? :fixed : :multiple]] += 1
        if labels.size == 2 && labels.include?("::Array")
          model = (labels - ["::Array"]).first
          names = req[id]
          unless names.subset?(self.class.core.fetch("::Array"))
            c[[mode, :array_gain]] += 1
            c[[mode, :declared]] += 1 if names.subset?(@methods[model])
          end
        end
        next if labels.one? || !labels.include?("nil")
        if req[id].any? { |name| !self.class.core.fetch("nil").include?(name) }
          c[[mode, :nil_gain]] += 1 if (labels - ["nil"]).one?
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ExternalBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
