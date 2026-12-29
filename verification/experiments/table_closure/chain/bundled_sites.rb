# frozen_string_literal: true

require_relative "bundled_nullary"

module Chain
  # Shared tokens have lost occurrence identity. Check every explicit
  # same-name call, even if its receiver is unknown. Also require a
  # positive lexical witness through the frozen ancestor table.
  class BundledSites < Source
    def initialize(parsed,table)
      super()
      @sites = Hash.new { |h,k| h[k] = [] }
      @witnesses = Hash.new { |h,k| h[k] = Set.new }
      @valid = parsed.success?
      return unless @valid
      tree = parsed.value
      scan(tree)
      ResponseRoute.nodes(tree).grep(Prism::CallNode).each do |call|
        @sites[call.name.to_s] << [call.location.start_offset,
          call.arguments&.arguments&.length || 0,!!call.block,call.attribute_write?]
      end
      defs.each do |key,nodes|
        next unless nodes.one?
        queue = [nodes.first]
        queue.each do |node|
          next if node != nodes.first && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(node.type)
          queue.concat(node.compact_child_nodes)
          next unless Prism::CallNode === node
          dest = origin(node,key)
          next unless dest && dest.last == node.name.to_s
          actual,eigen,info = table.lookup(dest.first.delete_prefix("::"),dest[1],dest.last)
          next unless actual && Array === info && info[2] == dest.last
          @witnesses[["::#{actual}",eigen,dest.last]] << node.location.start_offset
        end
      end
    end

    def evidence(token)
      dest,arity = JSON.parse(token.delete_prefix("external:"))
      sites = @sites[dest.last]
      witnesses = @witnesses[dest]
      state = if !@valid || arity || witnesses.empty?
                :unknown
              elsif sites.any? { |_,argc,block,write| argc.positive? || block || write }
                :mixed
              else
                :nullary
              end
      [state,sites.size,witnesses.size,sites.count { |_,argc,*| argc.positive? },sites.count { |_,_,b,_| b }]
    end
  end
end
