# frozen_string_literal: true

require_relative "omission_packets"
require_relative "ordered_slice"

module Chain
  class CapturedEntries < OmissionPackets
    def skip_entry?(id) = !cohort.include?(id)

    def prepare_actuals(extra)
      super
      @consumers = Hash.new { |h,k| h[k]=[] }
      @captured = {}.compare_by_identity
      defs.each do |scope,rows|
        next unless rows.size==1
        body = rows.first
        nodes = ResponseRoute.nodes(body)
        next if nodes.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) && !%i[method public_method].include?(n.name) }
        writes = nodes.grep(Prism::LocalVariableWriteNode)
        nodes.grep(Prism::CallNode).each do |origin|
          next unless %i[method public_method].include?(origin.name) && !origin.receiver && !origin.block &&
            @contexts[origin]==scope && !@in_block.include?(origin)
          next unless origin.arguments&.arguments&.size==1 && Prism::SymbolNode===origin.arguments.arguments.first
          calls = nodes.grep(Prism::CallNode)
          calls.each do |call|
            next unless @contexts[call]==scope && !@in_block.include?(call) && !call.safe_navigation?
            target = Prism::BlockArgumentNode===call.block ? call.block.expression : call.receiver
            if Prism::LocalVariableReadNode===target
              next unless writes.any? { |w| w.name==target.name && w.value.equal?(origin) }
              flow = @flows_for_handles ||= {}.compare_by_identity
              state = flow[body] ||= OrderedSlice.analyze(body)
              next unless state&.values&.fetch(target,nil)==Set[origin]
            else
              next unless target.equal?(origin)
            end
            @consumers[origin] << call
          end
          writes.select { |w| w.value.equal?(origin) }.each do |write|
            uses = nodes.grep(Prism::LocalVariableReadNode).select { |n| n.name==write.name }
            @consumers[origin].clear unless uses.all? do |read|
              @consumers[origin].any? { |c| c.receiver.equal?(read) || (Prism::BlockArgumentNode===c.block && c.block.expression.equal?(read)) }
            end
          end
        end
      end
    end

    def job_path(key,call)
      @trace << :job_entry
      return :job_scope unless key.last=="perform" && !key[1]
      host = key.first.delete_prefix("::")
      return :job_scope unless @modules.dig(host,"objects")&.include?("ActiveJob::Base")
      scope = @contexts[call]
      return :job_constant unless scope && seed(call.receiver,scope,receiver:true)=="singleton(#{key.first})"
      line = defs.fetch(key).first.location.start_line
      _,file,start = @locations.find { |limit,*| limit>=line }
      return :job_body unless file && lookup(host,false,"perform")==[host,false,["/runbox/app#{file}",line-start,"perform"]]
      @trace << :job_body
      later = call.name==:perform_later
      owner = later ? "ActiveJob::Enqueuing::ClassMethods" : "ActiveJob::Execution::ClassMethods"
      [[true,call.name.to_s,owner],[false,"_perform_job","ActiveJob::Execution"]].each do |side,name,expected|
        mod,eigen,info = lookup(host,side,name)
        return :job_dispatch unless mod==expected && !eigen && Array===info && info[2]==name
        pin = @rbs.pinned_source(info.first)
        return :job_pin unless Array===pin && pin.last.end_with?("/active_job/#{later && side ? 'enqueuing' : 'execution'}.rb")
        tree = Prism.parse_file(pin.last)
        return :job_pin unless tree.success?
        bodies = ResponseRoute.nodes(tree.value).grep(Prism::DefNode).select { |n| n.location.start_line==info[1] && n.name.to_s==name }
        return :job_pin unless bodies.size==1
        sends = ResponseRoute.nodes(bodies.first).grep(Prism::CallNode)
        return :job_dispatch unless sends.any? do |n|
          side ? n.name==:job_or_instantiate : n.name==:perform && !n.receiver && n.arguments&.slice=="*arguments"
        end
      end
      @trace << :job_endpoints
      # Endpoint identity proves neither preservation by the queue nor
      # absence of argument replacement by callbacks on a synchronous run.
      later ? :serialized_input : :job_callbacks
    end

    def possible_calls(key,params)
      super.flat_map do |kind,origin|
        if kind==:job
          @trace << job_path(key,origin)
          next [[kind,origin]]
        end
        original = [[kind,origin]]
        next original unless kind==:forward && !@consumers[origin].empty?
        @trace << :captured
        scope = @contexts[origin]
        next original if !scope || scope[1]
        hosts = @descendants[scope.first.delete_prefix("::")]
        next original unless hosts.any? && hosts.all? { |h| lookup(h,false,origin.name.to_s)==["Kernel",false,0] }
        direct = @consumers[origin].flat_map do |call|
          operands = if !call.block && call.name==:call && lookup("Method",false,"call")==["Method",false,0]
                       [call.arguments]
                     elsif Prism::BlockArgumentNode===call.block && Prism::ArrayNode===call.receiver &&
                         !call.arguments && %i[each map].include?(call.name) &&
                         lookup("Array",false,call.name.to_s)==["Array",false,0] &&
                         lookup("Method",false,"to_proc")==["Method",false,0]
                       elements = call.receiver.elements
                       next [] unless elements.all? { |e| LITERALS.key?(e.type) }
                       elements.map { |e| origin.arguments.copy(arguments:[e]) }
                     else
                       next []
                     end
          operands.map do |args|
            site = call.copy(name:key.last.to_sym,receiver:nil,block:nil,arguments:args)
            @contexts[site] = scope
            @captured[site] = call
            [:name,site]
          end
        end
        next original if direct.empty? || @consumers[origin].any? { |c| !@captured.value?(c) }
        @trace << :invoked
        @evidence << :captured_method
        direct
      end
    end

    def route(call,key,edges)
      if (outer = @captured[call])
        token = [method_id(@contexts.fetch(call)),"handle",outer.location.start_offset]
        edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
      end
      super
    end

    def collect(id)
      result = super
      throw :blocked,:unused unless @evidence.include?(:captured_method)
      result
    end
  end
end
