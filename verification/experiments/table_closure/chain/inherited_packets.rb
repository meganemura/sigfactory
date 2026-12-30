# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  class InheritedPackets < EntryPackets
    Passed = Data.define(:id)

    def setup(tree,lines,rbs)
      super
      @forwarders = Hash.new { |h,k| h[k]=[] }
      defs.each do |key,bodies|
        next if key[1]
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |n|
            next unless Prism::SuperNode===n || Prism::ForwardingSuperNode===n
            @forwarders[key.last] << [key,body,n]
          end
        end
      end
      self
    end

    def location(body,name)
      line = body.location.start_line
      _,file,start = @locations.find { |limit,*| limit>=line }
      throw :blocked,:file unless file
      ["/runbox/app#{file}",line-start,name]
    end

    def projection(owner,body,node,params)
      parts = ResponseRoute.nodes(body)
      throw :blocked,:scope if parts.any? { |p| p!=body && (ExitSlice::NEST.include?(p.type) || Prism::BlockNode===p) }
      throw :blocked,:dynamic if parts.grep(Prism::CallNode).any? { |p| Requirements::REFLECTION.include?(p.name) }
      @contexts[node] = owner
      if Prism::SuperNode===node
        template = Prism.parse("relay()").value.statements.body.first
        return columns(params,template.copy(arguments:node.arguments))
      end
      from = body.parameters&.compact_child_nodes || []
      to = params.compact_child_nodes
      throw :blocked,:shape unless from.size==to.size && (from+to).all? { |p| Prism::RequiredParameterNode===p }
      throw :blocked,:mutation if parts.any? { |p| p.type.to_s.include?("write") || p.type.to_s.include?("target") }
      to.zip(from).to_h { |dest,src| [dest.name,[:actual,Passed.new(parameter_id(owner,src.name))]] }
    end

    def build_packet(key,params)
      throw :blocked,:singleton if key[1]
      parent = key.first.delete_prefix("::")
      name = key.last
      sites = @forwarders[name].filter_map do |owner,body,node|
        next if owner==key
        child = owner.first.delete_prefix("::")
        hosts = @descendants[child].select do |host|
          chain = @modules.fetch(host).fetch("objects")
          chain.include?(parent) && chain.index(child)<chain.index(parent)
        end
        next if hosts.empty?
        throw :blocked,:duplicate unless defs.fetch(owner).one?
        hosts.each do |host|
          chain = @modules.fetch(host).fetch("objects")
          throw :blocked,:inactive unless lookup(host,false,name)==[child,false,location(body,name)]
          entry = lookup_chain(chain.drop(chain.index(child)+1),name)
          throw :blocked,:target unless entry==[parent,false,location(defs.fetch(key).first,name)]
        end
        [:here,node,projection(owner,body,node,params)]
      end
      packet = super
      inherited = packet.sites.any? do |state,call,_|
        next false unless %i[here mixed].include?(state) && !call.block && !@in_block.include?(call)
        next false unless !call.receiver || Prism::SelfNode===call.receiver
        source = @contexts[call]
        next false unless source && !source[1] && source.first!=key.first && defs.fetch(source,[]).one?
        from = source.first.delete_prefix("::")
        @descendants[from].any? do |host|
          lookup(host,false,source.last)==[from,false,location(defs.fetch(source).first,source.last)] &&
            lookup(host,false,name)==[parent,false,location(defs.fetch(key).first,name)]
        end
      end
      throw :blocked,:no_inheritance if sites.empty? && !inherited
      packet.needs << :verified_super unless sites.empty?
      packet.needs << :inherited_entry if inherited
      packet.sites.concat(sites)
      packet
    end

    def values_for(id,node,scope,edges,default=false)
      return [transfer(id,node.id)] if Passed===node
      super
    end
  end
end
