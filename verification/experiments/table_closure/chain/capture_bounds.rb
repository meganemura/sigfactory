# frozen_string_literal: true

require_relative "local_sources"

module Chain
  # When control flow loses a binding, bound every store to its lexical
  # cell. No execution order or eventual callback invocation is assumed.
  class CaptureBounds < LocalSources
    def required_evidence = :capture_bound

    def cells(body)
      @cells ||= {}.compare_by_identity
      @cells[body] ||= begin
        table = Hash.new { |h,k| h[k] = [] }
        walk = lambda do |n,blocks|
          if n.type.to_s.match?(/local_variable_.*(write|target|read)/) && n.respond_to?(:depth) && n.depth==blocks.size
            table[n.name] << [n,blocks]
          end
          n.compact_child_nodes.each do |child|
            walk.call(child,Prism::BlockNode===child ? blocks+[n] : blocks)
          end
        end
        walk.call(body,[])
        table
      end
    end

    def immediate?(calls,ctx)
      calls.one? && Prism::CallNode===calls.first && begin
        call = calls.first
        owner = ctx[1]
        info = lookup(owner,ctx[2],call.name.to_s)
        !call.arguments && (!call.receiver || Prism::SelfNode===call.receiver) &&
          %i[tap then yield_self].include?(call.name) && info &&
          info.take(2)==["Kernel",false] && Array===info.last &&
          info.last.first=="<internal:kernel>" && info.last.last==(call.name==:tap ? "tap" : "then")
      end
    end

    def local(node,ctx)
      body = ctx.last
      entries = cells(body)[node.name]
      throw :stop,:shadow unless entries.any? { |n,_| n.equal?(node) }
      stores = entries.reject { |n,_| Prism::LocalVariableReadNode===n }
      captured = stores.select { |_,blocks| !blocks.empty? }
      events[@current] << (captured.any? ? :captured_store : :read_only_capture) if entries.any? { |_,b| b.any? }
      throw :stop,:escaping_write unless captured.all? { |_,b| immediate?(b,ctx) }
      @needs << :capture_bound
      flow = @flows[body] ||= OrderedSlice.analyze(body)
      return super if captured.empty? && flow&.values&.fetch(node,nil)&.then { |s| !s.include?(:unknown) }
      events[@current] << :all_writes
      @needs << :all_local_writes
      @visiting ||= Set.new
      key = [body.object_id,node.name]
      throw :stop,:recursive_local unless @visiting.add?(key)
      begin
        params = body.parameters&.compact_child_nodes || []
        args = params.select { |p| p.respond_to?(:name) && p.name==node.name }
        throw :stop,:parameter_shape if params.any? { |p| Prism::MultiTargetNode===p } || args.size>1
        unless args.empty?
          throw :stop,:aggregate unless %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node].include?(args.first.type)
        end
        first = body.body.body.first if Prism::StatementsNode===body.body
        initialized = Prism::LocalVariableWriteNode===first && first.name==node.name &&
          LITERALS.key?(first.value.type) && node.location.start_offset>=first.location.end_offset
        terms = args.empty? ? (initialized ? [] : ["nil"]) : incoming(node.name,ctx).dup

        throw :stop,:no_origin if args.empty? && stores.empty?
        stores.each do |write,blocks|
          throw :stop,:complex_store unless Prism::LocalVariableWriteNode===write
          rhs = write.value
          if blocks.any?
            throw :stop,:callback_rhs unless LITERALS.key?(rhs.type)
            @needs << :fixed_definitions
            terms << LITERALS.fetch(rhs.type)
          else
            if Prism::CallNode===rhs && (!rhs.receiver || Prism::SelfNode===rhs.receiver) &&
                !rhs.block && !rhs.attribute_write? && !rhs.safe_navigation? &&
                !Requirements::REFLECTION.include?(rhs.name) &&
                !%i[method_missing send public_send __send__ initialize new].include?(rhs.name)
              events[@current] << :local_provider
              terms.concat(residual(rhs,ctx))
            else
              throw :stop,:unsupported_rhs unless LITERALS.key?(rhs.type) || Prism::LocalVariableReadNode===rhs
              terms.concat(value(rhs,ctx))
            end

          end
        end
        terms.uniq
      ensure
        @visiting.delete(key)
      end
    end
  end
end
