# frozen_string_literal: true

require_relative "writer_packets"

module Chain
  class StructuredStores < WriterPackets
    def collect(id)
      @built = Set.new
      terms = super
      throw :stop,:unused unless @needs.include?(:structured_store)
      terms
    end

    def complete?(term) = @built.include?(term) || super

    # Only expand literal array splats. No user-defined to_a or to_ary.
    def elements(array)
      array.elements.flat_map do |part|
        next [part] unless Prism::SplatNode===part
        throw :stop,:coercion unless Prism::ArrayNode===part.expression
        elements(part.expression)
      end
    end

    def packet(key)
      group = super
      group.sites.each_value do |sites|
        sites.grep(Prism::MultiWriteNode).each do |multi|
          next unless Prism::ArrayNode===multi.value
          next unless (multi.lefts+multi.rights).all? { |n| Prism::InstanceVariableTargetNode===n || Prism::LocalVariableTargetNode===n }
          next if multi.rest && !(Prism::SplatNode===multi.rest && !multi.rest.expression)
          items = catch(:stop) { elements(multi.value) }
          next unless Array===items
          group.tuples.merge!(multi.lefts.zip(items).to_h)
          tail = items.drop(multi.lefts.size).last(multi.rights.size)
          # Ruby pads missing trailing targets on the right.
          group.tuples.merge!(multi.rights.zip(tail).to_h)
        end
      end
      group
    end

    def assignment(node,key,host)
      terms = super
      @needs << :structured_store if Prism::InstanceVariableTargetNode===node
      terms
    end

    def column(nodes,ctx)
      throw :stop,:empty_column if nodes.empty?
      nodes.flat_map do |expr|
        expr = expr.value if Prism::ImplicitNode===expr
        terms = value(expr,ctx)
        throw :stop,:element if terms.empty? || terms.any? { |t| !(String===t) || !complete?(t) }
        terms
      end.uniq.sort.join(" | ")
    end

    def value(node,ctx)
      if Prism::ArrayNode===node || Prism::HashNode===node
        events[@current] << :mutable
        throw :stop,:mutable
      end
      return super unless Prism::CallNode===node && node.name==:freeze && !node.arguments && !node.block
      literal = node.receiver
      host = case literal
             when Prism::ArrayNode then "Array"
             when Prism::HashNode then "Hash"
             else return super
             end
      events[@current] << :frozen_candidate
      entry = lookup(host,false,"freeze")
      throw :stop,:freeze unless [[host,false,0],["Kernel",false,0]].include?(entry)
      columns = if host=="Array"
                  [elements(literal)]
                else
                  pairs = literal.elements
                  throw :stop,:coercion unless pairs.all? { |pair| Prism::AssocNode===pair }
                  [pairs.map(&:key),pairs.map(&:value)]
                end
      type = "::#{host}[#{columns.map { |col| column(col,ctx) }.join(', ')}]"
      RBS::Parser.parse_type(type,require_eof:true)
      @built << type
      @needs.merge(%i[structured_store frozen_literal fixed_definitions])
      [type]
    rescue RBS::ParsingError
      throw :stop,:invalid_type
    end
  end
end
