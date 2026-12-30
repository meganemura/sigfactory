# frozen_string_literal: true

require_relative "product_consumers"

module Chain
  # Project a product bound back through fresh literals only. Every
  # branch must independently deliver an unchanged copy of the formal.
  class ContainerConsumers < ProductConsumers
    attr_reader :events

    def consumer_candidate?(_rows) = true

    def apply_consumers(model)
      @events,@bounds = {},{}
      copy = super
      @bounds.each do |id,types|
        rows = copy.graph.rows.fetch(id)
        rows.map! { |e| e.kind==:consumer ? e.with(kind: :receiver_evidence) : e }
        types.each { |type| copy.graph.add(id,:projection,literal:type,requires:[:literal_projection]) }
      end
      copy
    end

    def consumers(id)
      @log = @events[id] = []
      @types = Set.new
      key,params,param = @formal_index.fetch(id) { throw :reject,:definition }
      throw :reject,:definition unless defs[key].one?
      body = defs[key].first
      @log << :literal if ResponseRoute.nodes(body).any? { |n| Prism::ArrayNode===n || Prism::HashNode===n }
      throw :reject,:body unless Prism::StatementsNode===body.body
      params.compact_child_nodes.each do |p|
        throw :reject,:binding unless SCALAR.include?(p.type)
        throw :reject,:default if p.respond_to?(:value) && !SIMPLE.include?(p.value.type)
      end
      @steps = 0
      results = follow(body.body.body,key,{param.name=>[[]]},Set.new)
      throw :reject,:empty if @types.empty?
      @bounds[id] = @types
      results
    end

    def paths(node,env)
      @steps += 1
      throw :reject,:limit if @steps>512
      case node
      when Prism::LocalVariableReadNode
        throw :reject,:capture unless node.depth.zero?
        env.fetch(node.name,[]).first(1)
      when Prism::ArrayNode
        node.elements.each_with_index.flat_map do |item,i|
          paths(item,env).map { |p| [[:array,i,node.elements.size]]+p }
        end
      when Prism::HashNode,Prism::KeywordHashNode
        seen = Set.new
        node.elements.flat_map do |pair|
          throw :reject,:key unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          name = pair.key.unescaped.to_sym
          throw :reject,:overwrite unless seen.add?(name)
          paths(pair.value,env).map { |p| [[:hash,name,nil]]+p }
        end
      when Prism::ImplicitNode then paths(node.value,env)
      else
        throw :reject,:effect unless SIMPLE.include?(node.type)
        []
      end
    end

    def project(type,path)
      case type
      when RBS::Types::Union then return type.types.flat_map { |arm| project(arm,path) }
      when RBS::Types::Optional
        return path.empty? ? project(type.type,path)+["nil"] : project(type.type,path)
      end
      if path.empty?
        throw :reject,:element unless Graph.exact?(type.to_s)
        return [type.to_s]
      end
      kind,key,size = path.first
      child = case type
              when RBS::Types::ClassInstance
                if kind==:array && type.name.to_s=="::Array"
                  type.args.first
                elsif kind==:hash && type.name.to_s=="::Hash"
                  type.args[1]
                end
              when RBS::Types::Tuple
                type.types[key] if kind==:array && size==type.types.size
              when RBS::Types::Record
                type.fields[key] if kind==:hash
              end
      throw :reject,:shape unless child
      project(child,path.drop(1))
    end

    def deliver(src,positions,pos=nil)
      path = positions.find { |p| !p.empty? }
      throw :reject,:discard unless path
      @log << :delivered
      pair = sink(src,pos)
      @log << :typed
      type = RBS::Parser.parse_type(@model.seeds.fetch(src),require_eof:true)
      @types.merge(project(type,path))
      pair
    rescue RBS::ParsingError
      throw :reject,:parse
    end

    def follow(nodes,key,env,writes)
      nodes.each_with_index do |n,i|
        @steps += 1
        throw :reject,:limit if @steps>512
        tail = i==nodes.size-1
        case n
        when Prism::IfNode,Prism::UnlessNode
          throw :reject,:predicate unless SIMPLE.include?(n.predicate.type)
          other = Prism::IfNode===n ? n.subsequent : n.else_clause
          arms = [n.statements&.body || [],Prism::IfNode===other ? [other] : (other&.statements&.body || [])]
          return arms.flat_map { |a| follow(a+nodes.drop(i+1),key,env.dup,writes.dup) }
        when Prism::ReturnNode
          args = n.arguments&.arguments
          throw :reject,:return unless args&.one?
          return deliver(method_id(key),paths(args.first,env))
        when Prism::LocalVariableWriteNode
          writes << n.name
          env[n.name] = paths(n.value,env)
          return deliver(method_id(key),env[n.name]) if tail
        when Prism::InstanceVariableWriteNode
          ps = paths(n.value,env)
          id = field(key,n.name)
          if !key[1] && @modules.dig(key.first.delete_prefix("::"),"class") && @model.seeds.key?(id)
            return deliver(id,ps)
          end
          return deliver(method_id(key),ps) if tail
          throw :reject,:store
        when Prism::CallNode
          throw :reject,:dynamic if n.block || n.safe_navigation? || n.attribute_write? ||
            Requirements::REFLECTION.include?(n.name) || n.name==:method_missing
          owner,eigen = receiver_classes(n.receiver,key,writes)
          args = n.arguments&.arguments || []
          args.each { |arg| paths(arg,env) }
          return (@descendants[owner] | [owner]).flat_map do |host|
            dest,map = indexed_target(eigen ? "singleton(::#{host})" : "::#{host}",n,@locations)
            throw :reject,:dispatch unless dest
            name,(_,arg) = map.find { |_,(mode,a)| mode==:actual && paths(a,env).any? { |p| !p.empty? } }
            throw :reject,:discard unless name
            src = parameter_id(dest,name)
            formal = @formal_index[src]
            throw :reject,:aggregate unless formal && SCALAR.include?(formal.last.type)
            deliver(src,paths(arg,env),n.location.start_offset)
          end
        else
          ps = paths(n,env)
          return deliver(method_id(key),ps) if tail
        end
      end
      throw :reject,:discard
    end
  end
end
