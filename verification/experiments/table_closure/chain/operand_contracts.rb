# frozen_string_literal: true

require_relative "generated_values"

module Chain
  class OperandContracts < GeneratedReceivers
    def exact?(m,args,kw)
      f = m.type
      return false unless RBS::Types::Function===f && m.type_params.empty? && f.trailing_positionals.empty?
      formals = f.required_positionals + f.optional_positionals
      formals.take(args.size).map { |p| p.type.to_s }==args &&
        kw.all? { |k,t| (f.required_keywords[k] || f.optional_keywords[k])&.type&.to_s==t } &&
        ProductBaseline.category([:typed,m.to_s])==:product
    end

    def match(entry,msg,args,kw,host)
      owner,side,info = entry
      key = [owner,side,msg]
      if info==0
        result = @rbs.resolve(*key,args.size,args,keywords:kw.keys,receiver:host)
      elsif Array===info && info[2]==msg && info.first.to_s.start_with?("/runbox/gems/")
        return unless Array===@rbs.pinned_source(info.first)
        types = contracts[key]
        if types && !types.empty?
          selected = @rbs.select(types,args.size,args,keywords:kw.keys)
          if selected
            values,used = selected
            return unless used.all? { |s| exact?(RBS::Parser.parse_method_type(s),args,kw) }
            token = "generated:"+JSON.generate([key,used])
            premises[token] = values.to_a.sort.join(" | ")
            return [values,used.map { |s| [*key,s] },token]
          end
        end
        result = @rbs.gem_contract(info.first,*key,actual:args,keywords:kw.keys,receiver:host)
      end
      return unless Array===result
      values,used = result
      return unless used.all? { |s| exact?(RBS::Parser.parse_method_type(s.last),args,kw) }
      [values,used,nil]
    rescue RBS::ParsingError
      nil
    end

    module Transfer
      def screened?(id)
        @model.graph.rows.fetch(id,[]).any? { |e| %i[complex_call external_call call_result].include?(e.stop) }
      end

      def choices(expr)
        expr = expr.value if Prism::ImplicitNode===expr
        terms = value(expr,@caller)
        types = terms.flat_map do |term|
          next [term] unless OpaqueResults::Slot===term
          seed = @model.seeds[term.id]
          throw :stop,:opaque_argument unless seed
          @sources << term.id
          ProductHoldout.normalize([seed]).to_a
        end.uniq
        throw :stop,:unknown_argument unless !types.empty? && types.all? { |s| Graph.exact?(s) }
        types
      rescue RBS::ParsingError
        throw :stop,:unknown_argument
      end

      def invoke(host,eigen,node,depth)
        return super unless node.arguments && !node.block && !node.safe_navigation? && !node.attribute_write?
        return super if @demand && !@demand.equal?(node)
        return super if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
        entry = lookup(host,eigen,node.name.to_s)
        return super unless entry && (entry.last==0 || (Array===entry.last && entry.last.first.to_s.start_with?("/runbox/gems/")))
        args,kw = registry.contract_arguments(node)
        return super unless args
        pairs = kw.empty? ? [] : node.arguments.arguments.last.elements
        terms = args + pairs.map(&:value)
        return super if terms.all? { |a| NominalSeeds::LITERALS.key?(a.type) }
        events[@current] << :nonliteral
        saved = @demand
        begin
          @demand = nil
          columns = terms.map { |expr| choices(expr) }
        ensure
          @demand = saved
        end
        events[@current] << :complete_arguments
        throw :stop,:width if columns.map(&:size).reduce(1,:*)>128
        rows = columns.first.product(*columns.drop(1)).map do |tuple|
          registry.match(entry,node.name.to_s,tuple.take(args.size),kw.zip(tuple.drop(args.size)).to_h,eigen ? nil : "::#{host}")
        end
        throw :stop,:unmatched if rows.any?(&:nil?)
        events[@current] << :matched
        @needs.merge(%i[fixed_definitions rbs operand_contract])
        rows.flat_map do |values,sigs,token|
          throw :stop,:result if values.empty? || !values.all? { |v| Graph.exact?(v) }
          @used.merge(sigs)
          if token
            @sources << token
            @needs.merge(GeneratedReceivers::NEEDS)
          end
          values.to_a
        end.uniq
      end
    end

    class Returns < GeneratedReceivers::Returns
      include Transfer
      def required_evidence = :operand_contract
    end

    class Fields < WriterPackets
      include GeneratedReceivers::Intermediate
      include Transfer
      def collect(id)
        throw :stop,:outside unless screened?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:operand_contract)
        result
      end
    end
  end
end
