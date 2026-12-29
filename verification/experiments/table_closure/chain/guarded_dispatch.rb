# frozen_string_literal: true

require_relative "first_review_reuse"
require_relative "guard_table"

module Chain
  module GuardedDispatch
    SPECIAL = {"nil"=>%w[NilClass],"true"=>%w[TrueClass],"false"=>%w[FalseClass],
               "bool"=>%w[TrueClass FalseClass]}.freeze

    def self.lookup(table,tags,name)
      return :no_candidate unless tags && !tags.empty?
      bases = tags.flat_map { |tag| SPECIAL.fetch(tag,[tag.delete_prefix("::")]) }.uniq
      return :missing unless bases.all? { |base| table.dig(base,"objects")&.include?(base) }
      bases.each do |base|
        _,owner,info = FieldLookup.first(table,[base,false,name])
        return :base_opaque unless owner && info[2] == name && Integer === info[1]
      end
      hosts = table.flat_map do |host,entry|
        %w[objects itself].filter_map do |side|
          next if (entry.fetch(side,[]) & bases).empty?
          FieldLookup.first(table,[host,side == "itself",name])
        end
      end
      return :opaque unless hosts.all? { |_,owner,info| owner && info[2] == name && Integer === info[1] }
      return :multiple if hosts.uniq.size > 1
      hosts.size > bases.size ? :inherited : :direct
    end

    def self.report(data,runs,scans,tables,projects)
      candidates = data.map { |row| GuardTable.new(row).solve.values }
      FamilyOverlap.report(data,projects) do |needs,uses,score,_|
        inputs = JointInputFloor.partition(needs,uses).fetch(:initial)
        groups = Hash.new { |h,k| h[k] = {} }
        inputs.each do |input,targets|
          i,_,token = input
          id,index,_ = JSON.parse(token.delete_prefix("review:"))
          request = runs[i][5].fetch(id).fetch(index)
          status,signature = FirstReviewReuse.signature(scans[i],tables[i],request)
          next unless status == :slot
          slot,name = signature
          tags = candidates[i][slot]
          result = lookup(tables[i],tags,name)
          groups[result][input] = targets
          groups[[:tags,tags == Set["nil"] ? :nil_only : :other]][input] = targets if tags
          groups[[:source,slot.split(":").first]][input] = targets unless tags
        end
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        groups.each do |key,rows|
          ids,_,_,bound = JointInputFloor.floor(rows,needs.size-(3541-score))
          p [key,rows.size,CohortCurve.counts(ids,masks),bound]
        end
      end
    end
  end
end
