# frozen_string_literal: true

require_relative "delegated_returns"

module Chain
  module InitializedFields
    attr_reader :initial_fields, :resolved_fields

    # Ignore another store only when its enclosing instance method is
    # active at this exact source location on an unrelated Ruby class.
    def verified_store_owners
      owners = {}.compare_by_identity
      defs.each do |(raw,eigen,message),ds|
        next if eigen || !ds.one?
        owner = raw.delete_prefix("::")
        next unless @modules.dig(owner,"class")
        d = ds.first
        line = d.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= line }
        next unless file && lookup(owner,false,message) == [owner,false,["/runbox/app#{file}",line-start,message]]
        queue = [d]
        queue.each do |n|
          next if n != d && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(n.type)
          owners[n] = owner if Prism::InstanceVariableWriteNode === n
          queue.concat(n.compact_child_nodes)
        end
      end
      owners
    end

    def isolated_store?(owner,write)
      stores = @stores.fetch(write.name)
      return true if stores == [write]
      return false unless stores.include?(write)
      @store_owners ||= verified_store_owners
      chain = @modules.dig(owner,"objects")
      return false unless chain&.include?(owner) && chain.last == "BasicObject"
      stores.all? do |store|
        next true if store.equal?(write)
        other = @store_owners[store]
        next false unless other && !chain.include?(other)
        ancestors = @modules.dig(other,"objects")
        ancestors&.include?(other) && ancestors.last == "BasicObject" && !ancestors.include?(owner)
      end
    end


    def initializer_writes(graph)
      result = {}
      defs.each do |key,ds|
        next unless key[1] == false && key.last == "initialize" && ds.one?
        owner = key.first.delete_prefix("::")
        next if @dynamic.include?(key.first) || !@modules.dig(owner,"class")
        d = ds.first
        next unless Prism::StatementsNode === d.body
        line = d.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= line }
        next unless file && lookup(owner,false,"initialize") == [owner,false,["/runbox/app#{file}",line-start,"initialize"]]
        parts = ResponseRoute.nodes(d)
        next if parts.any? { |n| %i[return_node block_node lambda_node rescue_node ensure_node
          instance_variable_read_node yield_node].include?(n.type) }
        d.body.body.grep(Prism::InstanceVariableWriteNode).each do |w|
          id = field(key,w.name)
          next unless isolated_store?(owner,w) && !@writers.include?(w.name.to_s.delete_prefix("@"))
          edges = graph.rows.fetch(id,[])
          next unless edges.one? && edges.first.kind == :write && !edges.first.message
          result[id] = [key,d,w]
        end
      end
      result
    end

    def argument_batch(graph,tree,rbs)
      batch = super
      @initial_fields ||= initializer_writes(graph)
      @resolved_fields ||= Set.new
      @initial_fields.each do |id,(key,d,w)|
        next if facts.key?(id)
        @written = ResponseRoute.nodes(d).select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.map(&:name).to_set
        # Keep the entire definition for rebinding checks, changing only
        # the evaluated tail. A later write cannot dominate an earlier read.
        body = d.body.copy(body: d.body.body + [w.value])
        values = exits(d.copy(body: body),key,rbs)
        next unless values && !values.empty? && values.all? { |t| Graph.exact?(t) }
        needs = @needs.to_a | graph.rows.fetch(id).first.requires |
          %i[fixed_definitions after_initialization all_stores field_identity]
        @facts[id] = values
        @premises[id] = needs
        @proofs[id] = @signatures
        @resolved_fields << id
        next unless values.one?
        graph.rows[id] = [Edge.new(:write,nil,values.first,nil,needs,nil)]
        contracts[id] = @signatures unless @signatures.empty?
      end
      batch
    end
  end

  class FieldArguments < DelegatedArguments
    include InitializedFields
  end

  class FieldEntries < DelegatedEntries
    include InitializedFields
  end
end
