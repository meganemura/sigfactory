# frozen_string_literal: true

require_relative "recovered_messages"
require_relative "product_gem_bodies"

module Chain
  class ExternalOperands < RecoveredMessages
    include LexicalDeclarations
    attr_reader :events
    def nested_result(node,receiver)
      reject_root(:nested_shape) if node.block || node.safe_navigation? || node.attribute_write?
      types = if !node.receiver || Prism::SelfNode===node.receiver
                reject_root(:class_family) if receiver.start_with?("singleton(")
                [receiver]
              else
                [LITERALS[node.receiver.type] || reject_root(:nested_receiver)]
              end
      proof = []
      values = types.flat_map do |type|
        reject_root(:nested_dispatch) unless catch(:unknown) { stable_entry(type,node) }
        nested_gem_exit(type,node,proof)
      end
      reject_root(:nested_contract) unless !values.empty? && values.all? { |v| Graph.exact?(v) }
      @signatures |= proof
      @needs << :rbs unless proof.empty?
      @trace << :nested
      values
    end


    def path(site,id,index)
      @events ||= Hash.new { |h,k| h[k]=[] }
      @trace = events[id]
      @token = site.first.first
      super
    ensure
      @token = nil
    end

    def reject_root(reason)
      @trace << reason
      throw :unknown
    end

    def origin_type(expr)
      return LITERALS[expr.type] if LITERALS.key?(expr.type)
      return unless Prism::LocalVariableReadNode===expr && expr.depth.zero? && !@written.include?(expr.name)
      params = defs.fetch(@key).first.parameters
      return unless params && (params.requireds+params.keywords+params.optionals).any? { |p| p.respond_to?(:name) && p.name==expr.name }
      id = parameter_id(@key,expr.name)
      proof = @known[id]
      return unless proof && proof.products.include?(id) && proof.types.size==1
      type = proof.types.first
      return unless String===type && Graph.exact?(type)
      @dependencies << id
      type
    end

    def pinned_results(info,owner,side,node,receiver)
      pair = @rbs.pinned_source(info.first)
      reject_root(:unreadable) unless Array===pair
      @files ||= {}
      rows = @files[pair.last] ||= begin
        tree = Prism.parse_file(pair.last)
        tree.success? ? declarations(tree.value) : []
      end
      hits = rows.select { |key,d| key==["::#{owner}",side,node.name.to_s] && d.location.start_line==info[1] }
      reject_root(:definition) unless hits.one?
      body = hits.first.last
      binding = nominal_bindings(body.parameters,node)
      reject_root(:binding) unless Hash===binding
      flow = ExitSlice.analyze(body)
      reject_root(:flow) unless flow && !flow.returns.empty?
      @needs.merge(%i[pinned_gem_body argument_binding exit_coverage])
      flow.returns.flat_map do |leaf|
        case leaf
        when ExitSlice::Param
          mode,arg = binding[leaf.name]
          type = mode==:actual ? origin_type(arg) : (LITERALS[arg.type] if arg && mode==:default)
          type || reject_root(:actual)
        when :nil then "nil"
        when Prism::SelfNode then receiver
        when Prism::CallNode then nested_result(leaf,receiver)
        when Prism::Node then LITERALS[leaf.type] || reject_root(:other_exit)
        else reject_root(:unknown_exit)
        end
      end.to_set
    end

    def receiver_values(node)
      return super unless @token&.start_with?("external:")
      reject_root(:shape) unless Prism::CallNode===node && !node.block && !node.safe_navigation? && !node.attribute_write?
      reject_root(:dynamic) if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      parts = ResponseRoute.nodes(defs.fetch(@key).first)
      reject_root(:scope) if parts.any? { |n| (Prism::BlockNode===n || Prism::LambdaNode===n) && ResponseRoute.nodes(n).include?(node) }
      receiver = if !node.receiver || Prism::SelfNode===node.receiver
                   reject_root(:host) unless @modules.dig(@key.first.delete_prefix("::"),"class")
                   @key[1] ? "singleton(#{@key.first})" : @key.first
                 elsif Prism::ConstantReadNode===node.receiver || Prism::ConstantPathNode===node.receiver
                   @needs << :constant_identity
                   seed(node.receiver,@key) || reject_root(:constant)
                 else reject_root(:indirect)
                 end
      entry = catch(:unknown) { stable_entry(receiver,node) }
      reject_root(:lookup) unless entry
      owner,side,info = entry
      if @key[1] && (!node.receiver || Prism::SelfNode===node.receiver)
        hosts = @modules.select { |_,v| v.fetch("itself",[]).include?("<#{@key.first.delete_prefix('::')}>") }.keys
        reject_root(:override) unless !hosts.empty? && hosts.all? { |h| lookup(h,true,node.name.to_s)==entry }
      end
      expected = "external:"+JSON.generate([["::#{owner}",side,node.name.to_s],nil])
      reject_root(:identity) unless expected==@token
      args,kw = contract_arguments(node)
      reject_root(:shape) unless args
      actual = args.map { |arg| origin_type(arg) }
      @needs.merge(%i[external_operands fixed_definitions])
      result = if info==0
                 @rbs.resolve(owner,side,node.name.to_s,args.size,actual,keywords:kw,receiver:receiver,intermediate: :dispatch)
               elsif Array===info && info[2]==node.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
                 @rbs.gem_contract(info.first,owner,side,info[2],actual:actual,keywords:kw,receiver:receiver,intermediate: :dispatch)
               else reject_root(:not_pinned)
               end
      if Array===result && !result.first.empty?
        @trace << :signature
        @needs << :rbs
        @signatures |= result.last
        return result.first
      end
      reject_root(:no_signature) if info==0
      types = pinned_results(info,owner,side,node,receiver)
      @trace << :body
      types
    end
  end
end
