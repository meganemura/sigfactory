# frozen_string_literal: true

require_relative "receiver_builders"

module Chain
  module DelegatedReturns
    attr_reader :delegated, :bound_reads

    def nested_gem_exit(type,call,proof)
      previous = @delegate_proof
      @delegate_proof = proof
      super
    ensure
      @delegate_proof = previous
    end

    def gem_literal(source,line,message,call: nil,receiver: nil,&nested)
      return super unless call && (nested || @delegate_proof)
      stack = (@delegate_stack ||= [])
      key = [source,line,message]
      return :cycle if stack.include?(key) || stack.size >= 8
      parent = @delegate_args
      stack << key
      begin
        @delegate_args = {}
        @delegate_parent = parent
        unless nested
          (@delegated ||= Set.new) << key
          proof = @delegate_proof
          nested = ->(target,inner) { nested_gem_exit(target,inner,proof) }
        end
        super(source,line,message,call: call,receiver: receiver,&nested)
      ensure
        stack.pop
        @delegate_args = parent
      end
    end

    def positional_shape?(params,call)
      return super unless @delegate_args && params
      bindings = nominal_bindings(params,call)
      return false unless Hash === bindings
      source,line,message = @delegate_stack.last
      defs = @gem_defs.fetch(source).first.fetch([line,message],[])
      return true unless defs.one?
      nodes = ResponseRoute.nodes(defs.first)
      return true if nodes.any? { |n| Prism::CallNode === n && n.name == :local_variable_set }
      writes = nodes.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.map(&:name)
      bindings.each do |name,(mode,arg)|
        next if writes.include?(name)
        value = NominalSeeds::LITERALS[arg.type]
        if mode == :actual && Prism::LocalVariableReadNode === arg && arg.depth.zero?
          value = @delegate_parent&.[](arg.name)
        end
        @delegate_args[name] = value if value
      end
      true
    end

    def literal_exits(node,receiver = nil,locals = nil,&nested)
      if Prism::LocalVariableReadNode === node && node.depth.zero? && @delegate_args&.key?(node.name)
        (@bound_reads ||= Set.new) << [@delegate_stack.last,node.location.start_offset]
        return [@delegate_args.fetch(node.name)]
      end
      super
    end
  end

  class DelegatedArguments < BuilderArguments
    include DelegatedReturns
  end

  class DelegatedEntries < BuilderEntries
    include DelegatedReturns
  end
end
