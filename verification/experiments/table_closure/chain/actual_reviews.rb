# frozen_string_literal: true

require_relative "shared_actuals"

module Chain
  class ActualReviews < SharedActuals
    def plans(ids,strict)
      groups = buckets(ids) do |caller,node,call,key,value|
        next false unless value&.first == :local && origin(call,caller) == key
        next true unless strict
        parts = ResponseRoute.nodes(node)
        next false if parts.any? { |p| p != node && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(p.type) }
        next false if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
        node.parameters&.compact_child_nodes&.any? { |p| p.respond_to?(:name) && p.name == value.last } &&
          parts.none? { |p| p.type.to_s.match?(/local_variable.*(write|target)_node/) && p.name == value.last }
      end
      rows = Hash.new { |h,k| h[k] = Set.new }
      groups.each do |_,_,calls|
        calls.each do |call,targets|
          targets.each { |id| rows[id] << "review:actual:#{call.location.start_offset}:#{call.location.end_offset}" }
        end
      end
      rows
    end

    def self.groups(root,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      [scan.plans(ids.to_set,false),scan.plans(ids.to_set,true)]
    end

    def self.review(data,plans)
      data.zip(plans).map do |(g,ids,extra,fees,missing,kinds),rows|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        rows.each do |id,tokens|
          next unless g.rows.key?(id)
          copy.rows[id] = g.rows.fetch(id).select { |edge| fees.include?(edge.source) }
          tokens.each do |token|
            copy.add(token,:review,stop: :outside) if checks.add?(token)
            copy.add(id,:gate,source: token)
          end
        end
        [copy,ids,extra,checks,missing,kinds]
      end
    end

    def self.trials(data,groups)
      rows = {}
      groups.transpose.each_with_index do |plans,i|
        label = i.zero? ? :owner : :formal
        p [label,plans.sum(&:size),plans.sum { |r| r.values.reduce(Set.new,:|).size }]
        grants = plans.map { |r| r.transform_values { :grant } }
        rows[label] = PaidLimits.measure(OutcomeLimits.grant(data,grants,[:grant]),nil)
        rows[:"#{label}_paid"] = PaidLimits.measure(review(data,plans),nil)
        blocked = plans.zip(data).map { |plan,(g,*)| plan.select { |id,_| g.rows.fetch(id,[]).any?(&:stop) } }
        p [label,:blocked,blocked.sum(&:size)]
        rows[:"#{label}_blocked"] = PaidLimits.measure(review(data,blocked),nil)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ActualReviews.groups(pair.first,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ActualReviews.trials(data,groups), pairs.map(&:last))
end
