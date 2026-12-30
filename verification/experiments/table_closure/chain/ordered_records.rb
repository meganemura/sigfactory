# frozen_string_literal: true

require_relative "record_reads"
require_relative "ordered_slice"

module Chain
  class OrderedRecords < RecordReads
    include OrderedSlice::Reads

    def required_evidence = :ordered_record

    def native_hash!(message)
      throw :stop,:override unless lookup("Hash",false,message)==["Hash",false,0]
      @needs << :fixed_definitions
    end

    # Preserve the original value nodes and their lexical frame. Only the
    # final entry for each exact key supplies a value, even across splats.
    def pairs(node)
      if Prism::CallNode===node && node.name==:merge && !node.block && !node.safe_navigation?
        native_hash!("merge")
        events[@current] << :merge
        entries = pairs(node.receiver)
        (node.arguments&.arguments || []).each { |arg| entries.merge!(pairs(arg)) }
        return entries
      end
      throw :stop,:opaque_spread unless Prism::HashNode===node || Prism::KeywordHashNode===node
      node.elements.each_with_object({}) do |pair,out|
        if Prism::AssocSplatNode===pair
          events[@current] << :spread
          other = pairs(pair.value)
          events[@current] << :overwrite if other.keys.intersect?(out.keys)
          out.merge!(other)
        else
          throw :stop,:pair unless Prism::AssocNode===pair
          key = key_of(pair.key)
          events[@current] << :overwrite if out.key?(key)
          out[key] = pair
        end
      end
    end

    def proof(id)
      @fresh_types = Set.new
      super
    end

    def complete?(term) = @fresh_types.include?(term) || super

    # Only a freshly constructed final result; no intervening alias,
    # field storage, or normalization of a paid value into a concrete type.
    def value(node,ctx)
      return super unless Prism::HashNode===node ||
        (Prism::CallNode===node && node.name==:merge && Prism::HashNode===node.receiver)
      body = ctx.last.body
      return super unless ctx[3].zero? && Prism::StatementsNode===body && body.body.last.equal?(node)
      events[@current] << :fresh_result
      entries = pairs(node)
      throw :stop,:empty_record if entries.empty?
      keys = entries.values.map { |p| LITERALS.fetch(p.key.type) }.uniq.sort
      values = entries.values.flat_map do |pair|
        expr = pair.value
        expr = expr.value if Prism::ImplicitNode===expr
        terms = value(expr,ctx)
        throw :stop,:empty_value if terms.empty?
        terms.map do |term|
          if Slot===term
            @sources << term.id
            term = @model.seeds[term.id]
          end
          throw :stop,:unknown_value unless String===term && Graph.exact?(term)
          term
        end
      end.uniq.sort
      type = "::Hash[#{keys.join(' | ')}, #{values.join(' | ')}]"
      RBS::Parser.parse_type(type,require_eof:true)
      @fresh_types << type
      @needs.merge(%i[ordered_record fresh_collection])
      [type]
    rescue RBS::ParsingError
      throw :stop,:invalid_record
    end

    def fields(node)

      @needs << :ordered_record
      pairs(node).transform_values(&:value)
    end

    def invoke(host,eigen,node,depth)
      args = node.arguments&.arguments
      return super unless args && Prism::KeywordHashNode===args.last
      events[@current] << :keywords
      entries = pairs(args.last)
      throw :stop,:non_symbol unless entries.keys.all? { |kind,_| kind==:symbol_node }
      replacements = args.take(args.size-1)
      replacements << args.last.copy(elements:entries.values) unless entries.empty?
      expanded = node.copy(arguments:replacements.empty? ? nil : node.arguments.copy(arguments:replacements))
      @needs << :ordered_record
      previous = @demand
      begin
        @demand = expanded if node.equal?(previous)
        super(host,eigen,expanded,depth)
      ensure
        @demand = previous
      end
    end

    def origin_record(node,ctx)
      recv = node.receiver
      return [fields(recv),false] if Prism::CallNode===recv && recv.name==:merge
      return super unless Prism::LocalVariableReadNode===recv && recv.depth.zero?
      body = ctx.last
      seq = body.body.body if Prism::StatementsNode===body.body
      return super unless seq && seq.size>2 && seq.last.equal?(node)
      first = seq.first
      throw :stop,:mutation unless Prism::LocalVariableWriteNode===first && first.name==recv.name
      throw :stop,:alias if ResponseRoute.nodes(body).any? { |n| Prism::BlockNode===n || Prism::LambdaNode===n }
      entries = fields(first.value)
      seq[1...-1].each do |write|
        throw :stop,:escape unless Prism::CallNode===write && Prism::LocalVariableReadNode===write.receiver &&
          write.receiver.name==recv.name && write.name==:[]= && write.attribute_write? && !write.safe_navigation?
        args = write.arguments.arguments
        throw :stop,:arity unless args.size==2
        native_hash!("[]=")
        key = key_of(args.first)
        throw :stop,:escape unless LITERALS.key?(args.last.type)
        entries[key] = args.last
        events[@current] << :local_update
      end
      [entries,false]
    end
  end
end
