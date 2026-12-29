# frozen_string_literal: true

require_relative "entry_supply"

module Chain
  class EntryCandidates < Source
    def candidates(tree,keys)
      scan(tree)
      calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).group_by(&:name)
      hits = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        names = [key.last.to_sym]
        names << :new if key.last == "initialize" && !key[1]
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless keys.include?(id)
          hits[id] = names.flat_map { |name| calls.fetch(name,[]) }.map do |call|
            args = Binding.match(params,call)
            next :unbound unless Hash === args
            kind,expr = args.fetch(param.name)
            next :default unless kind == :actual
            EntrySupply.input(expr)
          end
        end
      end
      hits
    end

    def self.report(data,projects,roots)
      targets = Hash.new { |h,i| h[i] = {} }
      EntrySupply.report(data,projects,roots) { |i,id,keys| targets[i][id] = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      targets.each do |i,rows|
        hits = new.candidates(Prism.parse(Input.read(roots[i])).value,rows.values.flatten.to_set)
        rows.each do |id,keys|
          states = keys.map do |key|
            next :unknown unless hits.key?(key)
            calls = hits[key]
            next :absent if calls.empty?
            actual = calls & %i[literal expression boundary]
            next :no_actual if actual.empty?
            next :only_literal if calls.uniq == [:literal]
            next :single if calls.one?
            :multiple
          end
          status = %i[unknown absent no_actual multiple single only_literal].find { states.include?(_1) }
          groups[status] << [i,id]
          yield i,id,keys,hits,status if block_given?
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
