# frozen_string_literal: true

require_relative "direct_summary"

module Chain
  class RailSourceAudit < DirectSummary
    def dispatch(edge)
      _,_,_,name,dest,block = edge
      if dest.last == "initialize" && name == "new"
        kind,owner,info = FieldLookup.first(@table,[dest.first,true,name])
        return [:constructor,owner && info[2] == name ? kind : :unknown]
      end
      marker = dest.first.delete_prefix("::")
      marker = "<#{marker}>" if dest[1]
      owners = @table.flat_map do |host,entry|
        %w[objects itself].filter_map do |side|
          next unless entry[side]&.include?(marker)
          _,owner,info = FieldLookup.first(@table,[host,side == "itself",name])
          owner && info[2] == name ? [owner,info] : :gap
        end
      end.uniq
      status = if owners.empty? || owners.include?(:gap)
                 :gap
               elsif owners.one?
                 :one
               else
                 :multiple
               end
      [block ? :block_call : :ordinary,status]
    end

    def self.report(raw,tables,projects)
      scans = tables.map.with_index { |table,i| new(table,i) }
      rows = {}
      raw.each_with_index do |entries,i|
        entries.each do |id,edges|
          kind,_,sources = scans[i].row(id,edges)
          rows[[i,id]] = sources if kind == :rails
        end
      end
      frequency = rows.values.flatten(1).tally
      top = frequency.keys.sort_by { |source| [-frequency.fetch(source),JSON.generate(source)] }.take(10).to_set
      constructors = Hash.new(0)
      groups = Hash.new { |h,k| h[k] = Set.new }
      rows.each do |target,sources|
        i,id = target
        rank = sources.all? { |key| top.include?(key) } ? :top : :outside
        edges = raw[i].fetch(id)
        edges.each do |edge|
          next unless edge[3] == "new"
          _,owner,info = FieldLookup.first(tables[i],[edge[4].first,true,"new"])
          constructors[[rank,owner,info]] += 1
        end
        statuses = edges.map { |e| scans[i].dispatch(e) }.uniq
        names = edges.map { |e| e[3] }.uniq
        groups[[rank,statuses.one? ? statuses.first : :mixed]] << target
        groups[[rank,names.one? ? names.first : :mixed]] << target
        groups[[rank,:all]] << target
      end
      yield constructors if block_given?
      masks = CohortCurve.masks(rows.keys.to_set,projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
