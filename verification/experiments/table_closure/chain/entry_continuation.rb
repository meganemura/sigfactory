# frozen_string_literal: true

require_relative "entry_stores"
require_relative "entry_checks"

module Chain
  class EntryContinuation < EntryChecks
    def self.local?(node,name)
      Prism::LocalVariableReadNode === node && node.name == name && node.depth.zero?
    end

    def self.constant?(node)
      Prism::ConstantReadNode === node || Prism::ConstantPathNode === node
    end

    def self.classify(body,name)
      return :none unless body
      first = body.body.first if Prism::StatementsNode === body
      return :reject if first_guard(first) == name
      if Prism::UnlessNode === first && !first.else_clause && check(first.predicate) == name
        exit_node = first.statements&.body&.first
        return :early_return if Prism::ReturnNode === exit_node
      end
      nodes = ResponseRoute.nodes(body)
      return :nominal if nodes.any? { |n| check(n) == name }
      return :case if nodes.any? do |n|
        Prism::CaseNode === n && local?(n.predicate,name) && n.conditions.any? { |arm| arm.conditions.any? { |c| constant?(c) } }
      end
      uses = nodes.grep(Prism::CallNode).select { |c| local?(c.receiver,name) }.map(&:name)
      return :protocol if uses.include?(:respond_to?)
      return :presence if (uses & %i[nil? blank? present?]).any?
      return :conversion if (uses & %i[to_s to_i to_f to_sym to_a to_h to_str to_int]).any?
      :none
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,scan,_,_,known,_|
        _,ids,_,_,missing = data[i]
        open = (ids - missing).grep(/^p:/).to_set - known
        scan.defs.each do |key,rows|
          next unless rows.one? && (params = rows.first.parameters)
          params.compact_child_nodes.each do |param|
            next unless param.respond_to?(:name) && param.name
            id = scan.parameter_id(key,param.name)
            next unless open.delete?(id)
            groups[classify(rows.first.body,param.name)] << [i,id]
          end
        end
        open.each { |id| groups[:missing] << [i,id] }
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |label,ids| p [label,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryContinuation.report(data,inputs.map(&:first),inputs.map(&:last))
end
