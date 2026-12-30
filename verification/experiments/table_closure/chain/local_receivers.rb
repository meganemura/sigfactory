# frozen_string_literal: true

require_relative "feedback_results"

module Chain
  class LocalReceivers < FeedbackResults
    attr_reader :sites,:prior
    Bound = Data.define(:types,:sources,:needs,:used)

    def self.candidate?(n)
      Prism::CallNode===n && Prism::LocalVariableReadNode===n.receiver
    end

    def required_evidence = :local_receiver

    # A direct statement dominates a later sibling on normal entry.
    # Never infer dominance just from byte offsets across branches.
    def stable_assignment(read,body,parts)
      return unless read.depth.zero? && Prism::StatementsNode===body.body
      return if parts.grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).include?(read) }
      writes = parts.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==read.name }
      return unless writes.one? && Prism::LocalVariableWriteNode===writes.first
      list = body.body.body
      position = list.index(writes.first)
      return unless position && list.drop(position+1).any? { |s| ResponseRoute.nodes(s).include?(read) }
      value = writes.first.value
      return if ResponseRoute.nodes(value).any? { |n| Prism::LocalVariableReadNode===n && n.name==read.name }
      events[@current] << :dominating_store
      [value]
    end

    def eligible?(id)
      super
      @sites ||= {}
      @cache = {}.compare_by_identity
      hits = @targets.fetch(id,[])
      return false unless hits.one?
      key,body,path = hits.first
      parts = ResponseRoute.nodes(body)
      calls = parts.select { |n| self.class.candidate?(n) }
      return false if calls.empty?
      owner = key.first.delete_prefix("::")
      hosts = @hosts.fetch(owner,[]).dup
      hosts << owner if key[1]
      expected = [owner,key[1],[path,body.location.start_line,key.last]]
      @prior ||= {}
      @prior[id] = []
      pending = {}.compare_by_identity
      @sites[id] = calls.map do |call|
        @steps,@sources,@needs,@used = 0,Set.new,Set.new,Set.new
        prior = catch(:stop) do
          throw :stop,:identity if hosts.empty? || lookup(owner,key[1],key.last)!=expected
          throw :stop,:scope if parts.any? { |n| n!=body && ExitSlice::NEST.include?(n.type) }
          hosts.uniq.flat_map { |host| receiver_terms(call.receiver,[key,host,key[1],0,body]) }.uniq
        end
        @prior[id] << prior
        status = catch(:stop) do
          throw :stop,:definition unless lookup(owner,key[1],key.last)==expected
          throw :stop,:host if hosts.empty?
          throw :stop,:nested if parts.any? { |n| n!=body && ExitSlice::NEST.include?(n.type) }
          throw :stop,:dynamic if parts.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
          resolve_read(call.receiver,body,key,hosts.uniq,parts)
        end
        pending[call.receiver] = status
        [call.location.start_offset,Bound===status ? status.types : status]
      end
      @cache = pending
      true
    end

    # Only the original method frame may use the independent scan.
    # Do not leak speculative sources into another call or a sibling arm.
    def receiver_terms(node,ctx)
      bound = @cache[node]
      return super unless Bound===bound && ctx[3].zero? && !@frame
      @sources.merge(bound.sources)
      @needs.merge(bound.needs) << :local_receiver
      @used.merge(bound.used)
      events[@current] << :consumed
      bound.types
    end

    def resolve_read(read,body,key,hosts,parts)
      @steps,@sources,@needs,@used = 0,Set.new,Set[:binding_identity,:host_coverage,:fixed_definitions],Set.new
      flow = @flows.fetch(body) { @flows[body] = ExitSlice.analyze(body) }
      origins = flow&.values&.fetch(read,nil)
      origins ||= stable_parameter(read,body,parts)
      origins ||= stable_assignment(read,body,parts)
      throw :stop,:flow unless origins && !origins.empty?
      types = hosts.flat_map do |host|
        ctx = [key,host,key[1],0,body]
        origins.flat_map do |origin|
          case origin
          when ExitSlice::Param
            id = parameter_id(key,origin.name)
            if @receivers.key?(id)
              reuse(id)
            else
              type = @model.seeds[id]
              throw :stop,:unknown_input unless type
              @sources << id
              heads(type)
            end
          when :nil then ["nil"]
          when :unknown then throw :stop,:unknown_write
          else
            throw :stop,:cycle if origin.equal?(read)
            # Evaluate the producing expression as the receiver demand,
            # so its own result contract is selected at the right call.
            receiver_terms(origin,ctx)
          end
        end
      end.uniq
      throw :stop,:empty if types.empty?
      types.each do |type|
        names = {"nil"=>["NilClass"],"true"=>["TrueClass"],"false"=>["FalseClass"],
                 "bool"=>%w[TrueClass FalseClass]}.fetch(type,[type.delete_prefix("::")])
        throw :stop,:unknown_host unless names.all? { |n| !@hosts.fetch(n,[]).empty? }
      end
      Bound.new(types,@sources,@needs,@used)
    end

    def stable_parameter(read,body,parts)
      return unless read.depth.zero? && body.parameters
      return if parts.grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).include?(read) }
      return if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==read.name }
      args = body.parameters.compact_child_nodes.select do |p|
        %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node].include?(p.type) && p.name==read.name
      end
      [ExitSlice::Param.new(read.name)] if args.one?
    end
  end
end
