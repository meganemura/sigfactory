# frozen_string_literal: true

require_relative "callback_filters"

module VerifiedChanges
  class CallbackBodyInventory < CallbackFilters
    # Source eligibility only. No application method is loaded or compiled.
    def self.classify(method)
      return :parameters if method.parameters && method.parameters.compact_child_nodes.any?
      body = method.body
      return :no_write unless body
      return :control_flow unless body.is_a?(Prism::StatementsNode)
      writes = body.body.grep(Prism::InstanceVariableWriteNode)
      return :no_direct_write if writes.empty?
      return :mixed if writes.size != body.body.size
      models = []
      writes.each do |write|
        expr = write.value
        next if expr.is_a?(Prism::NilNode)
        if expr.is_a?(Prism::CallNode) && !expr.safe_navigation? && !expr.block
          return :"rhs_#{expr.name}" if %i[find find_by find_by! first first!].include?(expr.name)
        end
        return :other_rhs unless expr.is_a?(Prism::CallNode) && expr.name == :new && !expr.arguments &&
                                 !expr.block && !expr.safe_navigation? && expr.receiver.is_a?(Prism::ConstantReadNode)
        models << expr.receiver.name
      end
      return :multiple_models if models.uniq.size > 1
      models.empty? ? :clear_only : :constructor
    end

    def self.measure(root)
      counts = Hash.new(0)
      Dir.glob("app/controllers/**/*.rb", base: root).each do |file|
        tree = Prism.parse_file(File.join(root, file))
        raise Unknown unless tree.success?
        tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
          next unless klass.body.is_a?(Prism::StatementsNode)
          statements = klass.body.body
          names = statements.grep(Prism::CallNode).filter_map do |call|
            rule(call)&.first if %i[before_action prepend_before_action].include?(call.name)
          end.uniq
          names.each do |name|
            methods = statements.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s == name }
            yield methods.first, klass if methods.one? && block_given?
            counts[methods.one? ? classify(methods.first) : :not_unique_here] += 1
          end
        end
      end
      { app: File.basename(root), names: counts.values.sum, counts: counts }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::CallbackBodyInventory.measure(_1) })
end
