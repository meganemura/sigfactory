# frozen_string_literal: true

require_relative "outcome_limits"

module Chain
  class AssignmentOverlap < OutcomeLimits
    def overlaps(ids)
      sources = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |key,nodes|
        next unless nodes.one? && nodes.first.body
        node = nodes.first
        parts = ResponseRoute.nodes(node.body)
        attach = lambda do |expr,id|
          next unless ids.include?(id)
          self.class.leaves(expr).compact.each { |leaf| sources[leaf] << id }
        end
        unless key.last == "initialize"
          attach.call(node.body,method_id(key))
          parts.grep(Prism::ReturnNode).each do |ret|
            args = ret.arguments&.arguments || []
            attach.call(args.first,method_id(key)) if args.one?
          end
        end
        parts.each do |part|
          case part
          when Prism::InstanceVariableWriteNode
            attach.call(part.value,field(key,part.name)) unless key[1]
          when Prism::LocalVariableReadNode
            id = parameter_id(key,part.name)
            sources[part] << id if part.depth.zero? && ids.include?(id)
          when Prism::CallNode
            dest = origin(part,key)
            targets = defs.fetch(dest,[])
            next unless targets.one? && targets.first.parameters
            pairs = Binding.match(targets.first.parameters,part)
            next unless pairs.is_a?(Hash)
            pairs.each do |name,(kind,expr)|
              attach.call(expr,parameter_id(dest,name)) if kind == :actual
            end
          end
        end
      end
      sources.values.select { |s| s.map { _1[0] }.uniq.size >= 2 }
    end

    def self.groups(root,row)
      graph,ids = row
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.overlaps(ids.to_set).flat_map(&:to_a).uniq.filter_map do |id|
        [id,id[0]] if graph.rows.fetch(id,[]).any?(&:stop)
      end.to_h
    end

    def self.trials(data,groups)
      kinds = groups.flat_map(&:values).tally
      p kinds
      cases = kinds.keys.to_h { |k| [k,[k]] }.merge(all: kinds.keys)
      cases.transform_values { |ks| PaidLimits.measure(OutcomeLimits.grant(data,groups,ks),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::AssignmentOverlap.groups(pair.first,data[i]) }
  Chain::PaidLimits.report(data, Chain::AssignmentOverlap.trials(data,groups), pairs.map(&:last))
end
