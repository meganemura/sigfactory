# frozen_string_literal: true

require_relative "joint_input_floor"
require_relative "call_shapes"

module Chain
  module FirstReviewReuse
    def self.signature(scan,table,request)
      call = scan.call_sites(request)&.first
      name = request.last.first
      return [:unaligned] unless call && call.name.to_s == name
      values = scan.flow(request)
      arity = CallShapes.arity(call)
      if values.empty? || values.include?(:unknown)
        return [:unknown] unless request.first && arity
        return [:slot,[request.first,name,arity]]
      end
      hits = values.map { |klass| FieldLookup.first(table,["::#{klass}",false,name]) }
      return [:opaque] unless hits.all? { |_,owner,info| owner && info[2] == name && Integer === info[1] }
      return [:multiple] unless hits.uniq.one?
      return [:shape] unless arity
      [:indexed,[values.sort,hits.first,arity]]
    end

    def self.report(data,runs,scans,tables,projects)
      FamilyOverlap.report(data,projects) do |needs,uses,score,_|
        inputs = JointInputFloor.partition(needs,uses).fetch(:initial)
        buckets = Hash.new { |h,k| h[k] = {} }
        inputs.each do |input,targets|
          i,_,token = input
          key,index,step = JSON.parse(token.delete_prefix("review:"))
          request = runs[i][5].fetch(key).fetch(index)
          raise unless PathPrice.keys(key,index,request,false).fetch(step) == token
          status,signature = signature(scans[i],tables[i],request)
          buckets[status][input] = [i,signature || input]
        end
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        buckets.each do |status,entries|
          counts = entries.values.tally
          if status == :slot
            merged = Hash.new { |h,k| h[k] = Set.new }
            entries.each { |input,key| merged[key].merge(inputs.fetch(input)) }
            slack = needs.size - (3541-score)
            p merged_floor: JointInputFloor.floor(merged,slack).last, histogram: counts.values.tally
            private_rows = merged.select { |key,_| counts[key] == 1 }
            ids,_,_,bound = JointInputFloor.floor(private_rows,slack)
            p unique: CohortCurve.counts(ids,masks), unique_floor: bound
          end
          rows = inputs.slice(*entries.keys)
          targets,_,_,bound = JointInputFloor.floor(rows,needs.size-(3541-score))
          p [status,entries.size,counts.size,counts.values.max,CohortCurve.counts(targets,masks),bound]
        end
      end
    end
  end
end
