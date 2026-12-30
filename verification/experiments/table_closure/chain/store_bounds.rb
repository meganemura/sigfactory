# frozen_string_literal: true

require_relative "product_slices"

module Chain
  # A terminal assignment's normal value is covered by the enclosing
  # return contract. The converse fails for a nonterminal assignment
  # or an ensure that can replace a pending return.
  class StoreBounds < NominalSeeds
    attr_reader :audit

    def initialize(table,late)
      super(table,late)
      @writes = Hash.new { |h,k| h[k] = [] }
      @owners = {}.compare_by_identity
      @paths = {}.compare_by_identity
      @writers = Set.new
      @audit = {}
    end

    def index(root)
      Dir.glob("{app,lib}/**/*.rb",base: root).sort.each do |path|
        result = Prism.parse_file(File.join(root,path))
        raise "unread source" unless result.success?
        scan(result.value)
        index_scopes(result.value)
        ResponseRoute.nodes(result.value).each do |n|
          @paths[n] = path if Prism::DefNode === n
          if n.type.to_s.match?(/instance_variable.*(write|target)/)
            @writes[n.name.to_s] << n
          elsif Prism::CallNode === n
            case n.name
            when :attr_writer,:attr_accessor,:attr,:instance_variable_set
              args = n.arguments&.arguments || []
              args = args.take(1) if n.name==:instance_variable_set
              args.each do |arg|
                if Prism::SymbolNode === arg || Prism::StringNode === arg
                  @writers << "@#{arg.unescaped.delete_prefix("@")}"
                else
                  unknown_writer(n,arg,result.value)
                end
              end
            when :class_eval,:module_eval,:instance_eval,:eval
              @dynamic = true if n.arguments
            end
          end
        end
      end
      defs.each do |key,ds|
        next if key[1] || !ds.one?
        body = ds.first
        queue = [body]
        queue.each do |node|
          next if node!=body && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(node.type)
          @owners[node] = key if node.type.to_s.start_with?("instance_variable")
          queue.concat(node.compact_child_nodes)
        end
      end
      self
    end

    def unknown_writer(_node,_argument,_tree)
      @dynamic = true
    end

    def bound(node,key,model)
      body = defs.fetch(key).first
      unless Prism::InstanceVariableWriteNode === node || Prism::InstanceVariableOrWriteNode === node
        throw :stop,:complex
      end
      literal = LITERALS[node.value.type]
      return [:literal,literal] if literal
      if Prism::CallNode === node.value && Graph.exact?(type = seed(node.value,key))
        return [:constructor,type]
      end
      if Prism::StatementsNode === body.body && body.body.body.last.equal?(node) && key.last!="initialize"
        id = method_id(key)
        return [:tail,id] if usable?(model,id)
      end
      flow = ExitSlice.analyze(body)
      values = flow&.values&.fetch(node.value,nil)
      if values&.one? && ExitSlice::Param === values.first
        id = parameter_id(key,values.first.name)
        return [:argument,id] if usable?(model,id)
      end
      throw :stop,:rhs
    end

    def usable?(model,id)
      return false if model.missing.include?(id)
      model.seeds.key?(id) || model.targets.include?(id)
    end

    def bounds(id,model)
      owner,name = id.delete_prefix("v:::").split("@",2)
      name = "@#{name}"
      throw :stop,:writer if @writers.include?(name)
      throw :stop,:dynamic if @dynamic
      hosts = @modules.values.filter_map do |info|
        chain = info["objects"]
        chain if info["class"] && chain&.include?(owner)
      end
      throw :stop,:host if hosts.empty?
      family = hosts.flatten.to_set
      writes = @writes[name].filter_map do |node|
        key = @owners[node]
        throw :stop,:scope unless key
        klass = key.first.delete_prefix("::")
        unless family.include?(klass)
          throw :stop,:unloaded unless @modules.dig(klass,"class")
          next
        end
        throw :stop,:late if @late.include?([klass,key.last])
        body = defs.fetch(key).first
        expected = ["/runbox/app/#{@paths.fetch(body)}",body.location.start_line,key.last]
        throw :stop,:definition unless lookup(klass,false,key.last)==[klass,false,expected]
        bound(node,key,model)
      end
      throw :stop,:absent if writes.empty?
      writes.uniq
    end

    def apply(model)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^v:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        rows = catch(:stop) { bounds(id,model) }
        audit[id] = rows
        next unless Array === rows
        graph.rows[id] = graph.rows.fetch(id,[]).select { |edge| edge.kind==:gate }
        gate = "review:storage:#{id}"
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.add(id,:gate,source: gate)
        graph.add(id,:before_write,literal: "nil",requires: %i[all_stores reviewed_storage field_identity fixed_definitions])
        rows.each do |kind,value|
          if %i[literal constructor].include?(kind)
            graph.add(id,kind,literal: value,requires: kind==:constructor ? %i[ordinary_new constant_identity] : [])
          else
            graph.add(id,kind,source: value,requires: [:body_identity])
          end
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
