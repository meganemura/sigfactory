# frozen_string_literal: true

require_relative "constructor_parent"

# A two-header syntax search. Track implicit and explicit self calls,
# including definitions wrapped by a visibility modifier.
module ConstructorDispatch
  def self.index(klass)
    return {} unless klass.body.is_a?(Prism::StatementsNode)
    klass.body.body.filter_map do |node|
      if node.is_a?(Prism::CallNode) && !node.receiver && %i[private public protected].include?(node.name)
        node = node.arguments&.arguments&.first
      end
      node if node.is_a?(Prism::DefNode) && !node.receiver
    end.group_by(&:name)
  end

  def self.reason(child, parent, init, tracked)
    local = index(child)
    inherited = index(parent)
    pending = [init]
    seen = {}.compare_by_identity
    flags = []
    until pending.empty?
      method = pending.pop
      next if seen[method]
      seen[method] = true
      ConstructorParent.walk([method]).each do |node|
        if node.type.to_s.start_with?("instance_variable_") && node.respond_to?(:name) && tracked.include?(node.name)
          flags << (node.is_a?(Prism::InstanceVariableReadNode) ? :read : :write)
        end
        next unless node.is_a?(Prism::CallNode)
        unless !node.receiver || node.receiver.is_a?(Prism::SelfNode)
          flags << :other_receiver
          next
        end
        flags << :freeze if node.name == :freeze
        targets = local[node.name] || inherited[node.name]
        unless targets&.one?
          flags << :unresolved
          next
        end
        flags << (local.key?(node.name) ? :child : :parent)
        pending << targets.first
      end
    end
    flags.empty? ? :no_sites : flags.uniq.sort.join("+").to_sym
  end
end
ConstructorParent.run(ARGV, dispatch: ConstructorDispatch) if $PROGRAM_NAME == __FILE__
