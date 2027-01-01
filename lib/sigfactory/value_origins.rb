# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Where a value with no type comes from, in a few words: the expression
  # that gives it and the line it stands on. It is pure: the app's texts and
  # the decisions of the last run in, a sentence out, nil where it cannot
  # say. It knows Prism and nothing of files or the checker.
  #
  # It starts from the reason sigfactory gave, which names one line, and goes
  # on from name to name only where the text leaves one answer: a local with
  # one write, a variable or a method of the same class that has no type
  # itself. A wrong origin misleads whoever trusts it, so it stops at the
  # last thing that is sure, and never picks between two.
  class ValueOrigins
    # How many names it follows. A longer way is no help to a reader.
    STEPS = 6 #: Integer

    # How much of an expression is shown.
    SHOWN = 70 #: Integer

    # A reason that names the line a value came in on.
    PASSED = /the value passed at (\S+):(\d+) is untyped/ #: Regexp
    WRITTEN = /the value written at (\S+):(\d+) is untyped/ #: Regexp
    ENDS = /\A(?:the value its body ends with|a value it returns) \(`.*`\) is untyped(?: because the (?:result of|receiver) `([^`]*)` on line (\d+) is untyped)? \(the def at (\S+):(\d+)\)/m #: Regexp
    READER = /\Ait is Ruby's attribute reader of (@\w+), which stays untyped: / #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @parameters: Hash[[String, String, String], String]
    # @rbs @methods: Hash[[String, String], String]
    # @rbs @variables: Hash[[String, String], String]
    # @rbs @defs: Hash[[String, String], Prism::DefNode]?
    # @rbs @nodes: Hash[String, Hash[Integer, Array[[Prism::Node, Prism::DefNode?, String]]]]

    # @rbs texts: Hash[String, String]
    # @rbs decisions: Results::Decisions
    #: (Hash[String, String], Results::Decisions) -> void
    def initialize(texts, decisions)
      @texts = texts
      @parameters = decisions.parameters.reject(&:type).to_h { [[_1.owner, _1.method, _1.parameter.to_s], _1.reason.to_s] }
      @methods = decisions.methods.reject(&:type).to_h { [[_1.owner, "#{"self." if _1.singleton}#{_1.name}"], _1.reason.to_s] }
      @variables = decisions.variables.reject(&:type).to_h { [[_1.owner, _1.name], _1.reason.to_s] }
      @nodes = {}
      @defs = nil
    end

    # @rbs owner: String
    # @rbs method: String
    # @rbs name: String
    #: (String, String, String) -> String?
    def parameter(owner, method, name)
      reason = @parameters[[owner, method, name]] and said(reason, [:parameter, owner, method, name], [])
    end

    # @rbs owner: String
    # @rbs method: String
    #: (String, String) -> String?
    def result(owner, method)
      reason = @methods[[owner, method]] and said(reason, [:method, owner, method, ""], [])
    end

    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> String?
    def variable(owner, name)
      reason = @variables[[owner, name]] and said(reason, [:variable, owner, name, ""], [])
    end

    private

    # @rbs!
    #   type place = [Symbol, String, String, String]

    # @rbs reason: String
    # @rbs place: place
    # @rbs seen: Array[place]
    #: (String, place, Array[place]) -> String?
    def said(reason, place, seen)
      return nil if seen.include?(place) || seen.size > STEPS

      seen += [place]
      if (reader = READER.match(reason))
        return said(reader.post_match, [:variable, place[1], reader[1].to_s, ""], seen)
      end
      if (at = PASSED.match(reason))
        path, line = at[1].to_s, at[2].to_i
        value = passed(path, line, place) and return from(path, value, seen)
        return "from the call at #{path}:#{line}"
      end
      if (at = WRITTEN.match(reason))
        path, line = at[1].to_s, at[2].to_i
        value = written(path, line, place[2]) and return from(path, value, seen)
        return "from the write at #{path}:#{line}"
      end
      if (at = ENDS.match(reason))
        path = at[3].to_s
        whole = ended(path, at[4].to_i) or return nil
        return from(path, whole, seen) if flat(whole.slice).size <= SHOWN

        # A part of a long body did not give the whole value.
        part = at[1] && named_part(path, at[1].to_s, at[2].to_i) or return nil
        return "made with `#{shown(part)}` (#{path}:#{part.location.start_line})"
      end
      "not known: #{reason.sub(/,? so sigfactory leaves .*\z/m, "").sub(/ \(the def at \S+\)\z/, "")}"
    end

    # The value itself, or what the names in it lead to.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs seen: Array[place]
    #: (String, Prism::Node, Array[place]) -> String
    def from(path, node, seen)
      line = node.location.start_line
      # A name alone says nothing to whoever does not have the line at hand.
      further(path, node, seen) || (bare?(node) ? "from #{path}:#{line}" : "from `#{shown(node)}` (#{path}:#{line})")
    end

    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs seen: Array[place]
    #: (String, Prism::Node, Array[place]) -> String?
    def further(path, node, seen)
      _, inside, owner = nodes(path).fetch(node.location.start_line, []).find { _1[0].equal?(node) } || nil
      return nil unless owner

      singleton = "self." if inside&.receiver
      case node
      when Prism::ParenthesesNode
        body = node.body
        only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
        only && from(path, only, seen)
      when Prism::LocalVariableReadNode
        return nil unless inside

        writes = named(inside, node.name)
        if writes.empty?
          method = "#{singleton}#{inside.name}"
          reason = @parameters[[owner, method, node.name.to_s]] and said(reason, [:parameter, owner, method, node.name.to_s], seen)
        elsif writes.one? && (write = writes.first).is_a?(Prism::LocalVariableWriteNode) && !parameter?(inside, node.name) && seen.size <= STEPS
          place = [:local, owner, inside.name.to_s, node.name.to_s] #: place
          from(path, write.value, seen + [place])
        end
      when Prism::InstanceVariableReadNode
        reason = @variables[[owner, node.name.to_s]] and said(reason, [:variable, owner, node.name.to_s, ""], seen)
      when Prism::CallNode
        return nil unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

        method = "#{singleton}#{node.name}"
        reason = @methods[[owner, method]] and said(reason, [:method, owner, method, ""], seen)
      end
    end

    # The argument that the one call on the line hands to the parameter.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs place: place
    #: (String, Integer, place) -> Prism::Node?
    def passed(path, line, place)
      _, owner, method, name = place
      wanted = method == "initialize" ? "new" : method.delete_prefix("self.")
      calls = nodes(path).fetch(line, []).map(&:first).grep(Prism::CallNode).select { _1.name.to_s == wanted }
      call = calls.first
      return nil unless call && calls.one?

      arguments = call.arguments&.arguments || [] #: Array[Prism::Node]
      last = arguments.last
      keywords = last.is_a?(Prism::KeywordHashNode) ? last.elements : [] #: Array[Prism::Node]
      by_name = (_ = keywords.grep(Prism::AssocNode)).find { (key = _1.key).is_a?(Prism::SymbolNode) && key.unescaped == name }
      return by_name.value if by_name

      positions = positional(owner, method) or return nil
      at = positions.index(name) or return nil
      before = arguments.first(at + 1)
      return nil if before.size <= at || before.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      before[at]
    end

    # The names of the positional parameters, where each argument goes to the
    # one at its place: a method with required ones behind optional ones
    # fills them in another order.
    # @rbs owner: String
    # @rbs method: String
    #: (String, String) -> Array[String]?
    def positional(owner, method)
      # The texts say what the def takes; one name may stand in several.
      found = defs[[owner, method]] or return nil
      parameters = found.parameters or return nil
      return nil unless parameters.posts.empty?

      (parameters.requireds + parameters.optionals).map { _1.respond_to?(:name) ? (_ = _1).name.to_s : "" }
    end

    #: () -> Hash[[String, String], Prism::DefNode]
    def defs
      kept = @defs and return kept

      found = {} #: Hash[[String, String], Prism::DefNode]
      @texts.each_value { |text| PatchedSignatures.walk(Trees.of(text).value, "", false) { |owner, name, node| found[[owner, name]] = node } }
      @defs = found
    end

    # The value of the one write of the variable that stands on the line. A
    # reason names the line the value ends on.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs name: String
    #: (String, Integer, String) -> Prism::Node?
    def written(path, line, name)
      writes = nodes(path).each_value.flat_map { |held| held.map(&:first) }.select do |node|
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
          node.name.to_s == name.delete_prefix("self.") && node.location.start_line <= line && node.location.end_line >= line
        end
      end
      write = writes.first
      write.value if writes.one? && (write.is_a?(Prism::InstanceVariableWriteNode) || write.is_a?(Prism::InstanceVariableOrWriteNode))
    end

    # What the body of the def on the line ends with.
    # @rbs path: String
    # @rbs line: Integer
    #: (String, Integer) -> Prism::Node?
    def ended(path, line)
      defined = nodes(path).fetch(line, []).map(&:first).grep(Prism::DefNode)
      body = defined.first&.body if defined.one?
      body.is_a?(Prism::StatementsNode) ? body.body.last : nil
    end

    # The expression that a reason about a body quotes, with the call on it.
    # @rbs path: String
    # @rbs quoted: String
    # @rbs line: Integer
    #: (String, String, Integer) -> Prism::Node?
    def named_part(path, quoted, line)
      # A call may start on an earlier line than its name.
      calls = nodes(path).each_value.flat_map { |held| held.map(&:first) }.select { _1.is_a?(Prism::CallNode) && _1.location.start_line <= line && _1.location.end_line >= line } #: Array[untyped]
      found = calls.select { (receiver = _1.receiver) && flat(receiver.slice) == quoted }
      found = calls.select { flat(_1.slice) == quoted || (_1.name.to_s == quoted && _1.message_loc&.start_line == line) } if found.empty?
      found.first if found.one?
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def bare?(node)
      node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode) || node.is_a?(Prism::ItLocalVariableReadNode) ||
        (node.is_a?(Prism::CallNode) && node.receiver.nil? && node.arguments.nil? && node.block.nil?)
    end

    # @rbs scope: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> Array[Prism::Node]
    def named(scope, name)
      found = [] #: Array[Prism::Node]
      queue = [scope.body].compact #: Array[Prism::Node]
      while (node = queue.shift)
        # Every node that names the local and does not read it may write it: a
        # write, a target, a parameter of a block.
        found << node if node.respond_to?(:name) && (_ = node).name == name && !node.is_a?(Prism::LocalVariableReadNode) && !node.is_a?(Prism::CallNode)
        queue.concat(node.compact_child_nodes)
      end
      found
    end

    # @rbs scope: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> bool
    def parameter?(scope, name)
      scope.parameters&.compact_child_nodes&.any? { _1.respond_to?(:name) && (_ = _1).name == name } || false
    end

    # The nodes of a text by the line they start on, each with the def around
    # it and the class or module of that.
    # @rbs path: String
    #: (String) -> Hash[Integer, Array[[Prism::Node, Prism::DefNode?, String]]]
    def nodes(path)
      kept = @nodes[path] and return kept

      found = {} #: Hash[Integer, Array[[Prism::Node, Prism::DefNode?, String]]]
      if (text = @texts[path])
        PatchedSignatures.walk(Trees.of(text).value, "", false) do |owner, _, node|
          queue = [node] #: Array[Prism::Node]
          while (one = queue.shift)
            (found[one.location.start_line] ||= []) << [one, node, owner]
            queue.concat(one.compact_child_nodes)
          end
        end
      end
      @nodes[path] = found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def shown(node)
      text = flat(node.slice)
      text.size > SHOWN ? "#{text[0, SHOWN - 1]}…" : text
    end

    # @rbs text: String
    #: (String) -> String
    def flat(text) = text.gsub(/\s+/, " ").strip
  end
end
