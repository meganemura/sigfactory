# frozen_string_literal: true

require_relative "writer_packets"
require_relative "ordered_slice"

module Chain
  class AllocationFields < WriterPackets
    include OrderedSlice::Reads

    def stored(node,ctx)
      return super unless ctx.first.last=="initialize"
      before = events[@current].size
      terms = super
      if events[@current].drop(before).include?(:ordered_field)
        @needs << :allocation_snapshot
        events[@current] << :init_transfer
      end
      terms
    end
    def collect(id)
      result = super
      throw :stop,:unused unless @needs.include?(:allocation_snapshot)
      result
    end

    def assignment(node,key,host)
      events[@current] << :initializer if key.last=="initialize"
      super
    end

    def definition(host,name)
      owner,eigen,location = lookup(host,false,name)
      throw :stop,:dispatch unless owner && !eigen
      rows = @targets.fetch("m:::#{owner}##{name}",[])
      throw :stop,:body unless rows.one?
      _,d,path = rows.first
      throw :stop,:location unless location==[path,d.location.start_line,name] && Prism::StatementsNode===d.body
      d
    end

    def snapshot(host,args,reader,ctx)
      throw :stop,:factory unless @modules.dig(host,"class") && lookup(host,true,"new")==["Class",false,0]
      init = definition(host,"initialize")
      getter = definition(host,reader)
      read = getter.body.body.first
      throw :stop,:getter unless !getter.parameters && getter.body.body.one? && Prism::InstanceVariableReadNode===read
      params = init.parameters&.requireds || []
      throw :stop,:shape unless (init.parameters&.compact_child_nodes || [])==params &&
        params.all? { |p| Prism::RequiredParameterNode===p } && params.size==args.size &&
        args.none? { |a| Prism::SplatNode===a || Prism::KeywordHashNode===a }
      env = params.map(&:name).zip(args).to_h
      fields = {}
      init.body.body.each do |statement|
        throw :stop,:escape unless Prism::InstanceVariableWriteNode===statement || Prism::LocalVariableWriteNode===statement
        rhs = statement.value
        origin = case rhs
        when Prism::LocalVariableReadNode then env.fetch(rhs.name) { throw :stop,:unbound }
        when Prism::InstanceVariableReadNode then fields.fetch(rhs.name) { throw :stop,:uninitialized }
        else
          throw :stop,:escape unless LITERALS.key?(rhs.type)
          rhs
        end
        target = Prism::InstanceVariableWriteNode===statement ? fields : env
        target[statement.name] = origin
      end
      leaf = fields.fetch(read.name) { throw :stop,:uninitialized }
      result = value(leaf,ctx)
      @needs << :allocation_snapshot
      events[@current] << :fresh_read
      result
    end

    def value(node,ctx)
      return super unless Prism::CallNode===node && !node.arguments && !node.block &&
        Prism::CallNode===node.receiver && node.receiver.name==:new
      ctor = node.receiver
      return super if ctor.block || ctor.safe_navigation?
      return super unless Prism::ConstantReadNode===ctor.receiver || Prism::ConstantPathNode===ctor.receiver
      events[@current] << :allocation
      type = seed(ctor.receiver,ctx.first)
      throw :stop,:constant unless type&.start_with?("singleton(::")
      snapshot(type.delete_prefix("singleton(::").delete_suffix(")"),ctor.arguments&.arguments || [],node.name.to_s,ctx)
    end
  end
end
