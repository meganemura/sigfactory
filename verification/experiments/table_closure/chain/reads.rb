# frozen_string_literal: true

require_relative "params"

module Chain
  # Keep the full syntactic population separate from the small subset
  # that contributes directly to external input equations.
  class Reads < Params
    attr_reader :receiving

    def operation(call)
      return :bare unless call
      return :complex if call.safe_navigation? || call.block
      args = call.arguments&.arguments || []
      case call.name
      when :[], :require
        return :dynamic unless args.one? && [Prism::SymbolNode, Prism::StringNode].include?(args.first.class)
        call.name == :[] ? :index : :require
      when :permit, :expect, :fetch, :dig then call.name
      else :other
      end
    end

    def chain(node)
      calls = []
      while node.is_a?(Prism::CallNode)
        return calls.reverse if plain?(node, :params)
        calls << node
        node = node.receiver
      end
      nil
    end

    def build
      @roots = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      count = sites.size
      result = super
      if expr.is_a?(Prism::CallNode) && sites.size == count + 1 && sites.last[2].zero? && (calls = chain(expr))
        id = graph.rows.fetch(target).last.source
        @roots << [id, operation(calls.first), calls.size]
      end
      result
    end

    def inventory(tree, modules)
      population = ResponseRoute.nodes(tree).select { plain?(_1, :params) }
      matched = {}
      consumers = {}
      sends = []
      arguments = []
      @eligible = Set.new
      @receiving = {}
      defs.each do |context, bodies|
        owner, singleton, _ = context
        next if singleton || !bodies.one?
        klass = owner.delete_prefix("::")
        next unless modules.dig(klass, "class") && first(modules, klass, "params") == STRONG
        walk = lambda do |node, parent, outer, enclosing|
          next if [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          if plain?(node, :params)
            call = parent if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
            matched[node.location.start_offset] = operation(call)
            if operation(call) == :index
              if outer.is_a?(Prism::CallNode) && outer.receiver.equal?(call)
                @receiving[(outer.message_loc || outer.location).start_offset] = outer
                sends << case outer.name
                         when :to_i, :to_s, :to_f, :to_sym, :to_a, :to_h then :conversion
                         when :nil?, :blank?, :present?, :empty? then :predicate
                         when :[], :fetch, :dig then :lookup
                         else :other
                         end
              elsif outer.is_a?(Prism::ArgumentsNode)
                dest = origin(enclosing, context) if enclosing.is_a?(Prism::CallNode)
                arguments << if !dest
                               :unresolved
                             elsif !defs.key?(dest)
                               :outside
                             elsif parameters.key?(dest) && parameters.fetch(dest).size == outer.arguments.size &&
                                   !enclosing.block && !enclosing.safe_navigation? &&
                                   outer.arguments.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
                               @eligible << call.location.start_offset
                               :positional
                             else
                               :complex
                             end
              end
              consumers[node.location.start_offset] = case outer
              when Prism::CallNode
                outer.receiver.equal?(call) ? :send : :other_call
              when Prism::ArgumentsNode then :argument
              when Prism::LocalVariableWriteNode then :local
              when Prism::InstanceVariableWriteNode then :field
              when Prism::StatementsNode then :statement
              when Prism::IfNode, Prism::UnlessNode, Prism::AndNode, Prism::OrNode then :guard_or_choice
              when Prism::AssocNode then :pair
              else :other
              end
            end
          end
          node.compact_child_nodes.each { walk.call(_1, node, parent, outer) }
        end
        walk.call(bodies.first.body, nil, nil, nil) if bodies.first.body
      end
      rows = Unions.new(self).rows
      used = rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      roots = @roots.select { |id, _, _| used.include?(id) }
      ids = roots.map(&:first).to_set
      all_counts = contracts.values.to_h { |entries| [entries.first.first, entries.size] }
      root_counts = roots.map(&:first).tally
      pure = ids.select { |id| root_counts.fetch(id) == all_counts.fetch(id) }.to_set
      { population: population.size, lexical: matched.size, operations: matched.values.tally,
        inputs: ids.size, first: roots.map { _1[1] }.tally, depth: roots.map(&:last).tally,
        pure: pure.size, targets: rows.values.count { |keys, _| keys.subset?(pure) }, consumers: consumers.values.tally, sends: sends.tally, arguments: arguments.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Reads.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  scan.build
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.inventory(tree, modules)
end
