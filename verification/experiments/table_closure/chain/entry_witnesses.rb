# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  class EntryWitnesses < EntryPackets
    def skip_entry?(id) = !cohort.include?(id)

    def direct_yield?(entry,name)
      owner,side,info = entry
      return false unless Array===info && info[2]==name
      key = ["::#{owner}",side,name]
      rows = defs.fetch(key,[])
      return false unless rows.one?
      body = rows.first
      line = body.location.start_line
      _,path,start = @locations.find { |limit,*| limit>=line }
      return false unless path && info.first=="/runbox/app#{path}" && info[1]==line-start
      return false unless Prism::StatementsNode===body.body && body.body.body.one?
      !body.parameters && Prism::YieldNode===body.body.body.first && !body.body.body.first.arguments
    end

    # A literal yield inside a verified wrapper preserves lexical self.
    # Require this for every enclosing block, on every possible host.
    def receiver_set(call,scope,edges)
      original = catch(:blocked) { super }
      return original if Array===original
      throw :blocked,original unless original==:context && @in_block.include?(call) &&
        (!call.receiver || Prism::SelfNode===call.receiver)
      path = @paths[call]
      throw :blocked,:context if !path || path.empty?
      @trace << :witness_attempt
      proof = []
      bindings = {}.compare_by_identity
      path.each do |outer|
        throw :blocked,:context unless Prism::CallNode===outer && !outer.arguments && !outer.safe_navigation?
        hosts,side = receiver_set(outer,scope,proof)
        throw :blocked,:context if hosts.empty?
        name = outer.name.to_s
        modes = Set.new
        throw :blocked,:context unless hosts.all? do |host|
          entry = lookup(host,side,name)
          next false unless entry
          owner,eigen,info = entry
          if owner=="Kernel" && !eigen && %w[tap then yield_self].include?(name)
            modes << :receiver
            Array===info && info.first=="<internal:kernel>" && info[2]==(name=="tap" ? "tap" : "then")
          else
            modes << :nil
            direct_yield?(entry,name)
          end
        end
        bindings[outer] = modes.first if modes.one?
        charge(outer,scope,proof)
      end
      owner = scope.first.delete_prefix("::")
      hosts = @descendants[owner].dup
      hosts << owner if scope[1]
      throw :blocked,:context if hosts.empty?
      (@bindings ||= {}.compare_by_identity)[call] = bindings
      edges.concat(proof.uniq)
      @evidence << :lexical_witness
      @trace << :lexical_witness
      [hosts.uniq,scope[1]]
    end

    def values_for(id,node,scope,edges,default=false)
      return super unless @bindings && !default && Prism::LocalVariableReadNode===node && node.depth.zero?
      call = @bindings.keys.find { |site| site.arguments&.arguments&.include?(node) }
      outer = @paths[call]&.last
      mode = @bindings.dig(call,outer)
      return super unless mode && Prism::BlockNode===outer.block
      params = outer.block.parameters
      return super unless Prism::BlockParametersNode===params && params.locals.empty?
      formals = params.parameters&.compact_child_nodes
      return super unless formals&.one? && Prism::RequiredParameterNode===formals.first && formals.first.name==node.name
      parts = ResponseRoute.nodes(outer.block)
      throw :blocked,:reassigned if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) ||
        (Prism::CallNode===n && Requirements::REFLECTION.include?(n.name)) }
      @trace << :witness_value
      return [scalar("nil")] if mode==:nil
      throw :blocked,:implicit_receiver unless outer.receiver
      values_for(id,outer.receiver,scope,edges)
    end

    def route(call,key,edges)

      before = @trace.size
      state = super
      if state==:here && @trace.drop(before).include?(:lexical_witness)
        token = [method_id(key),"confirmed_entry",call.location.start_offset]
        edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
        @trace << :confirmed_entry
      end
      state
    end
  end
end
