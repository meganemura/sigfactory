# frozen_string_literal: true

require_relative "call_shapes"

module Chain
  # Preserve each receiver occurrence with all argument nodes. The
  # positional price key alone does not encode enough to select overloads.
  class ProductSites < CallShapes
    def receiver_request(recv,key,name)
      request = super
      (@owners_by_request ||= {}.compare_by_identity)[request] = key
      request
    end

    def positions(request)
      calls = call_sites(request)
      root = @roots.fetch(request)
      return unless calls && root
      [request,@owners_by_request.fetch(request),[root.location.start_offset,root.location.end_offset],
        calls.map { |c| [c.location.start_offset,c.location.end_offset] },flow(request)]
    end

    def self.collect_positions(root,lookup)
      result = nil
      gather(root,lookup,extend_contracts: true) do |scan,_,_,demands|
        result = demands.transform_values { |requests| requests.map { |r| scan.positions(r) } }
      end
      result
    end
  end
end
