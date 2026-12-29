# frozen_string_literal: true

require_relative "block_contracts"
require_relative "callback_hosts"

module Chain
  class BlockHosts < CallbackHosts
    def resolve(table,id,call)
      owner,sep,_ = id.delete_prefix("m:").partition(/[.#]/)
      @owners = {call => [owner,sep == "."]}
      hosts(table,call)
    end

    def self.report(data,pairs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      readers = pairs.map { |pair| PinnedDispatch.new(*pair) }
      selected = {}
      scan = new
      BlockContracts.report(data,pairs,projects) do |i,id,calls,paid|
        selected[i] = paid
        family = calls.all? { |call| call.name == :respond_to } ? :mime : :rest
        groups[family] << [i,id]
        hits = calls.map { |call| scan.resolve(tables[i],id,call) }.uniq
        kind,owner,info = hits.first
        label = if !hits.one?
                  :mixed
                elsif kind == :gem && readers[i].body(owner,info)
                  owner.first == "::ActionController::MimeResponds" ? :mime_body : :pinned
                else
                  kind
                end
        groups[[family,label]] << [i,id]
      end
      [:mime,:rest,:both].each do |family|
        direct = family == :both ? groups[:mime] | groups[:rest] : groups[family]
        selected.each do |i,paid|
          graph,ids,_,_,missing = data[i]
          model = Minimum.new(graph)
          known = model.close(paid)
          grant = direct.filter_map { |app,id| id if app == i }.to_set
          extra = (model.close(known | grant) - known - grant) & (ids - missing)
          extra.each { |id| groups[[:extra,family]] << [i,id] }
        end
        groups[[:extra,family]]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
