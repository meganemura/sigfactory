# frozen_string_literal: true

require_relative "outcome_limits"

module Chain
  class SharedActuals < Source
    def self.value(expr)
      case expr
      when Prism::LocalVariableReadNode then [:local,expr.name] if expr.depth.zero?
      when Prism::InstanceVariableReadNode then [:field,expr.name]
      when Prism::SelfNode then [:self]
      when Prism::CallNode
        if (!expr.receiver || expr.receiver.is_a?(Prism::SelfNode)) && !expr.arguments && !expr.block
          [:send,expr.name]
        end
      end
    end

    def buckets(ids)
      index = defs.select { |_,nodes| nodes.one? && nodes.first.parameters }.keys.group_by(&:last)
      shared = []
      defs.each do |caller,nodes|
        next unless nodes.one? && nodes.first.body
        uses = Hash.new { |h,k| h[k] = Hash.new { |a,b| a[b] = Set.new } }
        ResponseRoute.nodes(nodes.first.body).grep(Prism::CallNode).each do |call|
          next unless call.arguments
          name = call.name == :new ? "initialize" : call.name.to_s
          index.fetch(name,[]).each do |key|
            pairs = Binding.match(defs.fetch(key).first.parameters,call)
            next unless pairs.is_a?(Hash)
            pairs.each do |param,(kind,expr)|
              next unless kind == :actual
              value = self.class.value(expr)
              id = parameter_id(key,param)
              next if block_given? && !yield(caller,nodes.first,call,key,value)
              uses[value][call] << id if value && ids.include?(id)
            end
          end
        end
        uses.each do |value,calls|
          next unless calls.size >= 2
          targets = calls.values.reduce(:|)
          shared << [value.first,targets,calls] if targets.size >= 2
        end
      end
      shared
    end

    def self.groups(root,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.buckets(ids.to_set)
    end

    def self.trials(data,groups)
      kinds = groups.flatten(1).map(&:first).uniq
      (kinds + [:all]).to_h do |kind|
        rows = groups.map do |group|
          group.select { |k,_| kind == :all || k == kind }.flat_map { |_,ids| ids.to_a }.uniq.to_h { [_1,:grant] }
        end
        p [kind,rows.sum(&:size)]
        [kind,PaidLimits.measure(OutcomeLimits.grant(data,rows,[:grant]),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::SharedActuals.groups(pair.first,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::SharedActuals.trials(data,groups), pairs.map(&:last))
end
