# frozen_string_literal: true

require_relative "residual_boundaries"
require_relative "binding"

module Chain
  class EntrySupply < Source
    def self.input(expr)
      nodes = ResponseRoute.nodes(expr)
      return :boundary if nodes.any? do |n|
        (Prism::CallNode === n && %i[params request cookies session].include?(n.name)) ||
          (Prism::ConstantReadNode === n && n.name == :ENV)
      end
      Binding::LITERALS.key?(expr.type) ? :literal : :expression
    end

    def index
      hits = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |caller,nodes|
        nodes.each do |node|
          ResponseRoute.nodes(node).grep(Prism::CallNode).each do |call|
            key = origin(call,caller)
            bodies = defs.fetch(key,[])
            next unless bodies.one? && (params = bodies.first.parameters)
            result = Binding.match(params,call)
            params.compact_child_nodes.each do |p|
              next unless p.respond_to?(:name) && p.name
              kind,expr = result[p.name] if Hash === result
              state = if Symbol === result then :shape
                      elsif kind == :actual then EntrySupply.input(expr)
                      else :default end
              hits[parameter_id(key,p.name)] << state
            end
          end
        end
      end
      hits
    end

    def self.report(data,projects,roots)
      indexes = roots.map do |root|
        scan = new
        scan.scan(Prism.parse(Input.read(root)).value)
        scan.index
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        keys = edges.select { |e| ResidualBoundaries.family(e.last) == :entry }.map(&:first).uniq
        next if keys.empty?
        states = keys.map do |key|
          next :nonformal unless key.start_with?("p:")
          hits = indexes[i][key]
          %i[boundary expression literal default shape].find { hits.include?(_1) } || :absent
        end.uniq
        yield i,id,keys if block_given? && states == [:absent]
        groups[states.one? ? states.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
