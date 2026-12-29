# frozen_string_literal: true

require_relative "residual_origins"
require_relative "boolean_exits"
require_relative "base_premises"

module Chain
  class JoinSites < Source
    def self.position(node)
      return :non_statement unless Prism::StatementsNode === node.body
      parts = ResponseRoute.nodes(node.body)
      return :nested if parts.any? { |n| %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      return :early if parts.any? { |n| %i[return_node retry_node redo_node].include?(n.type) }
      return :exception if parts.any? { |n| %i[rescue_node ensure_node rescue_modifier_node].include?(n.type) }
      :tail
    end

    def index(root)
      scan(Prism.parse(Input.read(root)).value)
      result = {}
      defs.each do |key,nodes|
        next unless nodes.one?
        node = nodes.first
        result[method_id(key)] = [JoinSites.position(node),node]
        node.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          result[parameter_id(key,param.name)] = [:entry,node]
        end
      end
      result
    end

    def self.report(data,pairs,projects)
      index = pairs.map { |root,_| new.index(root) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      origins = Hash.new { |h,k| h[k] = Set.new }
      evidence = Hash.new(0)
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.size >= 2 && edges.map(&:first).uniq.one?
        key = edges.first.first
        kind,node = index[i].fetch(key,[key.start_with?("v:") ? :field : :unknown,nil])
        if kind == :tail
          tag = if BasePremises.tags(node.body) then :literal
                elsif BooleanExits.screen(node) == :candidate then :boolean_hint
                elsif ConversionExits.screen(node) == :scalar then :scalar_hint
                else :none end
          evidence[tag] += 1
        end
        groups[kind] << [i,id]
        origins[kind] << [i,key]
        yield i,id,key,kind,node if block_given?
      end
      p evidence
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,origins[k].size,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JoinSites.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
