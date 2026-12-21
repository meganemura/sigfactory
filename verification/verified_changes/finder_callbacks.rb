# frozen_string_literal: true

require_relative "callback_body_inventory"
require_relative "reader_contracts"

module VerifiedChanges
  class FinderCallbacks < CallbackBodyInventory
    FINDERS = { find: :find, find_by: :byKey, find_by!: :byKeyBang }.freeze

    def self.argument(node)
      args = node.arguments&.arguments
      return unless args&.one?
      arg = args.first
      if node.name == :find
        return :literal if arg.is_a?(Prism::IntegerNode) || arg.is_a?(Prism::StringNode)
        return unless arg.is_a?(Prism::CallNode) && arg.name == :[] && !arg.block && !arg.safe_navigation?
        keys = arg.arguments&.arguments
        return unless keys&.one? && keys.first.is_a?(Prism::SymbolNode)
        r = arg.receiver
        return :parameter if r.is_a?(Prism::CallNode) && !r.receiver && r.name == :params && !r.arguments && !r.block
      elsif arg.is_a?(Prism::KeywordHashNode) && arg.elements.any? &&
            arg.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
        return :conditions
      end
      nil
    end

    def self.project(method)
      return if method.parameters&.compact_child_nodes&.any?
      body = method.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      write = body.body.first
      return unless write.is_a?(Prism::InstanceVariableWriteNode)
      node = write.value
      return unless node.is_a?(Prism::CallNode) && FINDERS.key?(node.name) && !node.safe_navigation? && !node.block
      receiver = node.receiver
      kind = case receiver
             when Prism::ConstantReadNode then :constant
             when Prism::ConstantPathNode then :path
             when Prism::CallNode then :relation_candidate
             end
      arg = argument(node)
      [node.name, kind, arg] if kind && arg
    end

    def self.check(rows)
      return if rows.empty?
      code = +"import FinderCallback\nopen FinderCallback CallbackRoot\n"
      rows.each_with_index do |(name, _, _), i|
        f = FINDERS.fetch(name)
        code << <<~LEAN
          def paths#{i} := exactCases .#{f}
          def entered#{i} := onEntry .#{f}
          example : initialized [effect .#{f}] = #{name != :find_by} := by decide
          example : assign true (query .#{f} false) = #{name == :find_by ? "(true, false)" : "(false, true)"} := by decide
        LEAN
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[CallbackRoot FinderCallback])
    end

    def self.inventory(root)
      rows = []
      result = measure(root) do |method|
        row = project(method)
        rows << row if row
      end
      check(rows)
      { app: result[:app], callback_names: result[:names], templates: rows.map { _1.join("/") }.tally,
        requires_scalar_id: rows.count { _1.last == :parameter } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::FinderCallbacks.inventory(_1) })
end
