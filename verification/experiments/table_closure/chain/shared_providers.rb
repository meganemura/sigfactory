# frozen_string_literal: true

require_relative "provider_results"
require_relative "active_bodies"
require_relative "ordered_slice"

module Chain
  class SharedProviders < ProviderResults
    include ActiveBodies
    include OrderedSlice::Reads

    def eligible?(id)
      super
      @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:call_result }
    end

    def invoke(host,eigen,node,depth)
      msg = node.name.to_s
      return super if @demand || node.attribute_write? || Requirements::REFLECTION.include?(node.name) ||
        %i[send public_send __send__ method_missing initialize new].include?(node.name) || NONLOCAL.include?(node.name)
      if node.block
        throw :stop,:block unless Prism::BlockNode===node.block
        throw :stop,:jump if ResponseRoute.nodes(node.block).any? { |n| %i[break_node return_node redo_node retry_node].include?(n.type) }
      end
      owner,side,info = lookup(host,eigen,msg)
      return super unless Array===info && info[2]==msg && String===info.first
      key = ["::#{owner}",side,msg]
      if info.first.start_with?("/runbox/app/app/")
        id = method_id(key)
        return super unless @model.prices[id]==:slot && id!=@current
        recover_app(key,info)
        rows = @targets.fetch(id,[])
        throw :stop,:definition unless rows.one? && rows.first.last==info.first && rows.first[1].location.start_line==info[1]
        events[@current] << :app_provider
      elsif info.first.start_with?("/runbox/gems/")
        pin = @pins.pinned_source(info.first)
        return super unless Array===pin
        matches = bodies(pin.last).count { |k,d| k==key && d.location.start_line==info[1] }
        return super unless matches==1 || (matches.zero? && locate(key,info))
        id = "external:" + JSON.generate([key,nil])
        throw :stop,:collision if @model.prices.key?(id) && @model.prices[id]!=:external
        events[@current] << :pinned_provider
        @needs << :external_coverage
      else
        return super
      end
      @needs.merge(%i[provider_bound fixed_definitions universal_return])
      [Slot.new(id)]
    end

    def provider_ids(terms)
      terms.grep(Slot).map(&:id).select { |s| s.start_with?("external:","m:") }.uniq
    end
  end
end
