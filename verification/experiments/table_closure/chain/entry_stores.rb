# frozen_string_literal: true

require_relative "signature_floor"
require_relative "../input"

module Chain
  class EntryStores < Source
    def stores(ids)
      links = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |key,rows|
        next unless rows.one? && !key[1] && rows.first.body
        ResponseRoute.nodes(rows.first.body).grep(Prism::InstanceVariableWriteNode).each do |store|
          read = store.value
          next unless Prism::LocalVariableReadNode === read
          id = parameter_id(key,read.name)
          links[id] << field(key,store.name) if ids.include?(id)
        end
      end
      links
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      widths = []
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(g,ids,_,_,missing,kinds),i|
          model = Minimum.new(g)
          known = model.close(chosen.filter_map { |app,id| id if app == i })
          open = (ids - missing).to_set - known
          inputs = (open & model.forced).select do |id|
            id.start_with?("p:") && %i[no_visible_call parameter_shape].include?(kinds[id])
          end.to_set
          entries = inputs.group_by { |id| SignatureFloor.method_key(id) }
          widths.concat(entries.values.map(&:size))
          scan = new
          scan.scan(Prism.parse(Input.read(roots[i])).value)
          yield i,scan,entries,kinds,known,chosen if block_given?
          links = scan.stores(inputs)
          multi = entries.values.select { |v| v.size > 1 }.flatten.to_set
          stores = links.values.reduce(Set.new,:|)
          extra = (model.close(known | inputs) & open) - inputs
          {inputs: inputs,multi: multi,with_store: links.keys,multi_store: links.keys & multi.to_a,
           open_fields: stores & open,extra: extra,extra_fields: extra.grep(/^v:/),
           extra_returns: extra.grep(/^m:/),extra_parameters: extra.grep(/^p:/),
           linked_fields: extra & stores}.each do |label,keys|
            groups[label].merge(keys.map { |id| [i,id] })
          end
        end
      end
      p [widths.size,widths.tally]
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |label,v| p [label,CohortCurve.counts(v,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryStores.report(data,inputs.map(&:first),inputs.map(&:last))
end
