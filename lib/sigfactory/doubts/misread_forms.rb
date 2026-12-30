# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../parameters"
require_relative "../trees"
require_relative "collection_flow"

module Sigfactory
  # Pure: a Ruby text and the calls the checker found in it in, the defs that hold a form which the checkers read
  # as something else than Ruby does out, with the lines of the calls and
  # instance variable writes in each. Results leaves such a def untyped, and
  # Workspace leaves untyped a value written to an instance variable or
  # passed to a method on one of those lines. It knows Prism and nothing of
  # Steep, files, or Rails.
  #
  # The forms are rare, so the whole def counts, whatever the value goes to:
  #
  # - `pairs.map { |key, value = 2| value }`. Ruby spreads one Array over the
  #   parameters, and the checkers give the first the Array and the second
  #   its default.
  # - `pairs.map { |pair, by: 1| pair }`. Ruby spreads nothing over one
  #   parameter beside keywords, and the checkers do.
  # - `pairs.map(&->(pair) { pair })`. A lambda takes the Array as it is, and
  #   Steep spreads it.
  # - `pairs.map { |(key)| key }`. Ruby gives the first element of the Array,
  #   and the checkers the Array, as for `|key|`.
  # - `Hash[pairs]`. The checkers take the overload for a list of keys and
  #   values, which makes the Array both a key and a value. `Hash` may stand
  #   in a local or have a subclass, so the checker's calls say which calls
  #   are such.
  # - `c = (a, b = value)`. The value of the assignment is what stands on its
  #   right, nil too, and the checkers say the Array they made of it.
  # - `order&.note ||= (kept = 1)`. The checkers read nothing of the value
  #   there, so a write of a local in it is one that they do not know.
  # - `@a, @b = value`. Ruby takes an object with no `to_ary` whole, as a
  #   Hash or a Range, and the checkers call `to_a` on it.
  # - `def row(_a, *_a) = _a`. Ruby reads the first of the parameters that
  #   share a name, and the checkers the last.
  # - `order&.note and return`, with order read after. The checkers take the
  #   nil from order there, though it is nil whenever the note is not asked.
  module MisreadForms
    # A text that may hold one.
    MAY = /\|[^|]*[=:*][^|]*\||\|(?:\s|#[^\n]*\n)*\(|&[\s(]*(?:->|(?:Kernel\.)?lambda\b)/ #: Regexp

    # A text that may write an attribute by a safe call and an operator.
    SAFE_WRITE = /&\.\s*\w+\s*[^\w\s=]{1,3}=/ #: Regexp

    # A text that may hold a multiple assignment.
    TAKES_APART = /[,*)]\s*[^=\n]*=(?![=~>])/ #: Regexp

    # A text that may leave where a safe call gives a value.
    SAFE_EXIT = /&\..*?(?:\band\b|&&)/m #: Regexp

    EXITS = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]

    # The calls of Kernel that never come back.
    STOPS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]

    # The calls of Ruby's own that take no value from their block.
    DROPS = %i[each each_with_index each_with_object each_pair each_key each_value each_slice each_cons each_char each_line reverse_each times upto downto step loop tap].freeze #: Array[Symbol]

    LOCAL_WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The calls whose block Ruby reads as it reads a def or a lambda: it
    # spreads no Array.
    STRICT = %i[lambda define_method define_singleton_method].freeze #: Array[Symbol]

    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.scan(text)
      written = text.scrub
      blocks = written.match?(MAY)
      safe = written.match?(SAFE_WRITE)
      taken = written.match?(TAKES_APART) ? taken(Trees.parse(text).value) : {} #: Hash[Integer, bool]
      left = written.match?(SAFE_EXIT) ? left_behind(Trees.parse(text).value) : Set.new #: Set[Integer]
      # Ruby lets parameters share only a name that starts with a `_`.
      shared = written.scan(/(?<![\w@$])_\w*/).tally.any? { _2 > 2 }
      return NextValues::NONE unless blocks || safe || shared || taken.any? || left.any?

      reason = ->(node, ends) { "it takes the value of a multiple assignment" if node.is_a?(Prism::MultiWriteNode) && taken[node.location.start_offset] == ends }
      within = found(text) { |node| reason.(node, false) || (misread(node) if blocks) || (unread_write(node) if safe) || (shared_name(node) if shared) || ("it reads a receiver again after a safe call with `and`" if node.is_a?(Prism::AndNode) && left.include?(node.location.start_offset)) }
      return within unless taken.value?(true)

      # Where the def alone gives the value, no write in it holds it.
      NextValues::Found.new(defs: found(text) { reason.(_1, true) }.defs.merge(within.defs), lines: within.lines)
    end

    # The same for `Hash[pairs]`, by the calls the checker found in the text.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> NextValues::Found
    def self.hashes(text, calls)
      on = calls.select { |call| call.reached.include?("::Hash.[]") }.to_set(&:line)
      return NextValues::NONE if on.empty?

      found(text) { |node| "it calls `Hash[]` with one value" if node.is_a?(Prism::CallNode) && node.name == :[] && on.include?(node.location.start_line) && one_value?(node) }
    end

    # The lines of the targets of a multiple assignment that no text or call
    # shows to take the elements of an Array. A local among them is held by
    # Reassigned.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> NextValues::Found
    def self.spread(text, calls)
      return NextValues::NONE unless text.scrub.match?(TAKES_APART)

      result = Trees.of(text)
      return NextValues::NONE unless result.success?

      rows = calls.group_by { [_1.line, _1.name] } #: Hash[[Integer, String], Array[Parameters::Call]]
      lines = Set.new #: Set[Integer]
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        whole(node, node.value, rows, lines) if node.is_a?(Prism::MultiWriteNode)
      end
      lines.empty? ? NextValues::NONE : NextValues::Found.new(defs: {}, lines:)
    end

    # @rbs node: Prism::MultiWriteNode | Prism::MultiTargetNode
    # @rbs value: Prism::Node?
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    # @rbs lines: Set[Integer]
    #: (Prism::MultiWriteNode | Prism::MultiTargetNode, Prism::Node?, Hash[[Integer, String], Array[Parameters::Call]], Set[Integer]) -> void
    def self.whole(node, value, rows, lines)
      elements = value.elements if value.is_a?(Prism::ArrayNode)
      shown = elements || (value.is_a?(Prism::CallNode) && list?(value, rows))
      paired = elements && node.rest.nil? && elements.grep(Prism::SplatNode).empty?
      [*node.lefts, node.rest, *node.rights].compact.each_with_index do |part, index|
        target = part.is_a?(Prism::SplatNode) ? part.expression : part
        if target.is_a?(Prism::MultiTargetNode) then whole(target, paired ? elements&.at(index) : nil, rows, lines)
        elsif target && !shown && !target.is_a?(Prism::LocalVariableTargetNode) then lines << target.location.start_line
        end
      end
    end

    # Whether the checker says that a call gives an Array, or a nil, which a
    # target takes as it is.
    # @rbs call: Prism::CallNode
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::CallNode, Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def self.list?(call, rows)
      found = [call.location.start_line, (call.message_loc || call.location).start_line].uniq.flat_map { rows.fetch([_1, call.name.to_s], []) }
      found.any? && found.all? { |row| (given = row.gives) && Results.arms(given).all? { |arm| arm == "nil" || arm.start_with?("::Array[", "[") } }
    end

    # The defs and lines of the nodes that the block gives a reason for.
    # @rbs text: String
    # @rbs &reason: (Prism::Node) -> String?
    #: (String) { (Prism::Node) -> String? } -> NextValues::Found
    def self.found(text, &reason)
      result = Trees.of(text)
      result.success? ? gather(result.value, &reason) : NextValues::NONE
    end

    # The same for a tree.
    # @rbs root: Prism::Node
    # @rbs &reason: (Prism::Node) -> String?
    #: (Prism::Node) { (Prism::Node) -> String? } -> NextValues::Found
    def self.gather(root, &reason)
      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      queue = [[root, root]] #: Array[[Prism::Node, Prism::Node]]
      while (pair = queue.shift)
        node, scope = pair
        node.compact_child_nodes.each { |child| queue << [child, NextValues::SCOPES.any? { child.is_a?(_1) } ? child : scope] }
        why = reason.call(node) or next
        defs[scope.location.start_line] ||= "#{why} on line #{node.location.start_line}, which the checker reads in another way than Ruby" if scope.is_a?(Prism::DefNode)
        NextValues.carriers(scope, scope, lines)
      end
      NextValues::Found.new(defs: defs, lines: lines)
    end

    # Whether the def or the block reads a name that several of its parameters
    # have, one that takes a list apart among them.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.shared_name(node)
      return unless node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

      parameters = node.parameters or return
      names = nodes_of(parameters).filter_map do |one|
        case one
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode then one.name
        end
      end
      shared = names.tally.select { _2 > 1 }.keys
      return if shared.empty?

      "it reads a name that several parameters have" if nodes_of(node).any? { _1.is_a?(Prism::LocalVariableReadNode) && shared.include?(_1.name) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes_of(node)
      found = [node] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
    end

    # The write of a local in the value that an operator writes by a safe call.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.unread_write(node)
      return unless (node.is_a?(Prism::CallOrWriteNode) || node.is_a?(Prism::CallAndWriteNode) || node.is_a?(Prism::CallOperatorWriteNode)) && node.safe_navigation?

      nodes = [node.value] #: Array[Prism::Node]
      found = nodes.any? do |inner|
        nodes.concat(inner.compact_child_nodes)
        LOCAL_WRITES.any? { inner.is_a?(_1) }
      end
      return unless found

      operator = node.is_a?(Prism::CallOperatorWriteNode) ? node.binary_operator_loc : node.operator_loc
      "it writes a local in the value of a `#{operator.slice}` after `&.`"
    end

    # The places of the `and`s that leave where a safe call gives a value,
    # with what the call is on read again: after it, or anywhere in the scope
    # where a loop or a block may come to it again.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.left_behind(root)
      found = Set.new #: Set[Integer]
      scopes = [root] #: Array[Prism::Node]
      scopes.each do |scope|
        ands = [] #: Array[[Prism::AndNode, bool]]
        nodes = [[scope, false]] #: Array[[Prism::Node, bool]]
        nodes.each do |node, again|
          again ||= [Prism::BlockNode, Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode].any? { node.is_a?(_1) }
          if node.is_a?(Prism::AndNode) && (leaves?(node.right) || chain?(node))
            ands << [node, again]
          elsif node.is_a?(Prism::OrNode) && leaves?(node.right)
            # !(a&.m and b) or return leaves on the same path.
            left = node.left
            if left.is_a?(Prism::CallNode) && left.name == :! && (inner = conjunction(left.receiver))
              ands << [inner, again]
            end
          end
          node.compact_child_nodes.each { |child| NextValues::SCOPES.any? { child.is_a?(_1) } ? scopes << child : nodes << [child, again] }
        end
        ands.each do |one, again|
          on = safe_receivers(one.left).uniq
          next if on.empty?

          at = one.location
          copy_names(on, nodes, at.end_offset)
          found << at.start_offset if nodes.any? { |node, _| (again || node.location.start_offset >= at.end_offset) && on.include?(read_name(node)) }
        end
      end
      found
    end

    # The receiver can be read through a copy made before the exit,
    # including a copy made by the receiver expression itself.
    # @rbs on: Array[String]
    # @rbs nodes: Array[[Prism::Node, bool]]
    # @rbs finish: Integer
    #: (Array[String], Array[[Prism::Node, bool]], Integer) -> void
    def self.copy_names(on, nodes, finish)
      pairs = [] #: Array[[String, String]]
      nodes.each do |node, _|
        next if node.location.end_offset > finish

        case node
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
          CollectionFlow.ends(node.value).each { |value| copy_sources(node.name.to_s, value, pairs) }
        when Prism::MultiWriteNode
          CollectionFlow.ends(node.value).each { |value| parallel_copies(node, value, pairs) }
        end
      end
      loop do
        before = on.size
        pairs.each { |pair| on.replace(on | pair) if on.intersect?(pair) }
        break if before == on.size
      end
    end

    # A call can return its receiver, an argument or an element of a
    # container. A later guard on either name can affect the other.
    #: (String, Prism::Node, Array[[String, String]]) -> void
    def self.copy_sources(name, source, pairs)
      pairs << [name, read_name(source)]
      return unless source.is_a?(Prism::CallNode) || source.is_a?(Prism::ArrayNode) || source.is_a?(Prism::HashNode)

      # A block parameter of the same name is not an outer read. Prism's
      # depth counts the scopes crossed to get to the variable's owner.
      parts = [[source, 0]] #: Array[[Prism::Node, Integer]]
      parts.each do |part, depth|
        if part.is_a?(Prism::BlockNode) || part.is_a?(Prism::LambdaNode)
          depth += 1
          # A name after the semicolon starts out nil. A checker can
          # confuse it with the outer variable even though Ruby does not.
          params = part.parameters
          if params.is_a?(Prism::BlockParametersNode) && !params.locals.empty?
            body = part.body
            first = body.is_a?(Prism::StatementsNode) ? body.body.first : nil
            params.locals.each do |local|
              if first.is_a?(Prism::LocalVariableWriteNode) && first.name == local.name
                value = first.value
                next if value.is_a?(Prism::LocalVariableReadNode) && params.parameters&.requireds&.any? { |arg| arg.is_a?(Prism::RequiredParameterNode) && arg.name == value.name }
              end
              pairs << [name, local.name.to_s]
            end
          end
        end
        part.compact_child_nodes.each { |child| parts << [child, depth] }
        case part
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
          next if part.is_a?(Prism::LocalVariableReadNode) && part.depth < depth

          pairs << [name, read_name(part)]
        when Prism::CallNode
          pairs << [name, read_name(part)] if part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode)
        end
      end
    end

    # The targets beside a rest argument take values from the corresponding
    # ends. A rest target itself holds a new array, not the original value.
    # @rbs node: Prism::MultiWriteNode | Prism::MultiTargetNode
    # @rbs value: Prism::Node
    # @rbs pairs: Array[[String, String]]
    #: (Prism::MultiWriteNode | Prism::MultiTargetNode, Prism::Node, Array[[String, String]]) -> void
    def self.parallel_copies(node, value, pairs)
      return unless value.is_a?(Prism::ArrayNode)

      left = node.lefts
      right = node.rights
      elements = value.elements
      prefix = elements.take_while { !_1.is_a?(Prism::SplatNode) }
      suffix = elements.reverse.take_while { !_1.is_a?(Prism::SplatNode) }
      # If only one element remains for two trailing targets, it goes
      # to the first of them. A splat of unknown length can shift it.
      remaining = [elements.size - left.size, 0].max
      fixed = prefix.size == elements.size
      (left + right).each_with_index do |target, index|
        parts = if index < left.size
                  [prefix.at(index)].compact
                elsif fixed
                  [elements.at(index + [remaining - right.size, 0].max)].compact
                else
                  suffix.take(right.size - (index - left.size))
                end
        parts.flat_map { CollectionFlow.ends(_1) }.each do |source|
          case target
          when Prism::LocalVariableTargetNode, Prism::InstanceVariableTargetNode
            copy_sources(target.name.to_s, source, pairs)
          when Prism::MultiTargetNode
            parallel_copies(target, source, pairs)
          end
        end
      end
    end

    # A bare call may read the variable of its name. Match top, top()
    # and self.top with @top. A local is distinct even in a short hash.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def self.read_name(node)
      case node
      when Prism::ParenthesesNode
        return read_name(node.body) if node.body
      when Prism::StatementsNode
        return read_name(node.body.last) unless node.body.empty?
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        return node.name.to_s
      end
      return "@#{node.name}" if node.is_a?(Prism::CallNode) && node.arguments.nil? && !node.block && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      node.slice
    end

    # In x&.size and 1 and y the checkers can lose nil from the local
    # even when y does not leave. A literal boolean or nil in the middle
    # keeps both paths, as does a read of an instance variable.
    # @rbs node: Prism::AndNode
    #: (Prism::AndNode) -> bool
    def self.chain?(node)
      inner = conjunction(node.left) or return false
      case inner.right
      when Prism::TrueNode, Prism::FalseNode, Prism::NilNode then false
      else safe_receivers(inner.left).any? { _1.match?(/\A[[:lower:]_][[:alnum:]_]*\z/) }
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::AndNode?
    def self.conjunction(node)
      case node
      when Prism::ParenthesesNode then conjunction(node.body)
      when Prism::StatementsNode then conjunction(node.body.last)
      when Prism::AndNode then node
      end
    end

    # What the safe calls that a value ends with are on, as written.
    # @rbs node: Prism::Node?
    # @rbs safe: bool -- whether a safe call stands around the node
    #: (Prism::Node?, ?bool) -> Array[String]
    def self.safe_receivers(node, safe = false)
      case node
      when Prism::AndNode
        safe_receivers(node.left, safe) + safe_receivers(node.right, safe)
      when Prism::ParenthesesNode
        safe_receivers(node.body, safe)
      when Prism::StatementsNode then safe_receivers(node.body.last, safe)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then safe_receivers(node.value, safe)
      when Prism::CallNode
        on = node.receiver or return []
        safe ||= node.safe_navigation?
        found = safe_receivers(on, safe)
        safe ? [read_name(on), *found] : found
      else safe && node ? [read_name(node)] : []
      end
    end

    # Whether a value is an exit written out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.leaves?(node)
      case node
      when Prism::AndNode, Prism::OrNode then leaves?(node.right)
      when Prism::IfNode then leaves?(node.statements) && leaves?(node.subsequent)
      when Prism::UnlessNode then leaves?(node.statements) && leaves?(node.else_clause)
      when Prism::CaseNode then leaves?(node.else_clause) && node.conditions.all? { leaves?(_1) }
      when Prism::WhenNode, Prism::ElseNode then leaves?(node.statements)
      when Prism::RescueModifierNode then leaves?(node.expression) && leaves?(node.rescue_expression)
      when Prism::BeginNode then leaves?(node.statements)
      when Prism::ParenthesesNode then leaves?(node.body)
      when Prism::StatementsNode then leaves?(node.body.last)
      when Prism::CallNode then STOPS.include?(node.name)
      else EXITS.any? { node.is_a?(_1) }
      end
    end

    # What a call holds of the forms, for the reason.
    # @rbs call: Prism::Node
    #: (Prism::Node) -> String?
    def self.misread(call)
      return unless call.is_a?(Prism::CallNode) || call.is_a?(Prism::SuperNode) || call.is_a?(Prism::ForwardingSuperNode)

      block = call.block
      case block
      when Prism::BlockNode
        list = listed(block.parameters) or return
        count = [list.requireds, list.optionals, list.posts].sum(&:size) + (list.rest ? 1 : 0)
        return "it holds a block that takes the first of one value" if count == 1 && first_alone?(list.requireds.first)
        return if call.is_a?(Prism::CallNode) && STRICT.include?(call.name)

        return "it holds a block with a default beside another parameter" if list.optionals.any? && count > 1

        "it holds a block with one parameter beside keywords" if count == 1 && list.rest.nil? && (list.keywords.any? || list.keyword_rest)
      when Prism::BlockArgumentNode
        "it passes a lambda as a block" if takes_values?(block.expression)
      end
    end

    # Whether a parameter is a name alone in parentheses, `(key)`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.first_alone?(node)
      return false unless node.is_a?(Prism::MultiTargetNode) && node.rights.empty? && !node.rest.is_a?(Prism::SplatNode)

      node.lefts.one?
    end

    # The places of the multiple assignments whose value something may take,
    # but those of an Array written there, which is that value. Each with
    # whether it is only what a def ends with.
    # @rbs node: Prism::Node
    # @rbs used: bool -- whether something may take the node's value
    # @rbs ends: bool -- whether that is only the end of a def
    # @rbs found: Hash[Integer, bool]
    #: (Prism::Node, ?bool, ?bool, ?Hash[Integer, bool]) -> Hash[Integer, bool]
    def self.taken(node, used = false, ends = false, found = {})
      node.compact_child_nodes.each do |child|
        case node
        when Prism::StatementsNode then taken(child, used && child.equal?(node.body.last), ends, found)
        when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode
          asked = child.equal?(node.predicate)
          taken(child, asked || (used && !node.is_a?(Prism::WhileNode) && !node.is_a?(Prism::UntilNode)), ends && !asked, found)
        when Prism::ElseNode, Prism::BeginNode, Prism::RescueNode, Prism::WhenNode, Prism::InNode, Prism::ParenthesesNode, Prism::BlockNode then taken(child, used, ends, found)
        when Prism::ProgramNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::EnsureNode then taken(child, false, false, found)
        when Prism::DefNode then taken(child, node.name != :initialize && !node.name.end_with?("="), true, found)
        when Prism::CallNode then taken(child, !child.equal?(node.block) || !DROPS.include?(node.name), false, found)
        else taken(child, true, false, found)
        end
      end
      found[node.location.start_offset] = ends if used && node.is_a?(Prism::MultiWriteNode) && !node.value.is_a?(Prism::ArrayNode)
      found
    end

    # Whether a call passes one value that is no literal Hash. `Hash[*list]`
    # may pass one too.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.one_value?(call)
      arguments = call.arguments&.arguments || []
      only = arguments.first
      arguments.size == 1 && !(only.is_a?(Prism::HashNode) || only.is_a?(Prism::KeywordHashNode))
    end

    # Whether an expression is a lambda written there with a parameter.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.takes_values?(node)
      case node
      when Prism::ParenthesesNode, Prism::StatementsNode then node.compact_child_nodes.any? { takes_values?(_1) }
      when Prism::LambdaNode then !node.parameters.nil?
      when Prism::CallNode
        made = node.block
        node.name == :lambda && made.is_a?(Prism::BlockNode) && !made.parameters.nil?
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::ParametersNode?
    def self.listed(node) = node.is_a?(Prism::BlockParametersNode) ? node.parameters : nil

    private_class_method :left_behind, :conjunction, :safe_receivers, :leaves?, :misread, :first_alone?, :whole, :list?, :taken, :one_value?, :takes_values?, :listed
  end
end
