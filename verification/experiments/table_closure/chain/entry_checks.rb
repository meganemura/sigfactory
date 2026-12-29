# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class EntryChecks < Source
    def self.check(node)
      return unless Prism::CallNode === node && !node.safe_navigation? && !node.block
      args = node.arguments&.arguments
      return unless args&.one?
      value,klass = if node.name == :===
                      [args.first,node.receiver]
                    elsif %i[is_a? kind_of? instance_of?].include?(node.name)
                      [node.receiver,args.first]
                    end
      return unless Prism::ConstantReadNode === klass || Prism::ConstantPathNode === klass
      value.name if Prism::LocalVariableReadNode === value && value.depth.zero?
    end

    def self.rejects?(statement)
      return unless Prism::CallNode === statement && !statement.receiver && !statement.block
      %i[raise fail].include?(statement.name)
    end

    def self.first_guard(node)
      if Prism::UnlessNode === node
        check(node.predicate) if rejects?(node.statements&.body&.first)
      elsif Prism::OrNode === node
        check(node.left) if rejects?(node.right)
      elsif Prism::IfNode === node && Prism::CallNode === node.predicate && node.predicate.name == :!
        check(node.predicate.receiver) if rejects?(node.statements&.body&.first)
      end
    end

    def survey(root,ids)
      scan(Prism.parse(Input.read(root)).value)
      defs.flat_map do |key,nodes|
        next [] unless nodes.one? && (params = nodes.first.parameters) && (body = nodes.first.body)
        entry = self.class.first_guard(body.body.first) if Prism::StatementsNode === body
        parts = ResponseRoute.nodes(body)
        nested = parts.select { |n| %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(n.type) }.flat_map { |n| ResponseRoute.nodes(n) }.to_set
        checks = parts.reject { |n| nested.include?(n) }.filter_map { |n| self.class.check(n) }
        params.compact_child_nodes.filter_map do |param|
          next unless param.respond_to?(:name) && param.name && checks.include?(param.name)
          id = parameter_id(key,param.name)
          [id,entry == param.name ? :entry : :other] if ids.include?(id)
        end
      end.to_h
    end

    def self.report(data,pairs)
      groups = data.map.with_index do |(_,ids,_,_,missing,_),i|
        new.survey(pairs[i].first,(ids-missing).to_set)
      end
      p groups.flat_map(&:values).tally
      PaidLimits.measure(data,nil) do |chosen|
        p data.each_with_index.sum { |(g,ids,_,_,missing),i|
          paid = chosen.filter_map { |j,key| key if i == j }.to_set
          model = Minimum.new(g)
          ((model.close(paid | groups[i].keys) - model.close(paid)) & (ids-missing)).size
        }
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryChecks.report(data,pairs)
end
