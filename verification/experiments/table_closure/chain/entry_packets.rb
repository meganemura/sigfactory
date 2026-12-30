# frozen_string_literal: true

require_relative "operand_inputs"

module Chain
  class EntryPackets < OperandInputs
    attr_reader :packets
    Packet = Data.define(:sites,:edges,:trace,:needs)
    def skip_entry?(id) = false

    def apply(model,extra=[])
      @packets,@traces = {},{}
      @forwarded,@uncertain = {},Set.new
      super
    end

    def constructor(call,key)
      scope = @contexts[call]
      throw :blocked,:unobserved unless scope
      type = seed(call.receiver,scope,receiver:true)
      throw :blocked,:constant unless type=="singleton(#{key.first})"
      host = key.first.delete_prefix("::")
      throw :blocked,:factory unless lookup(host,true,"new")==["Class",false,0]
      line = defs.fetch(key).first.location.start_line
      _,file,start = @locations.find { |limit,*| limit>=line }
      expected = [host,false,["/runbox/app#{file}",line-start,"initialize"]] if file
      throw :blocked,:position unless expected && lookup(host,false,"initialize")==expected
      @evidence.merge(%i[ordinary_new constant_identity])
      :here
    end

    # Bind the whole call once. For opaque expansions, only an invariant
    # positional prefix before the first expansion can be projected.
    def columns(params,call)
      return {} if call.attribute_write?
      bare = call.copy(block:nil)
      mapping = nominal_bindings(params,bare)
      return mapping if Hash===mapping
      return {} unless %i[forwarded dynamic_keyword].include?(mapping)
      return {} unless params.requireds.all? { |p| Prism::RequiredParameterNode===p }
      names = params.compact_child_nodes.filter_map { |n| n.name if n.respond_to?(:name) }
      return {} unless names.uniq.size==names.size
      prefix = (call.arguments&.arguments || []).take_while do |arg|
        !%i[splat_node forwarding_arguments_node keyword_hash_node].include?(arg.type)
      end
      @trace << :prefix
      params.requireds.map(&:name).zip(prefix).filter_map { |name,arg| [name,[:actual,arg]] if arg }.to_h
    end

    def build_packet(key,params)
      @trace,@depth,@evidence = [],0,Set[:entry_packet,:reviewed_entry,:all_calls,:fixed_definitions,:argument_binding,:input_superset]
      edges = [fee(key)]
      sites = possible_calls(key,params).map do |kind,call|
        state = catch(:blocked) do
          case kind
          when :constructor then constructor(call,key)
          when :name then route(call,key,edges)
          else :indirect
          end
        end
        [state,call, %i[here mixed].include?(state) ? columns(params,call) : {}]
      end
      Packet.new(sites,edges,@trace,@evidence)
    end

    def collect(id)
      @traces[id] = []
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      throw :blocked,:ambiguous unless defs.fetch(key,[]).one?
      packet = @packets[key] ||= build_packet(key,params)
      @trace = @traces[id] = packet.trace.dup
      @depth,@evidence = 0,packet.needs.dup
      states = @routes[id] = packet.sites.map(&:first)
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      reason = (states - %i[here elsewhere mixed]).first
      throw :blocked,reason if reason
      throw :blocked,:no_anchor unless states.include?(:here)
      edges = @model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate } + packet.edges
      packet.sites.each do |state,call,mapping|
        next if state==:elsewhere
        mode,expr = mapping[param.name]
        throw :blocked,:binding unless expr && %i[actual default].include?(mode)
        scope = mode==:default ? key : @contexts[call]
        vals = values_for(id,expr,scope,edges,mode==:default)
        throw :blocked,:empty if vals.empty?
        edges.concat(vals)
      end
      edges.map { |e| e.kind==:actual ? e.with(requires:e.requires | @evidence.to_a) : e }
    end
  end
end
