# frozen_string_literal: true

require_relative "product_reverse"
require_relative "product_gem_bodies"

module Chain
  class FixedContracts
    def all_returns(types,implicit)
      return if types.empty?
      values = Set.new
      add = lambda do |type|
        case type
        when RBS::Types::Union then type.types.each { |arm| add.call(arm) }
        when RBS::Types::Optional
          values << "nil"
          add.call(type.type)
        else
          throw :unsupported unless Graph.exact?(type.to_s)
          values << type.to_s
        end
      end
      catch(:unsupported) do
        types.each do |sig|
          return unless RBS::Types::Function===sig.type && !sig.to_s.match?(/\buntyped\b/)
          add.call(sig.type.return_type)
          values << "nil" if implicit.include?(sig)
        end
        values
      end
    end

    def universal_contract(owner,side,message)
      name = RBS::TypeName.parse("::#{owner}")
      return unless @env.class_decls.key?(name)
      definition = side ? @builder.build_singleton(name) : @builder.build_instance(name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in==name
      types = method.method_types
      return if @signature_dir && !types.all? { |t| t.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      result = all_returns(types,implicit_nil(method))
      [result,types.map { |t| [owner,side,message,t.to_s] }] if result
    rescue RBS::BaseError
      nil
    end
  end

  class ShapeIndependent < ProductReverse
    include LexicalDeclarations
    attr_reader :events

    def candidates(model,paths)
      super
      @events = {}
      model.targets.filter_map do |id|
        next if model.missing.include?(id) || !model.requirements[id].empty?
        next unless %i[complex_call external_call].include?(model.graph.rows.fetch(id,[]).filter_map(&:stop).first)
        events[id] = []
        [id,:direct]
      end.to_h
    end

    def reverse(call,key,id)
      @current = id
      return unless Prism::CallNode===call && defs.fetch(key,[]).one? &&
        ResponseRoute.nodes(defs[key].first).include?(call)
      if call.block && (!call.block.is_a?(Prism::BlockNode) ||
          ResponseRoute.nodes(call.block).any? { |n| %i[break_node return_node redo_node retry_node].include?(n.type) })
        events[id] << :escape
        return
      end
      result = super
      return unless result
      @needs.delete(:rbs) if @signatures.empty?
      result
    end

    def result_for(entry,call,type)
      owner,side,info = entry
      name = call.name.to_s
      events[@current] << :checked
      result = if info==0
                 @rbs.universal_contract(owner,side,name)
               elsif Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/")
                 @rbs.gem_contract(info.first,owner,side,name) { |pins| pins.universal_contract(owner,side,name) }
               end
      if Array===result && !result.first.empty?
        events[@current] << :all_signatures
        @needs << :shape_independent
        return [:rbs,*result]
      end
      return unless Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/")
      pair = @rbs.pinned_source(info.first)
      return unless Array===pair
      @bodies ||= {}
      bodies = @bodies[pair.last] ||= begin
        tree = Prism.parse_file(pair.last)
        tree.success? ? declarations(tree.value) : []
      end
      hits = bodies.select { |key,d| key==["::#{owner}",side,name] && d.location.start_line==info[1] }
      return unless hits.one?
      flow = ExitSlice.analyze(hits.first.last)
      return unless flow && !flow.returns.empty?
      values = flow.returns.map { |n| n==:nil ? "nil" : (LITERALS[n.type] if Prism::Node===n) }
      return unless values.all?
      events[@current] << :literal_body
      @needs.merge(%i[shape_independent pinned_gem_body exit_coverage])
      [:rbs,values.to_set,[]]
    end
  end
end
