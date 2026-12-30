# frozen_string_literal: true

require_relative "active_bodies"

module Chain
  class RecordReads < ActiveBodies::Returns
    def required_evidence = :record_read

    def key_of(key)
      throw :stop,:dynamic_key unless Prism::SymbolNode===key || Prism::StringNode===key
      [key.type,key.unescaped]
    end

    def fields(hash)
      throw :stop,:not_record unless Prism::HashNode===hash || Prism::KeywordHashNode===hash
      hash.elements.each_with_object({}) do |pair,out|
        if Prism::AssocSplatNode===pair
          out.merge!(fields(pair.value))
        else
          throw :stop,:unknown_pair unless Prism::AssocNode===pair
          out[key_of(pair.key)] = pair.value
        end
      end
    end

    def origin_record(node,ctx)
      recv = node.receiver
      return [fields(recv),false] if Prism::HashNode===recv
      throw :stop,:receiver unless Prism::LocalVariableReadNode===recv && recv.depth.zero?
      body = ctx.last
      throw :stop,:control unless Prism::StatementsNode===body.body
      seq = body.body.body
      if seq.size==2 && seq.last.equal?(node) && Prism::LocalVariableWriteNode===seq.first && seq.first.name==recv.name
        throw :stop,:alias if ResponseRoute.nodes(body).any? { |n| Prism::BlockNode===n || Prism::LambdaNode===n }
        events[@current] << :fresh_local
        return [fields(seq.first.value),false]
      end
      throw :stop,:mutation unless seq==[node] && @frame
      params = body.parameters
      throw :stop,:defaults unless params && params.optionals.empty? && params.keywords.all? { |p| Prism::RequiredKeywordParameterNode===p }
      call = @frame.node
      mapping = Binding.match(params.copy(block:nil),call,expand_rest:true,positional_hash:true)
      throw :stop,mapping if Symbol===mapping
      if params.keyword_rest&.respond_to?(:name) && params.keyword_rest.name==recv.name
        hash = call.arguments&.arguments&.last
        throw :stop,:no_keywords unless Prism::KeywordHashNode===hash
        remaining = fields(hash)
        params.keywords.each { |p| remaining.delete([:symbol_node,p.name.to_s]) }
        events[@current] << :rest
        return [remaining,true]
      end
      events[@current] << :parameter
      [fields(mapping.dig(recv.name,1)),true]
    end

    def incoming(name,ctx)
      if @frame && ctx.last.parameters&.keywords&.any? { |p| p.name==name }
        events[@current] << :keyword_read
        result = super
        @needs << :record_read
        return result
      end
      super
    end

    def send_result(node,ctx)
      return super unless node.receiver && %i[[] fetch dig].include?(node.name)
      events[@current] << :read
      args = node.arguments&.arguments || []
      throw :stop,:shape if node.block || node.safe_navigation? || args.empty?
      throw :stop,:arity unless node.name==:dig || args.one? || (node.name==:fetch && args.size==2)
      fallback = args.last if node.name==:fetch && args.size==2
      if fallback
        throw :stop,:fallback if %i[splat_node keyword_hash_node forwarding_arguments_node].include?(fallback.type)
        throw :stop,:mutation if !LITERALS.key?(fallback.type) && !(Prism::HashNode===node.receiver)
      end
      keys = (fallback ? args.take(1) : args).map { |k| key_of(k) }
      entries,outer = origin_record(node,ctx)
      msg = node.name.to_s
      throw :stop,:override unless lookup("Hash",false,msg)==["Hash",false,0]
      @needs.merge(%i[record_read fixed_definitions])
      keys.each_with_index do |key,i|
        expr = entries[key]
        unless expr
          return value(fallback,ctx) if fallback
          throw :stop,:missing if node.name==:fetch
          throw :stop,:default unless lookup("Hash",false,"default")==["Hash",false,0]
          return ["nil"]
        end
        expr = expr.value if Prism::ImplicitNode===expr
        if i==keys.size-1
          events[@current] << :projected
          return value(expr,ctx) unless outer
          prior = @frame
          begin
            @frame = prior.parent
            return value(expr,prior.context)
          ensure
            @frame = prior
          end
        end
        return ["nil"] if Prism::NilNode===expr
        entries = fields(expr)
      end
    end
  end
end
