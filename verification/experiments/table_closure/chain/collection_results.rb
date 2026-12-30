# frozen_string_literal: true

require_relative "block_results"

module Chain
  class CollectionResults < BlockResults
    BUILDERS = %i[map collect filter_map select reject compact flat_map to_a to_h group_by pluck].freeze

    def self.candidate?(node)
      %i[array_node hash_node].include?(node.type) || (Prism::CallNode===node && BUILDERS.include?(node.name))
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,body,_| ResponseRoute.nodes(body).any? { |n| self.class.candidate?(n) } }
    end

    def required_evidence = :fresh_collection

    def complete?(term)
      super || @built.include?(term)
    end

    def proof(id)
      @built = Set.new
      super
    end

    def concrete(terms)
      throw :stop,:empty_element if terms.empty?
      terms.map do |t|
        if Slot===t
          type = @model.seeds[t.id]
          throw :stop,:unknown_element unless type && Graph.exact?(type)
          @sources << t.id
          t = type
        end
        throw :stop,:invalid_element unless Graph.exact?(t) || @built.include?(t)
        t
      end.uniq.sort
    end

    def build(host,*columns)
      parts = columns.map { |terms| concrete(terms).join(" | ") }
      type = "::#{host}[#{parts.join(', ')}]"
      RBS::Parser.parse_type(type,require_eof:true)
      @needs << :fresh_collection
      @built << type
      events[@current] << :built
      [type]
    rescue RBS::ParsingError
      throw :stop,:invalid_collection
    end

    # A reaching definition gives the object at assignment, not a
    # snapshot of its elements at the later read.
    def local(node,ctx)
      terms = super
      throw :stop,:mutable_local if terms.any? { |t| @built.include?(t) }
      terms
    end

    def incoming(name,ctx)
      terms = super
      throw :stop,:mutable_argument if terms.any? { |t| @built.include?(t) }
      terms
    end

    def value(node,ctx)
      case node
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode
        result = super
        throw :stop,:stored_collection if result.any? { |t| @built.include?(t) }
        result
      when Prism::ArrayNode
        events[@current] << :array
        throw :stop,:spread if node.elements.any? { |n| Prism::SplatNode===n }
        build("Array",node.elements.flat_map { |n| value(n,ctx) })
      when Prism::HashNode
        events[@current] << :hash
        keys,values = [],[]
        node.elements.each do |pair|
          throw :stop,:spread unless Prism::AssocNode===pair
          keys.concat(value(pair.key,ctx))
          values.concat(value(pair.value,ctx))
        end
        build("Hash",keys,values)
      when Prism::ImplicitNode then value(node.value,ctx)
      else super
      end
    end

    def array_members(t)
      case t
      when RBS::Types::Union then t.types.flat_map { |arm| array_members(arm) }
      when RBS::Types::ClassInstance
        throw :stop,:not_array unless t.name.to_s=="::Array" && t.args.one?
        element = t.args.first
        (RBS::Types::Union===element ? element.types : [element]).map(&:to_s)
      else throw :stop,:not_array
      end
    end

    def members(terms)
      concrete(terms.flat_map do |term|
        if Slot===term
          @sources << term.id
          term = @model.seeds[term.id]
        end
        throw :stop,:no_array unless String===term
        array_members(RBS::Parser.parse_type(term,require_eof:true))
      end)
    rescue RBS::ParsingError
      throw :stop,:invalid_collection
    end

    def verify_builder(host,name,fresh)
      hosts = fresh ? [host] : @hosts.fetch(host,[])
      enumerable = %i[group_by filter_map flat_map].include?(name)
      owner = enumerable ? "Enumerable" : host
      ok = hosts.include?(host) && hosts.all? do |h|
        lookup(h,false,name.to_s)==[owner,false,0] &&
          (!enumerable || lookup(h,false,"each")==[host,false,0])
      end
      throw :stop,:builder_override unless ok
      @needs << :fixed_definitions
    end

    def hash_copy(terms,node)
      throw :stop,:hash_builder if node.block || !%i[to_h compact].include?(node.name)
      verify_builder("Hash",node.name,Prism::HashNode===node.receiver)
      terms.map do |t|
        if Slot===t
          @sources << t.id
          t = @model.seeds[t.id]
        end
        throw :stop,:hash_input unless String===t
        type = RBS::Parser.parse_type(t,require_eof:true)
        throw :stop,:hash_input unless RBS::Types::ClassInstance===type && type.name.to_s=="::Hash" && type.args.size==2
        columns = type.args.map { |arg| (RBS::Types::Union===arg ? arg.types : [arg]).map(&:to_s) }
        columns.last.delete("nil") if node.name==:compact
        build("Hash",*columns).first
      end
    rescue RBS::ParsingError
      throw :stop,:invalid_collection
    end

    def pairs(nodes,ctx)
      columns = [[],[]]
      nodes.each do |pair|
        throw :stop,:pair unless Prism::ArrayNode===pair && pair.elements.size==2
        pair.elements.each_with_index { |part,i| columns[i].concat(value(part,ctx)) }
      end
      build("Hash",*columns)
    end

    def verify_callback(_node,_ctx,parts,fresh)
      throw :stop,:mutation unless fresh || parts.none? { |n| Prism::CallNode===n || n.type.to_s.include?("write") }
    end

    def send_result(node,ctx)
      return super unless node.receiver && BUILDERS.include?(node.name)
      events[@current] << :builder
      name = node.name
      return super if name==:pluck # No universal column contract.
      throw :stop,:builder_shape if node.arguments || node.safe_navigation?
      block = node.block
      fresh = Prism::ArrayNode===node.receiver
      if name==:to_h && fresh && !block
        verify_builder("Array",name,true)
        return pairs(node.receiver.elements,ctx)
      end
      if block
        throw :stop,:builder_block unless Prism::BlockNode===block && !%i[compact to_a].include?(name)
        check_block(block)
        parts = direct_parts(block)
        throw :stop,:block_escape if parts.any? { |n| %i[break_node return_node].include?(n.type) }
        # A callback with access to an existing receiver can append a
        # new element before iteration completes.
        verify_callback(node,ctx,parts,fresh)
      elsif !%i[compact to_a to_h].include?(name)
        throw :stop,:builder_block
      end
      terms = value(node.receiver,ctx)
      return hash_copy(terms,node) if (name==:to_h && !block) || Prism::HashNode===node.receiver
      input = members(terms)
      verify_builder("Array",name,fresh)
      frame = Frame.new(node,ctx,@frame)
      case name
      when :map,:collect,:filter_map,:group_by,:flat_map
        output = block_value(frame,input)
        return build("Hash",output,build("Array",input)) if name==:group_by
        output = members(output) if name==:flat_map
        output -= ["nil","false"] if name==:filter_map
        input = output
      when :to_h
        throw :stop,:pair unless Prism::StatementsNode===block.body && block.body.body.one?
        pair = block.body.body.first
        throw :stop,:pair unless Prism::ArrayNode===pair && pair.elements.size==2
        columns = pair.elements.map do |part|
          modified = block.copy(body:block.body.copy(body:[part]))
          block_value(Frame.new(node.copy(block:modified),ctx,@frame),input)
        end
        return build("Hash",*columns)
      when :compact then input -= ["nil"]
      end
      build("Array",input)
    end
  end
end
