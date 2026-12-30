# frozen_string_literal: true

require_relative "inherited_calls"

module Chain
  class YieldingContexts < InheritedCalls
    attr_reader :yield_contexts

    def argument_batch(graph,tree,rbs)
      @yield_pins = rbs
      super
    end

    def direct_yield?(d)
      return false if d.parameters&.block
      nodes = ResponseRoute.nodes(d)
      return false unless nodes.any? { |n| Prism::YieldNode === n }
      nodes.none? do |n|
        (n != d && %i[def_node class_node module_node singleton_class_node lambda_node block_node
          forwarding_parameter_node forwarding_arguments_node super_node forwarding_super_node
          block_argument_node].include?(n.type)) ||
          (Prism::CallNode === n && %i[binding eval instance_eval class_eval module_eval proc lambda].include?(n.name))
      end
    end

    def yielding_body(call,key)
      return unless Prism::BlockNode === call.block && !call.safe_navigation?
      if !call.receiver || Prism::SelfNode === call.receiver
        name = key.first.delete_prefix("::")
        return unless @modules.dig(name,"class")
        eigen = key[1]
      elsif Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
        type = seed(call.receiver,key,receiver: true)
        return unless type&.start_with?("singleton(::")
        name = type.delete_prefix("singleton(::").delete_suffix(")")
        eigen = true
      else
        return
      end
      owner,singleton,info = lookup(name,eigen,call.name.to_s)
      return unless Array === info && info[2] == call.name.to_s
      path,line,message = info
      if path.start_with?("/runbox/app/")
        ds = defs.fetch(["::#{owner}",singleton,message],[])
        return unless ds.one?
        d = ds.first
        start_line = d.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= start_line }
        return unless file && path == "/runbox/app#{file}" && line == start_line-start
      elsif path.start_with?("/runbox/gems/") && @yield_pins
        pair = @yield_pins.pinned_source(path)
        return unless Array === pair
        index = (@yield_defs ||= {})[path] ||= begin
          parsed = Prism.parse_file(pair.last)
          return unless parsed.success?
          ResponseRoute.nodes(parsed.value).grep(Prism::DefNode).group_by { |n| [n.location.start_line,n.name.to_s] }
        end
        ds = index.fetch([line,message],[])
        return unless ds.one?
        d = ds.first
      end
      d if d && direct_yield?(d) && Hash === nominal_bindings(d.parameters,call.copy(block: nil))
    end

    def index_block_contexts(scope,key)
      super
      @yield_contexts ||= Set.new
      scope.grep(Prism::CallNode).each do |site|
        next unless yielding_body(site,key)
        next unless Prism::StatementsNode === site.block.body
        queue = [site.block.body]
        queue.each do |node|
          next if %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(node.type)
          queue.concat(node.compact_child_nodes)
          next unless Prism::CallNode === node && (!node.receiver || Prism::SelfNode === node.receiver)
          @block_contexts[node] = [key,Set.new,{}]
          @yield_contexts << node.location.start_offset
        end
      end
    end
  end
end
