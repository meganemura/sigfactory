# frozen_string_literal: true

require_relative "intermediate_calls"

module Chain
  class DeferredActuals < IntermediateCalls
    Slot = Data.define(:source)
    attr_reader :deferred, :installed

    def actual_values(expr)
      needs,signatures = @needs.dup,@signatures.dup
      values = catch(:unknown) { super }
      return values if values
      @needs,@signatures = needs,signatures
      while Prism::LocalVariableReadNode === expr
        throw :unknown unless expr.depth.zero?
        write = @locals[expr.name]
        unless write
          throw :unknown if @written.include?(expr.name)
          ds = defs.fetch(@key,[])
          throw :unknown unless ds.one? && ds.first.parameters&.compact_child_nodes&.any? do |p|
            %i[required_parameter_node optional_parameter_node required_keyword_parameter_node
              optional_keyword_parameter_node].include?(p.type) && p.name == expr.name
          end
          return Set[Slot.new(parameter_id(@key,expr.name))]
        end
        throw :unknown unless write.location.end_offset <= expr.location.start_offset
        expr = write.value
      end
      throw :unknown unless Prism::CallNode === expr && @contexts.key?(expr) &&
        !expr.block && !expr.safe_navigation? && !expr.attribute_write? &&
        !%i[method_missing send public_send __send__ eval initialize].include?(expr.name)
      dest, = expr.receiver ? context_target(expr,@locations) : resolve(expr,@key,@locations)
      throw :unknown unless dest
      Set[Slot.new(method_id(dest))]
    end

    # Keep slots out of the concrete fixed point. Only a complete batch
    # with the same source at every matching call may become a pass edge.
    def receiver_only_argument?(id,values)
      return super unless values.any? { |v| Slot === v }
      if values.one? && values.first.source != id
        @deferred[id] = [values.first.source,@needs.to_a,@signatures.dup]
      end
      true
    end

    def argument_batch(...)
      @deferred = {}
      super
    end

    def apply(...)
      graph,*rest = super
      @installed = Set.new
      @deferred.each do |id,(source,needs,sigs)|
        edges = graph.rows.fetch(id,[])
        next unless graph.rows.key?(source) && !facts.key?(id) && revisit_parameter?(edges)
        next unless edges.any?(&:stop) && edges.all? do |e|
          e.kind == :pass && !e.message && (!e.source || e.source == source) && !e.requires.include?(:free_result)
        end
        graph.rows[id] = [Edge.new(:pass,source,nil,nil,needs | edges.flat_map(&:requires),nil)]
        contracts[id] = sigs unless sigs.empty?
        @installed << id
      end
      [graph,*rest]
    end
  end
end
