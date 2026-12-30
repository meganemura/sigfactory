# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  class StableColumns < EntryPackets
    def skip_entry?(id)
      !@model.graph.rows.fetch(id,[]).any? { |e| e.stop==:parameter_shape }
    end

    # For each opaque expansion, once its width exceeds every named
    # positional together, additional arguments only grow the rest.
    # Keep only identical AST origins across all successful arities.
    def columns(params,call)
      base = super
      return base unless call.arguments && !call.attribute_write? && !call.safe_navigation?
      args = call.arguments.arguments
      names = params.compact_child_nodes.filter_map { |n| n.name if n.respond_to?(:name) }
      return {} unless names.uniq.size==names.size
      return base if args.any? { |arg| Prism::ForwardingArgumentsNode===arg }
      # A final explicit keyword overrides every earlier ** expansion.
      # A later unknown key invalidates all preceding assignments.
      if Prism::KeywordHashNode===args.last && !params.keywords.empty?
        fixed = {}
        args.last.elements.each do |pair|
          if Prism::AssocNode===pair && Prism::SymbolNode===pair.key
            fixed[pair.key.unescaped.to_sym] = [:actual,pair.value]
          else
            fixed.clear
          end
        end
        keys = params.keywords.map(&:name)
        if keys.uniq.size==keys.size && !((fixed.keys & keys) - base.keys).empty?
          @trace << :keyword_suffix
          @evidence << :stable_column
          base = base.merge(fixed.slice(*keys))
        end
      end
      count = args.count { |arg| Prism::SplatNode===arg }
      return base unless count.between?(1,4)
      return base if Prism::SplatNode===args.last && (!params.keywords.empty? || params.keyword_rest)
      @trace << :expansion
      unknown = Prism.parse("nil").value.statements.body.first
      limit = params.requireds.size + params.optionals.size + params.posts.size + 1
      return base if (limit+1)**count>4096
      candidates = (0..limit).to_a.repeated_permutation(count).filter_map do |widths|
        expanded = args.flat_map { |arg| Prism::SplatNode===arg ? Array.new(widths.shift,unknown) : [arg] }
        site = call.copy(block:nil,arguments:expanded.empty? ? nil : call.arguments.copy(arguments:expanded))
        result = Binding.match(params.copy(block:nil),site,expand_rest:true,positional_hash:true)
        next if result==:arity
        return base unless Hash===result
        result
      end
      return base if candidates.empty?
      stable = candidates.first.select do |name,(kind,expr)|
        !expr.equal?(unknown) && candidates.all? do |mapping|
          mode,origin = mapping[name]
          mode==kind && origin.equal?(expr)
        end
      end
      unless (stable.keys-base.keys).empty?
        @trace << :stable_column
        @evidence << :stable_column
      end
      base.merge(stable)
    end
  end
end
