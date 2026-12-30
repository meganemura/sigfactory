# frozen_string_literal: true

require_relative "ordered_slice"

module Chain
  class DestinationObligations < NominalCalls
    attr_reader :audit,:checks
    def from_method(call)
      return if call.receiver && !(Prism::SelfNode===call.receiver)
      return if call.block || call.safe_navigation? || call.attribute_write? ||
        Requirements::REFLECTION.include?(call.name) || %i[method_missing send __send__ public_send].include?(call.name)
      owner = @key.first.delete_prefix("::")
      hosts = @hosts[@key[1] ? "<#{owner}>" : owner]
      return if hosts.empty?
      sources = Set.new
      possible = hosts.flat_map do |host|
        entry = lookup(host,@key[1],call.name.to_s)
        return unless entry
        key = ["::#{entry[0]}",entry[1],call.name.to_s]
        return unless identity(key)==entry && Hash===nominal_bindings(defs[key].first.parameters,call)
        src = method_id(key)
        sources << src
        type = @model.seeds[src]
        return unless Graph.exact?(type) && type.start_with?("::")
        @evidence << src
        classes = @hosts[type.delete_prefix("::")]
        return if classes.empty?
        classes.map { |c| [c,false] }
      end
      @fees[dispatch_token(call)] = sources.to_a
      possible
    end


    def prepare(tree,lines)
      @lines = lines
      index_scopes(tree)
      scan(tree)
      @keys = defs.keys.to_h { |k| [method_id(k),k] }
      @names = defs.keys.group_by(&:last)
      @hosts = Hash.new { |h,k| h[k]=[] }
      @modules.each do |host,info|
        next unless info["class"]
        info.fetch("objects",[]).each { |owner| @hosts[owner] << host }
        info.fetch("itself",[]).each { |owner| @hosts[owner] << host if owner.start_with?("<") }
      end
      self
    end

    def identity(key)
      bodies = defs.fetch(key,[])
      return unless bodies.one?
      line = bodies.first.location.start_line
      _,file,start = @lines.find { |limit,*| limit>=line }
      [key.first.delete_prefix("::"),key[1],["/runbox/app#{file}",line-start,key.last]] if file
    end

    def active?(key)
      owner = key.first.delete_prefix("::")
      expected = identity(key)
      expected && lookup(owner,key[1],key.last)==expected
    end

    def receivers(node)
      leaves = @flow.values[node]
      return unless leaves && !leaves.empty?
      leaves.flat_map do |leaf|
        if ExitSlice::Param===leaf
          src = parameter_id(@key,leaf.name)
          type = @model.seeds[src]
          return unless Graph.exact?(type) && type.start_with?("::")
          @evidence << src
        elsif Prism::SelfNode===leaf
          name = @key.first.delete_prefix("::")
          hosts = @hosts[@key[1] ? "<#{name}>" : name]
          return if hosts.empty?
          next hosts.map { |host| [host,@key[1]] }
        elsif Prism::Node===leaf && (LITERALS.key?(leaf.type) ||
            %i[constant_read_node constant_path_node call_node].include?(leaf.type))
          type = seed(leaf,@key)
          if !type && Prism::CallNode===leaf
            possible = from_method(leaf)
            return unless possible
            next possible
          end
          return unless type
          if type.start_with?("singleton(::")
            next [[type.delete_prefix("singleton(::").delete_suffix(")"),true]]
          end
        else
          return
        end
        name = type.delete_prefix("::")
        return unless @modules.dig(name,"class") && !@hosts[name].empty?
        @hosts[name].map { |h| [h,false] }
      end.uniq
    end

    def dispatch_token(call)
      "dispatch:"+JSON.generate([@id,"destination",call.location.start_offset,call.location.end_offset])
    end

    def destinations(call)
      throw :stop,:shape if call.attribute_write? || call.block || call.safe_navigation? ||
        %i[method_missing send __send__ public_send initialize new].include?(call.name)
      candidates = @names.fetch(call.name.to_s,[]).select do |k|
        active?(k) && Hash===nominal_bindings(defs[k].first.parameters,call)
      end
      throw :stop,:no_candidate if candidates.empty?
      hosts = receivers(call.receiver)
      if hosts
        keys = hosts.map do |host,side|
          entry = lookup(host,side,call.name.to_s)
          candidates.find { |k| identity(k)==entry } || throw(:stop,:different_body)
        end.uniq
      else
        throw :stop,:receiver unless @hypothesis
        @needs << :hypothetical_destination
        keys = candidates
      end
      sources = keys.map { |k| method_id(k) }
      throw :stop,:no_bound unless sources.all? { |s| s!=@id && !@model.missing.include?(s) &&
        (@model.targets.include?(s) || @model.seeds.key?(s)) }
      token = dispatch_token(call)
      @fees[token] = sources
      sources
    end

    def collect
      throw :stop,:caller unless @key && active?(@key)
      body = defs.fetch(@key).first
      @flow = OrderedSlice.analyze(body)
      throw :stop,:flow unless @flow
      @needs = Set[:fixed_definitions,:body_identity,:reviewed_dispatch,:destination_obligation]
      @evidence,@fees = Set.new,{}
      values = @flow.returns.flat_map do |leaf|
        case leaf
        when :nil then ["nil"]
        when Prism::CallNode
          throw :stop,:implicit unless leaf.receiver
          destinations(leaf)
        when ExitSlice::Param then [parameter_id(@key,leaf.name)]
        when Prism::Node then [LITERALS[leaf.type] || throw(:stop,:other)]
        else throw :stop,:unknown
        end
      end
      throw :stop,:unused if @fees.empty?
      values.uniq
    end

    def apply(model,ids,hypothesis:false)
      @model,@hypothesis,@audit,@checks = model,hypothesis,{},{}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      ids.each do |id|
        next unless model.targets.include?(id) && model.requirements[id].empty? && !model.missing.include?(id)
        @key,@id = @keys[id],id
        result = audit[id] = catch(:stop) { collect }
        next unless Array===result
        checks[id] = @fees
        graph.rows[id] = graph.rows[id].select { |e| e.kind==:gate }
        @fees.each_key do |fee|
          prices[fee] = :review
          graph.add(fee,:review,stop: :outside)
          graph.add(id,:gate,source:fee)
        end
        @evidence.each { |src| graph.add(id,:receiver_evidence,source:src) }
        result.each do |term|
          attrs = term.start_with?("m:","p:") ? {source:term} : {literal:term}
          graph.add(id,:return,**attrs,requires:@needs.to_a)
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
