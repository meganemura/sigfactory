# frozen_string_literal: true

require_relative "entry_packets"
require_relative "constant_results"

module Chain
  class ConstantEntries < EntryPackets
    include ConstantResolution

    def setup(tree,lines,rbs)
      record_writes(tree)
      super
    end

    def scan_library(root)
      Dir.glob("lib/**/*.rb",base:root).each do |path|
        tree = Prism.parse_file(File.join(root,path))
        raise "invalid source" unless tree.success?
        record_writes(tree.value)
      end
      self
    end

    def skip_entry?(id)
      @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:no_visible_call }
    end

    def constant?(expr)
      Prism::ConstantPathNode===expr || Prism::ConstantReadNode===expr
    end

    def resolved(expr,scope)
      @trace << :constant_attempt
      throw :blocked,:constant unless constant?(expr)
      target = resolve_constant(expr,scope.first.delete_prefix("::"))
      throw :blocked,:constant unless target
      @evidence << :constant_identity
      @trace << :constant_verified
      target
    end

    def factory(expr,scope)
      throw :blocked,:factory if expr.safe_navigation? || expr.block
      target = resolved(expr.receiver,scope)
      throw :blocked,:factory unless @modules.dig(target,"class") && lookup(target,true,"new")==["Class",false,0]
      @evidence << :ordinary_new
      @trace << :factory
      target
    end

    def fresh?(expr)
      Prism::CallNode===expr && expr.name==:new && constant?(expr.receiver)
    end

    def receiver_set(call,scope,edges)
      recv = call.receiver
      return [[resolved(recv,scope)],true] if constant?(recv)
      return [[factory(recv,scope)],false] if fresh?(recv)
      if Prism::LocalVariableReadNode===recv && !@in_block.include?(call) && defs.fetch(scope,[]).one?
        origins = catch(:blocked) { leaves(scope,recv) }
        if Set===origins && origins.any? { |n| fresh?(n) || constant?(n) }
          @trace << :local_origins
          return [origins.map { |n| factory(n,scope) }.uniq,false] if origins.all? { |n| fresh?(n) }
          return [origins.map { |n| resolved(n,scope) }.uniq,true] if origins.all? { |n| constant?(n) }
          throw :blocked,:mixed_origins
        end
      end
      super
    end

    def constructor(call,key)
      scope = @contexts[call]
      throw :blocked,:unobserved unless scope && fresh?(call)
      host = factory(call,scope)
      entry = lookup(host,false,"initialize")
      throw :blocked,:unresolved unless entry
      throw :blocked,:unresolved unless entry.take(2)==[key.first.delete_prefix("::"),false]
      line = defs.fetch(key).first.location.start_line
      _,file,start = @locations.find { |limit,*| limit>=line }
      throw :blocked,:position unless file && entry.last==["/runbox/app#{file}",line-start,"initialize"]
      :here
    end

    def collect(id)
      result = super
      throw :blocked,:unused unless @evidence.include?(:constant_identity) && @trace.include?(:constant_verified)
      result
    end
  end
end
