# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Experimental. A private wrapper yields the unchanged single parameter
  # of a library block. The source of the type is the library's block
  # contract, never the return type of the call or a use of the value.
  module YieldInputs
    # rbs/stdlib/net-http, Net::HTTP#request. Standard dispatch and the
    # absence of replacement or reflective locals are still assumptions.
    INPUTS = { "::Net::HTTP#request" => "::Net::HTTPResponse" }.freeze #: Hash[String, String]

    #: (Hash[String, String]) -> Hash[[String, Integer], [String, Integer, String, Integer]]
    def self.scan(texts)
      sites = {} #: Hash[[String, Integer], [String, Integer, String, Integer]]
      texts.each do |path, text|
        next unless text.include?("yield")
        tree = Prism.parse(text)
        next unless tree.success?
        nodes = [tree.value] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        defs = nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }
        lines = defs.map { _1.location.start_line }.tally
        defs.each do |fn|
          line = fn.location.start_line
          next if fn.receiver || lines[line] != 1 || fn.parameters&.block
          first = producer(fn) or next
          sites[[path, line]] = [fn.name.to_s, first.location.start_line, first.name.to_s, fn.parameters&.requireds&.size || 0]
        end
      end
      sites
    end

    # Absence of a block is legal on a path that skips yield. A literal
    # block at a different receiver or on a second call at the same line
    # does not establish that the wrapper's caller supplied one.
    #: (Hash[String, String], Hash[[String, Integer], [String, Integer, String, Integer]]) -> Set[[String, Integer, String]]
    def self.block_sites(texts, sites)
      found = Set.new #: Set[[String, Integer, String]]
      return found if sites.empty?

      minimum = {} #: Hash[String, Integer]
      sites.each_value do |name, _, _, count|
        minimum[name] = [minimum.fetch(name, count), count].min
      end
      blocked = Set.new #: Set[String]
      seen = Set.new #: Set[[String, Integer, String]]
      texts.each do |path, text|
        parsed = Prism.parse(text)
        return Set.new unless parsed.success?

        nodes = [parsed.value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          # A subclass can drop or replace the block when forwarding
          # to the private ancestor. Super is absent from CallNode.
          if node.is_a?(Prism::DefNode) && minimum.key?(node.name.to_s) &&
             node.breadth_first_search { _1.is_a?(Prism::SuperNode) || _1.is_a?(Prism::ForwardingSuperNode) }
            blocked << node.name.to_s
          end
          if node.is_a?(Prism::AliasMethodNode) || (node.is_a?(Prism::CallNode) &&
              %i[alias_method send public_send __send__ method public_method instance_method].include?(node.name))
            node.compact_child_nodes.each do |arg|
              fields = arg.is_a?(Prism::ArgumentsNode) ? arg.arguments : [arg]
              fields.each do |field|
                blocked << field.unescaped if field.is_a?(Prism::SymbolNode) || field.is_a?(Prism::StringNode)
              end
            end
          end
          next unless node.is_a?(Prism::CallNode)
          needed = minimum[node.name.to_s] or next
          # Counting keywords too gives an upper bound on positional
          # arguments. A splat or forwarding defeats that bound.
          args = node.arguments&.arguments || []
          next if args.size < needed && args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

          key = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
          if seen.add?(key) && node.block.is_a?(Prism::BlockNode)
            found << key
          else
            blocked << node.name.to_s
          end
        end
      end
      found.delete_if { blocked.include?(_1.last) }
    end

    #: (Prism::DefNode) -> Prism::CallNode?
    def self.producer(fn)
      nodes = [fn] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      yields = nodes.filter_map { _1 if _1.is_a?(Prism::YieldNode) }
      return unless yields.one? && nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }.one?
      # Anonymous forwarding also carries the caller's block. Another
      # method could invoke it with a completely different value.
      return if nodes.any? do |node|
        node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) ||
          node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::ForwardingParameterNode) ||
          node.is_a?(Prism::ForwardingArgumentsNode)
      end
      args = yields.first.arguments&.arguments
      return unless args && args.size == 1
      value = args.first
      return unless value.is_a?(Prism::LocalVariableReadNode) && value.depth.zero?
      calls = nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }
      return if calls.any? { %i[binding eval local_variable_set block_given?].include?(_1.name) }
      calls.find do |call|
        next false unless INPUTS.keys.any? { _1.end_with?("##{call.name}") }
        block = call.block
        next false unless block.is_a?(Prism::BlockNode)
        params = block.parameters
        next false unless params.is_a?(Prism::BlockParametersNode) && params.locals.empty?
        fields = params.parameters&.compact_child_nodes
        next false unless fields && fields.size == 1
        arg = fields.first
        next false unless arg.is_a?(Prism::RequiredParameterNode) && arg.name == value.name
        next false unless block.breadth_first_search { _1.equal?(value) }
        next false if block.breadth_first_search { |node|
          (node.is_a?(Prism::LocalVariableWriteNode) || node.is_a?(Prism::LocalVariableTargetNode) ||
            node.is_a?(Prism::LocalVariableOperatorWriteNode) || node.is_a?(Prism::LocalVariableOrWriteNode) ||
            node.is_a?(Prism::LocalVariableAndWriteNode)) && node.name == value.name ||
            node.is_a?(Prism::BlockNode) && node != block ||
            node.is_a?(Prism::MatchWriteNode)
        }
        calls.one? { _1.name == call.name && _1.location.start_line == call.location.start_line }
      end
    end

    # A parameter and a return can keep each other typed after their
    # original block input disappears. Rebuild from the skeleton once
    # without relays, even if the other decisions appear unchanged.
    #: (Results::Decisions, Results::Decisions) -> bool
    def self.withdrawn?(before, after)
      before.block_inputs.any? { |target, input| after.block_inputs[target] != input }
    end

    #: (Hash[[String, Integer], [String, Integer, String, Integer]], Array[Results::Result], Array[Parameters::Call], Set[[String, Integer, String]]) -> Hash[String, String]
    def self.decide(sites, results, calls, blocks)
      inputs = {} #: Hash[String, String]
      return inputs if sites.empty?
      seen = calls.group_by { [_1.path, _1.line, _1.name] }
      rows = results.group_by { [_1.owner, _1.name, _1.singleton] }
      results.each do |row|
        site = sites[[row.path, row.line]]
        next unless site && row.owner && !row.singleton && site[0] == row.name
        next unless rows.fetch([row.owner, row.name, false]).one?
        matches = seen[[row.path, site[1], site[2]]]
        next unless matches&.one?
        call = matches.first
        next unless call.kind == "typed" && call.reached == ["#{call.receiver_type}##{call.name}"]
        input = INPUTS[call.reached.first] or next
        target = "#{row.owner}##{row.name}"
        # The source inventory must survive the join. An omitted caller
        # cannot disappear just because the checker lost its target.
        next unless blocks.all? do |key|
          next true unless key.last == row.name

          observations = seen[key]
          observations && observations.one? && observations.first.kind == "typed" &&
            observations.first.reached.one? && observations.first.reached.first == target
        end
        uses = calls.select { _1.reached.include?(target) }
        next if uses.empty?
        next unless uses.all? do |use|
          key = [use.path, use.line, use.name] #: [String, Integer, String]
          use.kind == "typed" && use.name == row.name && use.reached == [target] &&
            seen.fetch(key).one? && blocks.include?(key)
        end

        inputs[target] = input
      end
      inputs
    end
  end
end
