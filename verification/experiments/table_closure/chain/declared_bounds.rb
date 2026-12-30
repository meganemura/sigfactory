# frozen_string_literal: true

require_relative "provider_results"
require_relative "active_bodies"
require_relative "ordered_slice"

module Chain
  class DeclaredBounds < ProviderResults
    include ActiveBodies
    include OrderedSlice::Reads

    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :declared_bound

    # Index only direct statements in a named namespace. A list splat
    # must refer to the immediately preceding frozen symbol literal.
    def declarations_at(tree,owner="",side=false,out=[])
      case tree
      when Prism::ProgramNode then declarations_at(tree.statements,owner,side,out)
      when Prism::StatementsNode
        previous = nil
        tree.body.each do |part|
          if Prism::CallNode===part && !owner.empty? && !part.receiver && !part.block
            names = declared_names(part,previous)
            out << [owner,side,part.location.start_line,names] if names
          else
            declarations_at(part,owner,side,out)
          end
          previous = part
        end
      when Prism::ClassNode,Prism::ModuleNode
        path = tree.constant_path.slice
        return out if side || !path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        return out if !owner.empty? && path.include?("::") && !path.start_with?("::")
        name = path.start_with?("::") ? path : "#{owner}::#{path}"
        declarations_at(tree.body,name,false,out)
      when Prism::SingletonClassNode
        declarations_at(tree.body,owner,true,out) if !side && Prism::SelfNode===tree.expression
      end
      out
    end

    def declared_names(call,previous)
      return unless %i[delegate attr_reader attr_accessor attr_writer].include?(call.name)
      args = (call.arguments&.arguments || []).dup
      if call.name==:delegate
        opts = args.pop
        return unless Prism::KeywordHashNode===opts && opts.elements.one?
        pair = opts.elements.first
        return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key &&
          pair.key.unescaped=="to" && Prism::SymbolNode===pair.value
      end
      if args.one? && Prism::SplatNode===args.first
        ref = args.first.expression
        return unless Prism::ConstantReadNode===ref && Prism::ConstantWriteNode===previous && ref.name==previous.name
        list = previous.value
        return unless Prism::CallNode===list && list.name==:freeze && !list.arguments &&
          !list.block && !list.safe_navigation? && Prism::ArrayNode===list.receiver
        args = list.receiver.elements
      end
      return unless args.all? { |n| Prism::SymbolNode===n }
      names = args.map(&:unescaped)
      return unless names.uniq.size==names.size
      return names if call.name==:delegate || call.name==:attr_reader
      writers = names.map { |name| "#{name}=" }
      call.name==:attr_writer ? writers : names+writers
    end

    def identity(file,key,line)
      @declaration_index ||= {}
      index = @declaration_index[file] ||= begin
        parsed = Prism.parse_file(file)
        throw :stop,:syntax unless parsed.success?
        [declarations(parsed.value),declarations_at(parsed.value)]
      end
      ordinary,macros = index
      hits = ordinary.select { |k,d| k==key && d.location.start_line==line }
      generated = macros.select { |o,s,l,names| [o,s]==key.take(2) && l==line && names.include?(key.last) }
      return unless hits.size+generated.size==1
      hits.empty? ? :declared_macro : :declared_method
    end

    def contract_only? = @needs.include?(:declared_contract)

    def contract(info,key,host,eigen,node)
      return unless @pins.respond_to?(:gem_contract)
      args = (node.arguments&.arguments || []).dup
      keys = []
      if Prism::KeywordHashNode===args.last
        args.pop.elements.each do |pair|
          return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          keys << pair.key.unescaped.to_sym
        end
      end
      return unless keys.uniq==keys
      return if args.any? { |n| Prism::SplatNode===n || Prism::ForwardingArgumentsNode===n }
      result = @pins.gem_contract(info.first,key.first.delete_prefix("::"),key[1],key.last,
        receiver:eigen ? nil : "::#{host}",actual:Array.new(args.size),keywords:keys,
        intermediate:@demand.equal?(node) ? :dispatch : false)
      unless Array===result
        events[@current] << result if Symbol===result
        return
      end
      types,sigs = result
      return unless types.any? && types.all? { |t| Graph.exact?(t) } && sigs.any?
      @used.merge(sigs)
      @needs.merge(%i[declared_bound declared_contract fixed_definitions rbs])
      types.to_a
    end

    # The declaration identifies a priced implementation, not a type.
    def invoke(host,eigen,node,depth)
      name = node.name.to_s
      owner,side,info = lookup(host,eigen,name)
      return super unless Array===info && info.first.to_s.start_with?("/runbox/gems/") &&
        info[2]==name && !node.attribute_write? && !node.block &&
        !Requirements::REFLECTION.include?(node.name) && !NONLOCAL.include?(node.name) &&
        !%i[method_missing send public_send __send__ new initialize].include?(node.name)
      events[@current] << :declaration_attempt
      pin = @pins.pinned_source(info.first)
      throw :stop,:pin unless Array===pin
      key = ["::#{owner}",side,name]
      kind = identity(pin.last,key,info[1])
      return super if !kind && @demand
      throw :stop,:declaration unless kind
      events[@current] << kind
      types = contract(info,key,host,eigen,node)
      return types if types
      return super if @demand

      token = "external:"+JSON.generate([key,nil])
      throw :stop,:collision if @model.prices.key?(token) && @model.prices[token]!=:external
      @needs.merge([kind,:declared_bound,:fixed_definitions,:external_coverage,:provider_bound])
      [Slot.new(token)]
    end
  end
end
