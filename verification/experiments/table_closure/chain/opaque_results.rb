# frozen_string_literal: true

require_relative "normal_results"

module Chain
  # A complete slot bound can be copied without inspecting the class
  # of its values. Keep it symbolic through joins, never through lookup.
  class OpaqueResults < NormalResults
    Slot = Data.define(:id)
    attr_reader :reasons

    def apply(model)
      @reasons = {}
      super
    end

    def eligible?(id)
      @current = id
      @first = nil
      @screening = true
      catch(:stop) { proof(id) }
      @screening = false
      direct = @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:call_result }
      @reasons[id] = [direct,@first]
      direct || %i[product untyped].include?(@first)
    end

    def opaque_source?(id)
      !@screening && id!=@current && !@model.missing.include?(id) &&
        !Graph.exact?(@model.seeds[id]) && (@model.seeds.key?(id) || @model.targets.include?(id))
    end

    def product(id)
      if @screening && !Graph.exact?(@model.seeds[id])
        @first ||= @model.status[id] || :outside
      end
      return [Slot.new(id)] if opaque_source?(id)
      super
    end

    def complete?(term) = Slot===term || super

    def value(node,ctx)
      if !@screening && (Prism::InstanceVariableWriteNode===node || Prism::InstanceVariableOrWriteNode===node)
        key,_,eigen,_,body = ctx
        id = field(key,node.name)
        # On normal completion either the previous truthy field escaped
        # or the result was stored. Require the same physical field.
        if !eigen && @targets[method_id(key)]&.any? { |_,d,_| d.equal?(body) } &&
            @hosts[key.first.delete_prefix("::")]==[key.first.delete_prefix("::")] &&
            @modules.dig(key.first.delete_prefix("::"),"class") &&
            (opaque_source?(id) || @model.seeds.key?(id))
          @needs.merge(%i[field_identity all_stores])
          return product(id)
        end
      end
      super
    end

    def proof(id)
      result = super
      unless @screening
        @needs.delete(:independent_exit)
        @needs << :opaque_exit
      end
      result
    end

    def link(graph,id,term)
      if Slot===term
        graph.add(id,:opaque_exit,source:term.id,requires:@needs.to_a)
      else
        graph.add(id,:opaque_exit,literal:term,requires:@needs.to_a)
      end
    end
  end
end
