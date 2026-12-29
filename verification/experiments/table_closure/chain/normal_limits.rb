# frozen_string_literal: true

require_relative "memo_sources"
require_relative "ordinary"

module Chain
  class NormalLimits < Source
    TESTS = %i[is_a? kind_of? instance_of?].freeze

    def self.required(node)
      return [] unless node.is_a?(Prism::StatementsNode)
      calls = []
      node.body.each do |stmt|
        break if ResponseRoute.nodes(stmt).any? { |n| %i[return_node retry_node rescue_node ensure_node].include?(n.type) }
        expr = stmt
        expr = expr.value while expr.is_a?(Prism::LocalVariableWriteNode) || expr.is_a?(Prism::InstanceVariableWriteNode)
        expr = expr.predicate if expr.is_a?(Prism::IfNode) || expr.is_a?(Prism::UnlessNode)
        while expr.is_a?(Prism::CallNode)
          calls << expr unless expr.safe_navigation?
          expr = expr.receiver
        end
      end
      calls
    end

    def profiles
      result = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        method = nodes.first
        parts = ResponseRoute.nodes(method)
        next if parts.any? { |n| n != method && %i[class_node module_node singleton_class_node def_node].include?(n.type) }
        next if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
        writes = parts.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        parents = {}
        parts.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
        needed = self.class.required(method.body).to_set
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name && !writes.include?(param.name)
          calls = parts.grep(Prism::CallNode).select do |c|
            next false unless c.receiver.is_a?(Prism::LocalVariableReadNode) && c.receiver.name == param.name
            depth = 0
            parent = c
            while (parent = parents[parent])
              depth += 1 if parent.is_a?(Prism::BlockNode) || parent.is_a?(Prism::LambdaNode)
            end
            depth == c.receiver.depth
          end
          next if calls.empty?
          result[parameter_id(key,param.name)] = [calls.any? { TESTS.include?(_1.name) },
            needed.select { calls.include?(_1) }.map { _1.name.to_s }.uniq]
        end
      end
      result
    end

    def self.classify(root,project)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      profiles = scan.profiles
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      _, masks = Ordinary.index(modules,profiles.values.flat_map(&:last).to_set)
      profiles.transform_values do |test,names|
        next :nominal if test
        next :conditional if names.empty?
        width = names.map { masks[_1] }.reduce(:&).bit_count
        case width
        when 0 then :none
        when 1 then :single
        when 2..5 then :few
        else :many
        end
      end
    end

    def self.trials(data,groups)
      groups = data.zip(groups).map { |row,g| g.slice(*row.last.keys) }
      counts = groups.flat_map(&:values).tally
      p counts
      kinds = counts.keys.to_h { |k| [k,[k]] }.merge(required: %i[none single few many], all: counts.keys)
      kinds.transform_values do |eligible|
        trial = data.zip(groups).map do |row,g|
          [*row.take(5),g.select { |_,k| eligible.include?(k) }.transform_values { :candidate }]
        end
        PaidLimits.measure(trial,:candidate)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map { Chain::NormalLimits.classify(*_1) }
  Chain::PaidLimits.report(data, Chain::NormalLimits.trials(data,groups), pairs.map(&:last))
end
