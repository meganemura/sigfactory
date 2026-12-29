# frozen_string_literal: true

require_relative "receiver_flow"

module Chain
  class ExpressionFlow < MemoSources
    def receiver_request(recv,key,name)
      request = super
      request[4].times do
        recv = @values.fetch(recv) while substitute?(recv)
        recv = recv.receiver
      end
      recv = @values.fetch(recv) while substitute?(recv)
      @roots ||= {}.compare_by_identity
      @roots[request] = recv
      request
    end

    def classes(expr,seen = Set.new)
      return Set["NilClass"] unless expr
      return Set[:unknown] if seen.include?(expr)
      branch = seen | [expr]
      return classes(@values.fetch(expr),branch) if @values&.key?(expr)
      case expr
      when Prism::ParenthesesNode then classes(expr.body,branch)
      when Prism::StatementsNode then classes(expr.body.last,branch)
      when Prism::IfNode
        classes(expr.statements,branch) | classes(expr.subsequent,branch)
      when Prism::UnlessNode
        classes(expr.statements,branch) | classes(expr.else_clause,branch)
      when Prism::ElseNode then classes(expr.statements,branch)
      when Prism::CaseNode
        expr.conditions.reduce(classes(expr.else_clause,branch)) { |set,arm| set | classes(arm.statements,branch) }
      when Prism::AndNode, Prism::OrNode
        classes(expr.left,branch) | classes(expr.right,branch)
      when Prism::InstanceVariableWriteNode, Prism::LocalVariableWriteNode
        classes(expr.value,branch)
      else
        Set[AllocationPool::LITERALS.fetch(expr.type,:unknown)]
      end
    end

    def flow(request)
      return ReceiverFlow.root(request) if request.first || !@roots&.key?(request)
      expr = @roots.fetch(request)
      return Set[:unknown] unless expr
      classes(expr)
    end

    def self.collect_flow(root,project)
      scan = nil
      run = gather(root,project,extend_contracts: true) { |reader,*| scan = reader }
      [run,scan]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::ExpressionFlow.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index do |pair,i|
    Chain::ReceiverFlow.groups(pair.last,data[i],runs[i]) { |request| scans[i].flow(request) }
  end
  Chain::ReceiverFlow.report(groups)
end
