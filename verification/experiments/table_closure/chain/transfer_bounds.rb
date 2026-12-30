# frozen_string_literal: true

require_relative "product_consumers"

module Chain
  # A reviewed input must reach one of these sinks on every path.
  # Each sink must independently become known, possibly by payment.
  # Never manufacture a seed for an unknown sink.
  class TransferBounds < ProductConsumers
    # Includes stalled upstream chains as well as direct stops.
    def consumer_candidate?(_rows) = true

    def consumer_needs(_id) = %i[total_identity entry_coverage reviewed_transfer]

    def store_bound?(src)
      @model.seeds.key?(src) || (@model.targets.include?(src) && !@model.missing.include?(src))
    end

    def sink(src,pos=nil)
      throw :reject,:self_cycle if src==@input
      throw :reject,:no_bound unless store_bound?(src)
      [[src,pos]]
    end

    def consumers(id)
      @input = id
      key, = @formal_index.fetch(id) { throw :reject,:definition }
      verify_body(key)
      input_consumers(id)
    end

    def verify_body(key)
      owner = key.first.delete_prefix("::")
      line = defs.fetch(key).first.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      expected = [owner,key[1],["/runbox/app#{file}",line-start,key.last]] if file
      throw :reject,:inactive unless expected && lookup(owner,key[1],key.last)==expected
    end

    def argument_sink(call,key,names,writes)
      # A default expression can fail before the receiving body sees
      # the value. Only scalar entries with inert defaults qualify.
      super.each do |id,_|
        _,params, = @formal_index.fetch(id)
        params.compact_child_nodes.each do |param|
          throw :reject,:binding unless SCALAR.include?(param.type)
          throw :reject,:default if param.respond_to?(:value) && !SIMPLE.include?(param.value.type)
        end
      end
    end
  end
end
