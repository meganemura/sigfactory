# frozen_string_literal: true

require_relative "through"

module Chain
  class ThroughOptions < Through
    def self.operations(scope)
      return unless scope.is_a?(Prism::LambdaNode) && !scope.parameters
      call = ScopeComposition.single(scope.body)
      ops = []
      while call
        return unless call.is_a?(Prism::CallNode) && !call.block && !call.safe_navigation?
        return unless %i[where order preload].include?(call.name)
        args = call.arguments&.arguments
        return unless args&.one? && (args.first.is_a?(Prism::KeywordHashNode) || args.first.is_a?(Prism::StringNode))
        return if ResponseRoute.nodes(args.first).any? { %i[assoc_splat_node call_node return_node].include?(_1.type) }
        ops << call.name
        call = call.receiver
      end
      ops unless ops.empty?
    end

    def outer(owner, reader)
      collection(owner, reader, %w[through source dependent inverse_of class_name source_type])
    end

    def intermediate(owner, via)
      direct = super
      return direct if direct
      collection(owner, via, %w[class_name dependent inverse_of foreign_key autosave])
    end

    def collection(owner, reader, allowed)
      calls = @links.fetch([owner, reader], [])
      return unless calls.one?
      call = calls.first
      return unless call.name == :has_many && !call.block
      opts = QueryPath.options(call)
      return unless opts && (opts.keys - allowed).empty?
      args = call.arguments.arguments
      return unless args.last.is_a?(Prism::KeywordHashNode)
      return unless args.size == 2 || (args.size == 3 && ThroughOptions.operations(args[1]))
      return unless @lookup.lookup(@modules.dig(owner, "objects"), reader) == "#{owner}::GeneratedAssociationMethods"
      opts
    end

    def endpoint(middle, key, opts)
      type = opts["source_type"]
      if type
        final = link(middle, key, :belongs_to, %w[polymorphic optional])
        return :polymorphic unless final && final["polymorphic"].is_a?(Prism::TrueNode) &&
                                   type.is_a?(Prism::StringNode) && @models.include?(type.unescaped)
        result = type.unescaped
      else
        result = super
      end
      explicit = opts["class_name"]
      return :mismatch if explicit && !(explicit.is_a?(Prism::StringNode) && explicit.unescaped == result)
      result
    end

    def delta(tree, modules)
      prior = Through.new(tree, modules)
      rows = []
      prior.summary do |owner, reader, reason|
        next unless reason == :outer
        result = resolve(owner, reader)
        opts = outer(owner, reader) || {}
        kind = if opts["source_type"]
                 :polymorphic
               elsif opts["class_name"]
                 :explicit
               else
                 :scope
               end
        rows << [kind, result.is_a?(String) ? :matched : result]
      end
      rows.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    scan = Chain::ThroughOptions.new(tree, modules)
    p [scan.summary, scan.delta(tree, modules)]
  end
end
