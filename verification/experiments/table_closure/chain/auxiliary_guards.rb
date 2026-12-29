# frozen_string_literal: true

require_relative "private_inputs"

module Chain
  class AuxiliaryGuards
    # Proposals for checks on the returned object only. Names do not
    # establish dispatch, a successful check, or compatibility with callers.
    PROPOSALS = {"to_s"=>"::String","to_str"=>"::String","to_i"=>"::Integer",
      "to_int"=>"::Integer","to_f"=>"::Float","to_sym"=>"::Symbol"}.freeze

    def self.expand(row,demands,checks,proposals: {})
      graph,ids,*rest = row
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      added = Set.new
      checks.each do |fee|
        target,index,step = JSON.parse(fee.delete_prefix("review:"))
        next if step.zero?
        request = demands.fetch(target).fetch(index)
        names = request.last
        raise unless step < names.size
        aux = "intermediate:" + JSON.generate([target,index,step-1])
        raise if copy.rows.key?(aux)
        added << aux
        source = step == 1 ? request.first : "intermediate:" + JSON.generate([target,index,step-2])
        if source
          copy.add(aux,:result,source: source,requires: [:free_result])
        else
          copy.add(aux,:result,stop: :receiver)
        end
        type = proposals[names.fetch(step-1)]
        copy.add(aux,:hypothesis,literal: type) if type
      end
      [[copy,ids.to_a + added.to_a,*rest],added]
    end

    def self.report(data,runs,projects)
      PrivateInputs.report(data,projects) do |groups|
        paths = groups.fetch([:reason,:path_check])
        [nil,{},PROPOSALS].each do |policy|
          covered = Set.new
          tables = data.each_with_index.map do |row,i|
            checks = paths.select { |target,_| target.first == i }
            fees = checks.values.flat_map { |set| set.map(&:last) }.uniq
            next row unless policy
            expanded,added = expand(row,runs[i][5],fees,proposals: policy)
            table = GuardTable.new(expanded).solve
            raise unless table.values.except(*added) == GuardTable.new(row).solve.values
            checks.each do |target,set|
              next unless set.any? do |_,_,fee|
                key,j,k = JSON.parse(fee.delete_prefix("review:"))
                k.positive? && policy.key?(runs[i][5].fetch(key).fetch(j).last.fetch(k-1))
              end
              covered << target
            end
            expanded
          end
          GuardTable.report(tables)
          p CohortCurve.counts(covered,CohortCurve.masks(paths.keys.to_set,projects))
        end
      end
    end
  end
end
