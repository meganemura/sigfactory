# frozen_string_literal: true

require_relative "keyword_results"

module Chain
  # Follow literal spreads and demand only the element returned by a
  # direct native read. Never reuse a mutable local's old contents.
  class LiteralPackets < KeywordResults
    attr_accessor :cohort
    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :literal_packet

    def expand_array(items)
      items.flat_map do |item|
        next [item] unless Prism::SplatNode===item
        throw :stop,:open_array unless Prism::ArrayNode===item.expression
        expand_array(item.expression.elements)
      end
    end

    def expand_hash(hash)
      pairs = hash.elements.flat_map do |item|
        next [item] if Prism::AssocNode===item && Prism::SymbolNode===item.key
        throw :stop,:open_hash unless Prism::AssocSplatNode===item && Prism::HashNode===item.value
        expand_hash(item.value)
      end
      keys = pairs.map { |pair| pair.key.unescaped }
      throw :stop,:duplicate unless keys.uniq.size==keys.size
      pairs
    end

    def invoke(host,eigen,node,depth)
      args = node.arguments&.arguments
      return super unless args && (packet(node) || args.any? { |n| Prism::SplatNode===n })
      events[@current] << :packet_call
      expanded = expand_array(args)
      if packet(node)
        pairs = expand_hash(expanded.pop)
        expanded << packet(node).copy(elements:pairs) unless pairs.empty?
      end
      @needs << :literal_packet
      call = node.copy(arguments:expanded.empty? ? nil : node.arguments.copy(arguments:expanded))
      preserve_demand(call,node) { super(host,eigen,call,depth) }
    end

    def send_result(node,ctx)
      args = node.arguments&.arguments
      return super unless %i[[] fetch].include?(node.name) && !node.block && args&.one? && !node.safe_navigation?
      source = node.receiver
      actual = false
      if @frame && Prism::LocalVariableReadNode===source
        body = ctx.last
        params = body.parameters
        return super unless Prism::StatementsNode===body.body && body.body.body==[node] && params &&
          params.optionals.empty? && params.keywords.all? { |p| Prism::RequiredKeywordParameterNode===p }
        map = Binding.match(params,@frame.node,expand_rest:true,positional_hash:true)
        return super if Symbol===map
        source = map.dig(source.name,1)
        actual = true
      end
      key = args.first
      case source
      when Prism::ArrayNode
        return super unless Prism::IntegerNode===key
        host = "Array"
        index = key.value
        throw :stop,:index_range unless index.between?(-2147483648,2147483647)
        element = expand_array(source.elements)[index]
      when Prism::HashNode,Prism::KeywordHashNode
        return super unless Prism::SymbolNode===key
        host = "Hash"
        element = expand_hash(source).find { |p| p.key.unescaped==key.unescaped }&.value
      else return super
      end
      events[@current] << :projection
      throw :stop,:override unless lookup(host,false,node.name.to_s)==[host,false,0]
      throw :stop,:missing unless element
      @needs.merge(%i[fixed_definitions literal_packet])
      actual ? evaluate_actual(element) : value(element,ctx)
    end
  end
end
