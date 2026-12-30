# frozen_string_literal: true

require_relative "product_shapes"

module Chain
  class FixedContracts
    # Instantiate class parameters before reading a block. Bind a method
    # variable only when it is the complete block result, never by name
    # resemblance or by stripping a union member.
    def block_contract(receiver,owner,message,actual)
      type = RBS::Parser.parse_type(receiver,require_eof: true)
      return unless RBS::Types::ClassInstance === type && @env.class_decls.key?(type.name)
      definition = @builder.build_instance(type.name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in.to_s == "::#{owner}"
      return unless definition.type_params.size == type.args.size
      if @signature_dir
        return unless method.method_types.all? { |m| m.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      end
      matches = select(method.method_types,actual.size,actual,block: true,intermediate: :signatures)
      return unless matches
      sub = RBS::Substitution.build(definition.type_params,type.args)
      optional = implicit_nil(method)
      results = []
      matches.each do |m|
        return unless m.type.required_positionals.map { |p| p.type.to_s } == actual && m.type.trailing_positionals.empty?
        return if m.block.self_type || !(definition.type_params & m.type_params.map(&:name)).empty?
        f = m.block.sub(sub).type
        return unless RBS::Types::Function === f && f.required_positionals.size <= 1 &&
          f.optional_positionals.empty? && f.trailing_positionals.empty? && !f.rest_positionals &&
          f.required_keywords.empty? && f.optional_keywords.empty? && !f.rest_keywords
        argument = f.required_positionals.first&.type
        return if argument && !argument.free_variables.empty?
        result = m.type.return_type.sub(sub)
        unless result.free_variables.empty?
          variable = f.return_type
          return unless RBS::Types::Variable === variable && result.free_variables == Set[variable.name] &&
            m.type_params.any? { |p| p.name == variable.name && !p.upper_bound }
          answer = yield argument
          return unless answer
          result = result.sub(RBS::Substitution.build([variable.name],[answer]))
        end
        results << (result.to_s == "self" ? type : result)
        results << RBS::Parser.parse_type("nil") if optional.include?(m)
      end
      [results,matches.map { |m| [owner,false,message,m.to_s] }]
    rescue RBS::BaseError, RBS::ParsingError
      nil
    end
  end

  class ProductBlocks < ProductShapes
    def apply_blocks(model,original,group)
      @parents = {}.compare_by_identity
      defs.values.flatten.each do |body|
        ResponseRoute.nodes(body).each { |n| n.compact_child_nodes.each { |child| @parents[child] = n } }
      end
      targets = group.select do |id|
        model.targets.include?(id) && !model.missing.include?(id) && model.requirements.fetch(id).empty? &&
          model.graph.rows.fetch(id,[]).any?(&:stop)
      end
      apply_hints(model,original,targets.to_h { |id| [id,true] },[])
    end

    def replacement(id,edges,index)
      @used_block = false
      result = super
      throw :blocked,:unrelated unless @used_block
      unless result.any? { |e| e.kind == :gate }
        result << Edge.new(:gate,"dispatch:" + JSON.generate([id,"block"]),nil,nil,[],nil)
      end
      result
    end

    def block_exit(node,name,inputs)
      return Set["nil"] unless node
      return Set[ProductCallers::TYPES.fetch(node.type)] if ProductCallers::TYPES.key?(node.type)
      case node
      when Prism::StatementsNode
        block_exit(node.body.last,name,inputs)
      when Prism::ElseNode, Prism::ParenthesesNode
        block_exit(Prism::ElseNode === node ? node.statements : node.body,name,inputs)
      when Prism::IfNode, Prism::UnlessNode
        other = Prism::IfNode === node ? node.subsequent : node.else_clause
        block_exit(node.statements,name,inputs) | block_exit(other,name,inputs)
      when Prism::LocalVariableReadNode
        return inputs if node.depth.zero? && node.name == name && inputs
        throw :unknown unless node.depth.positive?
        receiver_values(node)
      when Prism::CallNode
        throw :unknown unless node.receiver && !node.block && !node.attribute_write? && !node.safe_navigation?
        recv = block_exit(node.receiver,name,inputs)
        @shape_calls << [node.location.start_offset,node.location.end_offset]
        recv.flat_map { |type| dispatch(type,node).to_a }.to_set
      else
        throw :unknown
      end
    end

    def block_answer(block,inputs)
      params = block.parameters
      name = nil
      if params
        throw :unknown unless Prism::BlockParametersNode === params && params.locals.empty?
        list = params.parameters&.compact_child_nodes || []
        throw :unknown unless list.empty? || (list.one? && Prism::RequiredParameterNode === list.first)
        name = list.first&.name
        throw :unknown if name && !inputs
      end
      values = block_exit(block.body,name,inputs)
      throw :unknown unless values && !values.empty? && values.all? { |t| Graph.exact?(t) }
      values
    end

    def application_result(type,call)
      key,bindings = indexed_target(type,call.copy(block: nil),@locations)
      throw :unknown unless key && defs.fetch(key,[]).one?
      body = defs[key].first
      flow = ExitSlice.analyze(body)
      throw :unknown unless flow && flow.returns.any?
      parts = ResponseRoute.nodes(body)
      throw :unknown if parts.any? { |n| Prism::BlockNode === n || Prism::LambdaNode === n }
      yields = parts.grep(Prism::YieldNode)
      throw :unknown if yields.empty? || !yields.all? { |y| flow.returns.include?(y) }
      @needs.merge(%i[body_identity exit_coverage])
      flow.returns.flat_map do |leaf|
        if Prism::YieldNode === leaf
          args = leaf.arguments&.arguments || []
          throw :unknown if args.size > 1
          input = nil
          if args.first
            leaves = flow.values[args.first]
            throw :unknown unless leaves && !leaves.empty?
            input = leaves.flat_map do |v|
              if ExitSlice::Param === v
                mode,expr = bindings[v.name]
                throw :unknown unless expr && %i[actual default].include?(mode)
                if ProductCallers::TYPES.key?(expr.type)
                  [ProductCallers::TYPES.fetch(expr.type)]
                elsif mode == :actual && Prism::LocalVariableReadNode === expr
                  receiver_values(expr).to_a
                else
                  throw :unknown
                end
              elsif Prism::Node === v && ProductCallers::TYPES.key?(v.type)
                [ProductCallers::TYPES.fetch(v.type)]
              elsif v == :nil
                ["nil"]
              else
                throw :unknown
              end
            end.to_set
            throw :unknown if input.empty?
          end
          block_answer(call.block,input).to_a
        elsif leaf == :nil
          ["nil"]
        else
          throw :unknown unless Prism::Node === leaf && ProductCallers::TYPES.key?(leaf.type)
          [ProductCallers::TYPES.fetch(leaf.type)]
        end
      end.to_set
    end

    def receiver_values(node)
      if Prism::ArrayNode === node || Prism::HashNode === node
        return Set[shape(node,@slices.fetch(@key))]
      end
      super
    end

    def block_value(type,call)
      @stage = :arguments
      args,keywords = contract_arguments(call)
      throw :unknown unless args && keywords.empty?
      actual = args.map { |arg| LITERALS[arg.type] }
      block = call.block
      throw :unknown unless Prism::BlockNode === block
      @stage = :control
      throw :unknown if ResponseRoute.nodes(block).any? do |n|
        %i[break_node next_node return_node retry_node redo_node yield_node lambda_node def_node].include?(n.type) ||
          (Prism::BlockNode === n && n != block) || n.type.to_s.match?(/local_variable_.*(write|target)/) ||
          (Prism::CallNode === n && Requirements::REFLECTION.include?(n.name))
      end
      if call.receiver
        ResponseRoute.nodes(call.receiver).grep(Prism::CallNode).each do |nested|
          @shape_calls << [nested.location.start_offset,nested.location.end_offset]
        end
      end
      @stage = :definition
      owner,eigen,info = stable_entry(type.split("[",2).first,call.copy(block: nil))
      @needs.merge(%i[fixed_definitions argument_binding block_contract])
      if Array === info && info.first.to_s.start_with?("/runbox/app/")
        @stage = :application
        if eigen && ![Prism::ConstantReadNode,Prism::ConstantPathNode].any? { |k| k === call.receiver }
          throw :unknown
        end
        values = application_result(type,call)
      else
        @stage = :signature
        throw :unknown if eigen || !@rbs
        resolve = lambda do |bundle|
          bundle.block_contract(type,owner,call.name.to_s,actual) do |arg|
            @stage = :body
            inputs = arg && members(arg).to_set
            exits = block_answer(block,inputs)
            RBS::Parser.parse_type(exits.to_a.sort.join(" | "),require_eof: true)
          end
        end
        result = if info == 0
                   resolve.call(@rbs)
                 elsif Array === info && info[2] == call.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
                   @rbs.gem_contract(info.first,owner,eigen,info[2],&resolve)
                 end
        throw :unknown unless Array === result
        @needs << :rbs
        @signatures |= result.last
        if result.first.any? { |t| t.to_s == type && t.respond_to?(:args) && !t.args.empty? }
          throw :unknown if ResponseRoute.nodes(block).any? { |n| Prism::CallNode === n }
        end
        values = result.first.flat_map { |t| members(t) }.to_set
      end
      throw :unknown if values.empty?
      @used_block = true
      values
    end

    def records(edge,leaves)
      throw :blocked,:unreachable unless leaves && !leaves.empty?
      leaves.flat_map do |leaf|
        next super(edge,Set[leaf]) unless Prism::CallNode === leaf && leaf.block
        @needs,@dependencies,@signatures = Set.new,Set.new,[]
        @stage = :receiver
        values = catch(:unknown) { evaluate(leaf) }
        throw :blocked,@stage unless values && !values.empty? && @needs.include?(:block_contract)
        req = edge.requires | @needs.to_a
        rows = @dependencies.map { |id| Edge.new(:receiver_evidence,id,nil,nil,[],nil) }
        values.each do |type|
          throw :blocked,:result unless Graph.exact?(type) || (type.include?("[") && edge.kind == :return)
          rows << Edge.new(edge.kind,nil,type,nil,req,nil)
        end
        rows
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after,groups = [],[],[]
  Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts,paths,index|
    build = lambda do |klass|
      scan = klass.new(table,late).setup(tree,lines,pins)
      scan.readers(table,late,facts.fetch("models"),pins)
      scan
    end
    root,_,_,_,product = inputs[i]
    previous = build.call(Chain::ProductDiagnostics).apply_diagnostics(model,original,product)
    actual = build.call(Chain::ProductActuals).apply_actuals(previous,original,product,root)
    scan = build.call(Chain::ProductGenerated).read_generated(product)
    before << scan.apply_external(actual,original,paths,index)
    union = build.call(Chain::ProductUnion)
    extra = Chain::ProductCallers.read(root).auxiliary_sites
    before[-1] = union.apply_union(before.last,original,extra)
    shapes = build.call(Chain::ProductShapes)
    groups << shapes.cohorts
    before[-1] = shapes.apply_shapes(before.last,original,extra)
    blocks = build.call(Chain::ProductBlocks)
    after << blocks.apply_blocks(before.last,original,groups.last[:blocks])
    p batches: blocks.batches, failures: blocks.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,groups)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    blocks: witness[1].values.count { |proof| proof.assumptions.include?(:block_contract) }
end
