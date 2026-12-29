# frozen_string_literal: true

require_relative "actual_reviews"
require_relative "assignment_overlap"
require_relative "indirect_formals"

module Chain
  class ActualOrigins < IndirectFormals
    def self.source_kind(expr)
      return :literal if Binding::LITERALS.key?(expr.type)
      case expr
      when Prism::LocalVariableReadNode then :local
      when Prism::InstanceVariableReadNode then :field
      when Prism::CallNode then :send
      else :other
      end
    end

    def candidates(graph)
      wanted = classify(graph).select { |_,kind| %i[possible_actual only_default].include?(kind) }
      calls = defs.values.flatten.flat_map { ResponseRoute.nodes(_1).grep(Prism::CallNode) }.uniq.group_by { _1.name.to_s }
      rows = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        name = key.last == "initialize" && !key[1] ? "new" : key.last
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless wanted.key?(id)
          tokens = Set.new
          kinds = calls.fetch(name).filter_map do |call|
            pairs = Binding.match(params,call)
            next unless pairs.is_a?(Hash)
            tokens << "review:binding:#{method_id(key)}:#{call.location.start_offset}:#{call.location.end_offset}"
            _,expr = pairs.fetch(param.name)
            yield id,expr if block_given?
            self.class.source_kind(expr)
          end.uniq
          rows[id] = [kinds.one? ? kinds.first : :mixed,tokens]
        end
      end
      rows
    end

    def self.groups(root,row)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.candidates(row.first)
    end

    def self.trials(data,groups)
      kinds = groups.map { |g| g.transform_values(&:first) }
      plans = groups.map { |g| g.transform_values(&:last) }
      p plans.sum { |g| g.values.reduce(Set.new,:|).size }
      AssignmentOverlap.trials(data,kinds).merge(paid: PaidLimits.measure(ActualReviews.review(data,plans),nil))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ActualOrigins.groups(pair.first,data[i]) }
  Chain::PaidLimits.report(data, Chain::ActualOrigins.trials(data,groups), pairs.map(&:last))
end
