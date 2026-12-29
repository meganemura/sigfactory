# frozen_string_literal: true

require_relative "incoming"

module Chain
  module StatementOrder
    # A direct assignment in an earlier sibling statement must finish
    # before the containing statement can start in the same traversal.
    def dominates?(write, read)
      list = @parents[write]
      return false unless list.is_a?(Prism::StatementsNode)
      child = read
      until @parents[child].equal?(list)
        child = @parents[child]
        return false if !child || Requirements::SCOPES.any? { child.is_a?(_1) }
      end
      list.body.index(write) < list.body.index(child)
    end

  end

  class Dominance < Incoming
    include StatementOrder

    def classify(read)
      scope = writes = nil
      kind = local(read) { |owner, found| scope = owner; writes = found }
      return kind unless [:method_input, :block_input, :assignment].include?(kind)
      return :captured if read.depth.positive?
      return :reflection if ResponseRoute.nodes(scope).grep(Prism::CallNode).any? do |node|
        Requirements::REFLECTION.include?(node.name)
      end
      return kind unless kind == :assignment
      write = writes.first
      return :not_dominating unless dominates?(write, read)
      case write.value
      when Prism::CallNode then write.value.receiver ? :explicit_send : :implicit_send
      when Prism::LocalVariableReadNode then :copy
      else write.value.type
      end
    end

    def measure(profiles, project)
      rows = []
      report(profiles, project) do |expr, _, calls|
        next unless expr.is_a?(Prism::LocalVariableReadNode)
        rows << [classify(expr), calls]
      end
      { kinds: rows.map(&:first).tally, uses: rows.sum { _1.last.size }, distinct: rows.map(&:last).uniq.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::Requirements.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  p Chain::Dominance.new(scan, root).measure(scan.profiles, project)
end
