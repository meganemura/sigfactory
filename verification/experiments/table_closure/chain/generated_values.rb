# frozen_string_literal: true

require_relative "generated_receivers"

module Chain
  class GeneratedValues < GeneratedReceivers
    def closed?(type)
      case type
      when RBS::Types::Union then type.types.all? { |arm| closed?(arm) }
      when RBS::Types::Optional then closed?(type.type)
      when RBS::Types::ClassInstance
        name = type.name.to_s
        arity = {"::Array"=>1,"::Hash"=>2,"::Set"=>1}[name]
        return false unless name.start_with?("::")
        return type.args.size==arity && type.args.all? { |a| closed?(a) } if arity
        type.args.empty? && Graph.exact?(name)
      else Graph.exact?(type.to_s)
      end
    end

    def result(entry,node,log)
      return unless entry && !node.block && !node.attribute_write? &&
        !Requirements::REFLECTION.include?(node.name) && node.name!=:method_missing
      owner,side,info = entry
      key = [owner,side,node.name.to_s]
      log << :result_lookup
      types = contracts[key]
      return unless types && !types.empty?
      log << :result_declared
      return unless Array===info && info[2]==key.last && info.first.to_s.start_with?("/runbox/gems/")
      return unless Array===@rbs.pinned_source(info.first)
      log << :result_pinned
      args,kw = contract_arguments(node)
      return unless args
      actual = args.map { |a| LITERALS[a.type] }
      return if actual.include?(nil)
      keywords = {}
      unless kw.empty?
        pairs = node.arguments&.arguments&.last
        return unless Prism::KeywordHashNode===pairs
        pairs.elements.each do |pair|
          return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          keywords[pair.key.unescaped.to_sym] = LITERALS[pair.value.type]
        end
        return unless keywords.keys==kw && !keywords.value?(nil)
      end
      matches = @rbs.select(types,args.size,actual,keywords:kw,intermediate: :signatures)
      return unless matches && matches.all? do |m|
        f = m.type
        provided = f.required_positionals + f.optional_positionals
        m.type_params.empty? && f.trailing_positionals.empty? &&
          provided.take(actual.size).map { |p| p.type.to_s }==actual &&
          keywords.all? { |k,t| (f.required_keywords[k] || f.optional_keywords[k])&.type&.to_s==t } &&
          ProductBaseline.category([:typed,m.to_s])==:product && closed?(f.return_type)
      end
      used = matches.map(&:to_s)
      token = "generated:" + JSON.generate([key,used])
      premises[token] = matches.map { |m| m.type.return_type.to_s }.uniq.join(" | ")
      log << :full_result
      [token,used.map { |sig| [*key,sig] }]
    rescue RBS::ParsingError
      nil
    end

    module Transfer
      def screened?(id)
        @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:call_result }
      end

      def invoke(host,eigen,node,depth)
        return super if @demand || node.safe_navigation?
        result = registry.result(lookup(host,eigen,node.name.to_s),node,events.fetch(@current))
        return super unless result
        token,sigs = result
        throw :stop,:premise_conflict if @model.seeds.key?(token) && @model.seeds[token]!=registry.premises[token]
        @needs.merge(GeneratedReceivers::NEEDS) << :generated_value
        @used.merge(sigs)
        [OpaqueResults::Slot.new(token)]
      end

      def verified_value!(terms)
        throw :stop,:unused unless terms.any? { |t| OpaqueResults::Slot===t && registry.premises.key?(t.id) }
        terms
      end
    end

    class Returns < GeneratedReceivers::Returns
      include Transfer
      def required_evidence = :generated_value
      def proof(id) = verified_value!(super)
    end

    class Fields < GeneratedReceivers::Fields
      include Transfer
      def collect(id) = verified_value!(super)
    end
  end
end
