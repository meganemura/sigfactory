# frozen_string_literal: true

require_relative "complete_exits"

module Chain
  class IntermediateCalls < CompleteExits
    attr_reader :inner_spans, :intermediate_checks, :receiver_inputs

    def gem_container(info,call,receiver = nil)
      span = [call.location.start_offset,call.location.end_offset]
      stops = (@gem_stops ||= {})
      stops[span] = :pin
      pair = @rbs.pinned_source(info.first)
      return unless Array === pair
      stops[span] = :parse
      defs,sites = (@container_defs ||= {})[pair.last] ||= begin
        tree = Prism.parse_file(pair.last)
        return unless tree.success?
        nodes = ResponseRoute.nodes(tree.value)
        [nodes.grep(Prism::DefNode).group_by { |d| [d.location.start_line,d.name.to_s] },
         nodes.grep(Prism::CallNode).group_by { |c| (c.block || c).location.start_line },nodes]
      end
      entries = defs.fetch(info.drop(1),[])
      stops[span] = :definition
      if receiver && entries.empty?
        calls = sites.fetch(info[1],[])
        blocks = calls.select { |c| Prism::BlockNode === c.block }
        stops[span] = if calls.any? { |c| %i[attr_reader attr_writer attr_accessor].include?(c.name) }
                        :attribute
                      elsif blocks.empty?
                        :no_block
                      else
                        :ambiguous_block
                      end
        return unless blocks.one?
        generator = blocks.first
        stops[span] = :other_block
        return unless %i[define_method define_singleton_method].include?(generator.name)
        names = generator.arguments&.arguments
        stops[span] = :computed_name
        return unless names&.one? && [Prism::StringNode,Prism::SymbolNode].include?(names.first.class)
        stops[span] = :different_name
        return unless names.first.unescaped == info.last
        block = generator.block
        stops[span] = :block_shape
        return if block.parameters && !(Prism::BlockParametersNode === block.parameters)
        return if ResponseRoute.nodes(block).any? do |node|
          %i[next_node return_node it_local_variable_read_node].include?(node.type) ||
            (Prism::LocalVariableReadNode === node && !node.depth.zero?)
        end
        entries = [block]
      end
      return unless entries.one?
      d = entries.first
      stops[span] = :shape
      params = Prism::BlockNode === d ? d.parameters&.parameters : d.parameters
      return unless positional_shape?(params,call)
      stops[span] = :dynamic
      return if ResponseRoute.nodes(d).any? do |n|
        Prism::YieldNode === n || (Prism::CallNode === n && %i[eval binding instance_eval class_eval module_eval].include?(n.name))
      end
      return container_exits(d) unless receiver
      nominal_gem_exits(d,call,receiver,params)
    end

    attr_reader :gem_stops

    attr_reader :memo_checks

    # Definition stability says nothing about pre-existing object state.
    # Across methods require the existing all-stores and initialization
    # premises. Include previous executions of the memoizing write itself.
    attr_reader :prior_checks

    def gem_initial_store(receiver,info,leaf,span)
      @prior_checks[span] = :gem_pin
      pair = @rbs.pinned_source(info.first)
      return unless Array === pair
      @prior_checks[span] = :gem_definition
      index,_,nodes = @container_defs&.[](pair.last)
      unless nodes
        tree = Prism.parse_file(pair.last)
        return unless tree.success?
        nodes = ResponseRoute.nodes(tree.value)
        index = nodes.grep(Prism::DefNode).group_by { |d| [d.location.start_line,d.name.to_s] }
      end
      ds = index.fetch(info.drop(1),[])
      return unless ds.one? && Prism::StatementsNode === ds.first.body
      @prior_checks[span] = :gem_initial_value
      write = ds.first.body.body.first
      return unless Prism::InstanceVariableWriteNode === write && write.name == leaf.name
      value = LITERALS[write.value.type]
      return unless value
      @prior_checks[span] = :gem_writers
      return unless nodes.include?(leaf) && @stores.fetch(leaf.name,[]).empty?
      return if @dynamic.include?(receiver) || @writers.include?(leaf.name.to_s.delete_prefix("@"))
      return if nodes.any? do |n|
        (Prism::CallNode === n && %i[eval binding instance_eval class_eval module_eval
          attr_accessor attr_writer instance_variable_set remove_instance_variable].include?(n.name)) ||
          (n.type.to_s.start_with?("instance_variable_") && n.name == leaf.name &&
            !(Prism::InstanceVariableReadNode === n) && n != write && n != leaf)
      end
      @prior_checks[span] = :gem_verified
      value
    end

    def initialized_memo(receiver,leaf,span)
      name = leaf.name

      checks = (@prior_checks ||= {})
      checks[span] = :receiver
      return unless receiver.start_with?("::") && @modules.dig(receiver.delete_prefix("::"),"class")
      checks[span] = :initializer
      owner = receiver.delete_prefix("::")
      target,eigen,info = lookup(owner,false,"initialize")
      if Array === info && !eigen && info.last == "initialize" && info.first.to_s.start_with?("/runbox/gems/")
        return gem_initial_store(receiver,info,leaf,span)
      end
      checks[span] = info == 0 ? :native : :missing unless target && Array === info
      key = [receiver,false,"initialize"]
      ds = defs.fetch(key,[])
      return unless ds.one? && Prism::StatementsNode === ds.first.body
      d = ds.first
      line = d.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      return unless file && lookup(owner,false,"initialize") == [owner,false,["/runbox/app#{file}",line-start,"initialize"]]
      checks[span] = :writer
      return if @dynamic.include?(receiver) || @writers.include?(name.to_s.delete_prefix("@"))
      writes = @stores.fetch(name,[])
      return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first && d.body.body.first.equal?(writes.first)
      checks[span] = :value
      value = LITERALS[writes.first.value.type]
      return unless value
      checks[span] = :verified
      value
    end

    def memo_exits(d,leaf,receiver,span)
      proof = []
      rhs = literal_exits(leaf.value,receiver) do |type,call|
        nested_gem_exit(type,call,proof)
      end
      body = d.body.body if Prism::StatementsNode === d.body
      prior = body[-2] if body && body.last.equal?(leaf)
      stored = LITERALS[prior.value.type] if Prism::InstanceVariableWriteNode === prior && prior.name == leaf.name
      adjacent = stored
      stored ||= initialized_memo(receiver,leaf,span)
      known = !rhs.empty? && rhs.all? { |type| Graph.exact?(type) }
      (@memo_checks ||= {})[span] = [!!stored,known,leaf.value.type]
      throw :unknown unless stored && known
      @needs.merge(%i[after_initialization all_stores field_identity]) unless adjacent
      @signatures |= proof
      @needs << :rbs unless proof.empty?
      rhs | ([stored] - %w[nil false])
    end

    def nominal_gem_exits(d,call,receiver,params)
      nodes = ResponseRoute.nodes(d)
      span = [call.location.start_offset,call.location.end_offset]
      stops = (@gem_stops ||= {})
      stops[span] = :control
      return if nodes.any? do |n|
        (n != d && %i[def_node block_node lambda_node rescue_node ensure_node retry_node
          redo_node break_node class_node module_node singleton_class_node].include?(n.type)) ||
          (Prism::CallNode === n && n.name == :local_variable_set)
      end
      bindings = nominal_bindings(params,call)
      writes = nodes.filter_map { |n| n.name if n.type.to_s.match?(/local_variable_.*(write|target)/) }.to_set
      catch(:unknown) do
        leaves = (nodes.grep(Prism::ReturnNode) + [d.body]).flat_map { |n| alternatives(n) }
        result = leaves.flat_map do |leaf|
          next "nil" unless leaf
          stops[span] = leaf.type
          if Prism::InstanceVariableOrWriteNode === leaf
            next memo_exits(d,leaf,receiver,span)
          elsif Prism::LocalVariableReadNode === leaf
            throw :unknown unless leaf.depth.zero? && !writes.include?(leaf.name)
            mode,value = bindings[leaf.name]
            throw :unknown unless mode == :actual || mode == :default
            # Caller self and callee self may differ. Only use literals.
            leaf = value
          elsif Prism::SelfNode === leaf
            next receiver
          end
          case leaf
          when Prism::ArrayNode then "::Array"
          when Prism::HashNode then "::Hash"
          else LITERALS[leaf.type] || throw(:unknown)
          end
        end.to_set
        stops[span] = :resolved
        result
      end
    end

    attr_reader :container_parameters, :container_reads

    def actual_values(value)
      needs,signatures = @needs.dup,@signatures.dup
      values = catch(:unknown) { super }
      return values if values
      @needs,@signatures = needs,signatures
      shapes = receiver_values(value)
      throw :unknown if shapes.empty? || !shapes.subset?(Set["::Array","::Hash"])
      shapes | [:erased_container]
    end

    def receiver_only_argument?(id,values)
      return false unless values.include?(:erased_container)
      shapes = values - [:erased_container]
      if shapes.subset?(Set["::Array","::Hash"])
        (@container_parameters ||= {})[id] = [shapes,@needs.dup,@signatures.dup]
      end
      true
    end

    # Evaluate only the receiver class of each normal app exit. A returned
    # self refers to the actual receiver, including inherited methods.
    def app_receiver_exits(type,call)
      dest,bindings = indexed_target(type,call,@locations)
      throw :unknown unless dest
      d = defs.fetch(dest).first
      throw :unknown unless Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d)
      throw :unknown if nodes.any? do |n|
        (n != d && %i[def_node class_node module_node singleton_class_node block_node lambda_node
          rescue_node ensure_node retry_node break_node redo_node].include?(n.type)) ||
          (Prism::CallNode === n && %i[binding eval local_variable_set instance_eval].include?(n.name))
      end
      writes = nodes.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.group_by(&:name)
      paths = (nodes.grep(Prism::ReturnNode) + [d.body]).flat_map { |n| alternatives(n) }
      paths.flat_map { |n| transfer_leaves(n,writes,d.body) }.reduce(Set.new) do |out,leaf|
        case leaf
        when nil then out | ["nil"]
        when Prism::SelfNode then out | [type]
        when Prism::ArrayNode then out | ["::Array"]
        when Prism::HashNode then out | ["::Hash"]
        when Prism::LocalVariableReadNode
          mode,arg = bindings[leaf.name]
          throw :unknown unless mode == :actual && leaf.depth.zero? && !writes.key?(leaf.name)
          out | receiver_values(arg)
        else out | [seed(leaf,dest) || throw(:unknown)]
        end
      end
    end

    def receiver_values(node)

      needs,signatures = @needs.dup,@signatures.dup
      result = catch(:unknown) { super }
      return result if result
      @needs,@signatures = needs,signatures
      while Prism::LocalVariableReadNode === node
        write = @locals[node.name]
        if !write && node.depth.zero? && @key && @written && !@written.include?(node.name)
          id = parameter_id(@key,node.name)
          if !facts.key?(id) && (entry = @container_parameters&.[](id))
            shapes,needs,sigs = entry
            @needs.merge(needs)
            @signatures |= sigs
            (@container_reads ||= Set.new) << id
            return shapes
          end
        end
        throw :unknown unless node.depth.zero? && write && write.location.end_offset <= node.location.start_offset
        node = write.value
      end
      throw :unknown unless @rbs && Prism::CallNode === node &&
        !node.safe_navigation? && !node.attribute_write? && !node.block &&
        !%i[method_missing send public_send __send__ eval initialize].include?(node.name)
      checks = (@intermediate_checks ||= {})
      offset = [node.location.start_offset,node.location.end_offset]
      checks[offset] = :receiver
      if Prism::CallNode === node.receiver
        loc = node.receiver.location
        (@inner_spans ||= {})[offset] = [loc.start_offset,loc.end_offset]
      end
      (@receiver_inputs ||= {})[offset] = node.receiver&.type || :implicit
      types = if !node.receiver || Prism::SelfNode === node.receiver
                throw :unknown unless @key && @modules.dig(@key.first.delete_prefix("::"),"class")
                Set[@key[1] ? "singleton(#{@key.first})" : @key.first]
              else
                receiver_values(node.receiver)
              end
      throw :unknown if types.empty?
      types = (types - ["bool"]) | ["true","false"] if types.include?("bool")
      args,keys = contract_arguments(node)
      throw :unknown unless args
      actual = args.map { |arg| LITERALS[arg.type] }
      result = Set.new
      types.each do |type|
        checks[offset] = :lookup
        name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
        name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(name,name)
        owner,eigen,info = lookup(name,type.start_with?("singleton("),node.name.to_s)
        if Array === info && info.first.to_s.start_with?("/runbox/app/")
          checks[offset] = :app
          result.merge(app_receiver_exits(type,node))
          @needs.merge(%i[body_identity ordinary_control exit_coverage])
          next
        end
        answer = if info == 0
                   checks[offset] = :core
                   @rbs.resolve(owner,eigen,node.name.to_s,args.size,actual,receiver: type,keywords: keys,intermediate: :dispatch)
                 elsif Array === info && info[2] == node.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
                   checks[offset] = :gem
                   @rbs.gem_contract(info.first,owner,eigen,info[2],actual: actual,receiver: type,keywords: keys,intermediate: :dispatch)
                 end
        if answer == :no_signature_files
          checks[offset] = :gem_body
          exits = gem_container(info,node,type)
          throw :unknown unless exits
          @needs.merge(%i[body_identity ordinary_control exit_coverage])
          result.merge(exits)
          next
        end
        throw :unknown unless Array === answer
        @needs << :rbs

        result.merge(answer.first)
        @signatures |= answer.last
      end
      throw :unknown if result.empty?
      checks[offset] = :resolved
      @needs << :fixed_definitions
      result
    end
  end
end
