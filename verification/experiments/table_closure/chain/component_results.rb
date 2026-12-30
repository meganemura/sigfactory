# frozen_string_literal: true

require_relative "opaque_results"

module Chain
  # A container is a local heap cell, never a candidate output type.
  # Copying a reference shares writes. Only the selected scalar is
  # demanded, even when another part of the structure is unknown.
  class ComponentResults < OpaqueResults
    Cell = Struct.new(:kind,:contents)
    Leaf = Data.define(:node,:context)
    READ = %i[[] fetch at first last dig].freeze
    attr_reader :visits

    def eligible?(id)
      @current = id
      @screening = false
      @visits ||= {}
      @visits[id] = []
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? do |n|
          Prism::MultiWriteNode===n || literal_argument?(n) || (Prism::CallNode===n && n.receiver && READ.include?(n.name))
        end
      end
    end

    def proof(id)
      result = super
      throw :stop,:not_demanded unless @needs.include?(:selected_component)
      result
    end

    def stable!(kind,name)
      owner,side,info = lookup(kind,false,name.to_s)
      valid = owner==kind && !side && (info==0 ||
        (kind=="Array" && %i[first last].include?(name) && Array===info &&
          info.first=="<internal:array>" && info[2]==name.to_s))
      throw :stop,:overridden unless valid
    end

    def literal_key(node)
      case node
      when Prism::IntegerNode then node.value
      when Prism::SymbolNode then [:symbol,node.unescaped]
      when Prism::StringNode then [:string,node.unescaped]
      else throw :stop,:computed_key
      end
    end

    def event(stage)
      visits.fetch(@current) << stage
    end

    def component(node,env,ctx)
      case node
      when Prism::ArrayNode
        event(:array)
        values = node.elements.map do |n|
          throw :stop,:splat if Prism::SplatNode===n
          component(n,env,ctx)
        end
        Cell.new("Array",values)
      when Prism::HashNode, Prism::KeywordHashNode
        event(:hash)
        values = {}
        node.elements.each do |pair|
          throw :stop,:splat unless Prism::AssocNode===pair
          values[literal_key(pair.key)] = component(pair.value,env,ctx)
        end
        Cell.new("Hash",values)
      when Prism::LocalVariableReadNode
        throw :stop,:capture unless node.depth.zero?
        env.fetch(node.name) { Leaf.new(node,ctx) }
      else Leaf.new(node,ctx)
      end
    end

    # Follow an unescaped literal returned by a known producer. There
    # is no claim about the type of the producer as a whole.
    def materialize(cell)
      return cell unless Leaf===cell && Prism::CallNode===cell.node
      call = cell.node
      key,host,eigen,depth = cell.context
      throw :stop,:recursive_container if depth>=8
      throw :stop,:producer_shape if call.block || call.safe_navigation? || call.attribute_write?
      if call.receiver && !Prism::SelfNode.===(call.receiver)
        throw :stop,:producer_receiver unless Prism::ConstantReadNode===call.receiver || Prism::ConstantPathNode===call.receiver
        type = seed(call.receiver,key)
        throw :stop,:producer_receiver unless type&.start_with?("singleton(::")
        host = type.delete_prefix("singleton(::").delete_suffix(")")
        eigen = true
        @needs << :constant_identity
      end
      msg = call.name.to_s
      owner,side,info = lookup(host,eigen,msg)
      throw :stop,:producer_lookup unless Array===info && info[2]==msg
      dest = ["::#{owner}",side,msg]
      if info.first.to_s.start_with?("/runbox/app/app/")
        hits = @targets.fetch(method_id(dest),[])
        throw :stop,:producer_definition unless hits.one? && hits.first[2]==info.first
        body = hits.first[1]
      else
        pin = @pins&.pinned_source(info.first.to_s)
        throw :stop,:producer_pin unless Array===pin
        hits = bodies(pin.last).select { |k,d| k==dest && d.location.start_line==info[1] }
        throw :stop,:producer_definition unless hits.one?
        body = hits.first.last
        @needs << :pinned_gem_body
      end
      throw :stop,:producer_definition unless body.location.start_line==info[1]
      parts = ResponseRoute.nodes(body)
      throw :stop,:producer_escape if parts.any? { |n| (n!=body && ExitSlice::NEST.include?(n.type)) ||
        Prism::ReturnNode===n || (Prism::CallNode===n && Requirements::REFLECTION.include?(n.name)) }
      throw :stop,:producer_body unless Prism::StatementsNode===body.body
      tail = body.body.body.last
      throw :stop,:producer_body unless Prism::ArrayNode===tail || Prism::HashNode===tail
      event(:producer)
      component(tail,{},[dest,host,eigen,depth+1,body])
    end

    def local(node,ctx)
      body = ctx.last
      if Prism::StatementsNode===body.body && body.body.body.last.equal?(node)
        prev = body.body.body[-2]
        if Prism::MultiWriteNode===prev && prev.lefts.all? { |n| Prism::LocalVariableTargetNode===n } &&
            !prev.rest && prev.rights.empty? && prev.lefts.map(&:name).uniq.length==prev.lefts.length
          index = prev.lefts.index { |target| target.name==node.name }
          if index
            cell = materialize(component(prev.value,{},ctx))
            throw :stop,:destructure unless Cell===cell && cell.kind=="Array"
            leaf = cell.contents[index]
            throw :stop,:whole_container if Cell===leaf
            event(:destructure)
            @needs << :selected_component
            return leaf ? value(leaf.node,leaf.context) : ["nil"]
          end
        end
      end
      super
    end

    def project(cell,call,env,ctx)
      cell = materialize(cell)
      throw :stop,:unknown_container unless Cell===cell
      throw :stop,:dynamic if call.block || call.safe_navigation?
      args = call.arguments&.arguments || []
      name = call.name
      throw :stop,:splat if args.any? { |n| Prism::SplatNode===n || Prism::ForwardingArgumentsNode===n }
      stable!(cell.kind,name)
      case name
      when :first,:last
        throw :stop,:arity unless args.empty? && cell.kind=="Array"
        return cell.contents.public_send(name)
      when :fetch
        throw :stop,:arity unless (1..2).cover?(args.size)
        throw :stop,:eager_default if args.size==2 && !ResponseRoute.nodes(args.last).all? { |n| safe_part?(n) }
      when :dig
        throw :stop,:arity if args.empty?
      else
        throw :stop,:arity unless args.one?
        throw :stop,:array_index if name==:at && cell.kind!="Array"
      end
      path = name==:dig ? args : args.take(1)
      path.each do |arg|
        cell = materialize(cell)
        return nil if cell.nil?
        throw :stop,:nested_unknown unless Cell===cell
        stable!(cell.kind,name)
        k = literal_key(arg)
        throw :stop,:array_index if cell.kind=="Array" && !(Integer===k)
        missing = Object.new
        result = cell.contents.fetch(k,missing)
        if result.equal?(missing)
          return nil unless name==:fetch
          throw :stop,:no_normal_result unless args.size==2
          return component(args.last,env,ctx)
        end
        cell = result
      end
      cell
    end

    def prefix(read,ctx)
      _,_,_,_,body = ctx
      throw :stop,:scope unless Prism::StatementsNode===body.body
      env = {}
      body.body.body.each do |stmt|
        if stmt.location.start_offset <= read.location.start_offset && read.location.end_offset <= stmt.location.end_offset
          throw :stop,:conditional_prefix unless stmt.equal?(read) ||
            (Prism::ReturnNode===stmt && stmt.arguments&.arguments==[read]) ||
            (Prism::LocalVariableWriteNode===stmt && stmt.value.equal?(read))
          return env
        end
        case stmt
        when Prism::LocalVariableWriteNode
          rhs = stmt.value
          if !env.empty? && !(Prism::LocalVariableReadNode===rhs) &&
              ResponseRoute.nodes(rhs).any? { |n| !safe_part?(n) }
            throw :stop,:alias_escape
          end
          env[stmt.name] = component(rhs,env,ctx)
        when Prism::CallNode
          throw :stop,:alias_escape unless stmt.name==:[]= && !stmt.block && !stmt.safe_navigation? &&
            Prism::LocalVariableReadNode===stmt.receiver && stmt.arguments&.arguments&.size==2
          target = env[stmt.receiver.name]
          throw :stop,:alias_escape unless Cell===target
          stable!(target.kind,:[]=)
          k,rhs = stmt.arguments.arguments
          key = literal_key(k)
          throw :stop,:alias_escape unless ResponseRoute.nodes(rhs).all? { |n| safe_part?(n) }
          if target.kind=="Array"
            throw :stop,:array_index unless Integer===key && key.between?(-target.contents.size,target.contents.size-1)
          end
          target.contents[key] = component(rhs,env,ctx)
        else throw :stop,:prefix
        end
      end
      throw :stop,:scope
    end

    def safe_part?(node)
      LITERALS.key?(node.type) || %i[local_variable_read_node hash_node array_node assoc_node].include?(node.type)
    end

    def select_part(node,env,ctx)
      recv = node.receiver
      cell = if Prism::CallNode===recv && READ.include?(recv.name)
               select_part(recv,env,ctx)
             else
               component(recv,env,ctx)
             end
      project(cell,node,env,ctx)
    end

    def literal_argument?(node)
      Prism::CallNode===node && node.arguments&.arguments&.any? do |arg|
        Prism::ArrayNode===arg || Prism::HashNode===arg || Prism::KeywordHashNode===arg
      end
    end

    # Only the result of this invocation is bounded. The callee may be
    # used elsewhere with unrelated inputs.
    def project_actual(call,ctx)
      _,host,eigen,depth = ctx
      return if depth>=8 || call.block || call.safe_navigation? || call.attribute_write?
      return if call.receiver && !(Prism::SelfNode===call.receiver)
      owner,side,entry = lookup(host,eigen,call.name.to_s)
      return unless Array===entry && entry[2]==call.name.to_s
      key = ["::#{owner}",side,entry[2]]
      hits = @targets.fetch(method_id(key),[])
      return unless hits.one? && hits.first[2]==entry.first
      body = hits.first[1]
      return unless body.location.start_line==entry[1] && body.parameters
      return unless Prism::StatementsNode===body.body && body.body.body.one?
      read = body.body.body.first
      return unless Prism::CallNode===read && READ.include?(read.name)
      base = read.receiver
      base = base.receiver while Prism::CallNode===base && READ.include?(base.name)
      return unless Prism::LocalVariableReadNode===base && base.depth.zero?
      return unless body.parameters.compact_child_nodes.all? { |p| %i[required_parameter_node required_keyword_parameter_node].include?(p.type) }
      map = Binding.match(body.parameters,call,expand_rest:true,positional_hash:true)
      return unless Hash===map
      mode,arg = map[base.name]
      return unless mode==:actual
      event(:actual)
      cell = component(arg,{},ctx)
      throw :stop,:actual unless Cell===cell
      leaf = select_part(read,{base.name=>cell},[key,host,eigen,depth+1,body])
      throw :stop,:whole_container if Cell===leaf
      # A default belongs to the callee and may contain a nonlocal
      # exit. Do not reuse any of its locals as caller bindings.
      throw :stop,:default_scope if leaf && !leaf.context.equal?(ctx) && !LITERALS.key?(leaf.node.type)
      event(:selected)
      @needs.merge(%i[selected_component isolated_storage ordinary_keys binding_identity])
      leaf ? value(leaf.node,leaf.context) : ["nil"]
    end

    def send_result(node,ctx)
      if literal_argument?(node)
        result = project_actual(node,ctx)
        return result if result
      end
      return super unless READ.include?(node.name) && node.receiver
      event(:read)
      base = node.receiver
      base = base.receiver while Prism::CallNode===base && READ.include?(base.name)
      env = Prism::LocalVariableReadNode===base ? prefix(node,ctx) : {}
      leaf = select_part(node,env,ctx)
      throw :stop,:whole_container if Cell===leaf
      @needs.merge(%i[selected_component isolated_storage ordinary_keys])
      event(:selected)
      leaf ? value(leaf.node,leaf.context) : ["nil"]
    end
  end
end
