# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose every way through the body ends in
  # a raise out, each with the methods of self that the ways end in instead.
  # A body may show it in several ways: each is one list of such methods,
  # empty where every way ends in a raise.
  # Such a def gives its caller no value, which `-> bot` says.
  #
  # It reads what one text decides (SIGFACTORY_BOT_RESULTS=1, off by
  # default). Whether `raise` is Kernel's for each object, whether another
  # def answers the call, and whether the methods named raise too, is the
  # caller's question (Workspace#with_bot).
  #
  # A wrong `bot` tells the checker that a caller stops, so a form this does
  # not know is left out: a def that rescues, jumps, or returns, and one that
  # can run a block of its caller, since `stop! { break 5 }` then gives 5.
  # It knows Prism and nothing of Steep or files.
  module BotResults
    # Kernel's two names of one method.
    RAISES = %w[raise fail].freeze #: Array[String]
    # The calls that leave a body by another way, or hand it the caller's
    # block or place.
    JUMPS = %w[throw catch callcc proc lambda binding eval instance_eval class_eval module_eval].freeze #: Array[String]

    STOPS = [
      Prism::RescueNode, Prism::RescueModifierNode, Prism::EnsureNode, Prism::RetryNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode,
      Prism::ReturnNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::BlockParameterNode, Prism::ForwardingParameterNode,
      Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
    ].freeze #: Array[singleton(Prism::Node)]

    # More lists than a def that a person reads has.
    MOST = 64 #: Integer

    # Each such def by the line it opens on, with its lists. Two defs on one line cannot be told apart,
    # so neither is given.
    # @rbs text: String
    #: (String) -> Hash[Integer, Array[Array[String]]]
    def self.of(text)
      defs = [] #: Array[Prism::DefNode]
      queue = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        defs << node if node.is_a?(Prism::DefNode)
      end
      defs.group_by { _1.location.start_line }.filter_map do |line, found|
        method = found.first
        next if method.nil? || found.size > 1 || held?(method) || abstract?(method)

        lists = ends(method.body).map { _1.uniq.sort }.uniq
        [line, lists] unless lists.empty?
      end.to_h
    end

    # The first and the last line of each def whose every way through the
    # body ends in a raise of its own, one that raises to say that a class
    # below answers included.
    # @rbs text: String
    #: (String) -> Array[[Integer, Integer]]
    def self.raising(text)
      return [] unless RAISES.any? { text.include?(_1) }

      found = [] #: Array[[Integer, Integer]]
      queue = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && !held?(node) && ends(node.body).include?([])

        found << [node.location.start_line, node.location.end_line]
      end
      found
    end

    # Whether the def raises to say that a class below answers.
    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.abstract?(method)
      queue = method.compact_child_nodes
      while (node = queue.shift)
        return true if (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.name == :NotImplementedError

        queue.concat(node.compact_child_nodes)
      end
      false
    end
    private_class_method :abstract?

    # Whether the def holds a form that may give its caller a value.
    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.held?(method)
      queue = method.compact_child_nodes
      while (node = queue.shift)
        return true if STOPS.any? { |stop| node.is_a?(stop) }
        return true if node.is_a?(Prism::CallNode) && (JUMPS.include?(node.name.to_s) || (node.name == :new && node.receiver&.slice.to_s.delete_prefix("::") == "Proc"))

        queue.concat(node.compact_child_nodes)
      end
      false
    end
    private_class_method :held?

    # The lists of methods of self that the ways through a node end in, and
    # none where one may go on.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Array[String]]
    def self.ends(node)
      case node
      when Prism::StatementsNode
        node.body.flat_map { ends(_1) }.first(MOST)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::BeginNode, Prism::ElseNode then ends(node.statements)
      when Prism::IfNode then every([node.statements, node.subsequent])
      when Prism::UnlessNode then every([node.statements, node.else_clause])
      when Prism::CaseNode then every([*node.conditions.map(&:statements), node.else_clause])
      when Prism::CallNode then call(node)
      else []
      end
    end
    private_class_method :ends

    # @rbs nodes: Array[Prism::Node?]
    #: (Array[Prism::Node?]) -> Array[Array[String]]
    def self.every(nodes)
      lists = [[]] #: Array[Array[String]]
      nodes.each do |node|
        more = ends(node)
        lists = lists.flat_map { |one| more.map { |other| one | other } }.uniq.first(MOST)
      end
      lists
    end
    private_class_method :every

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Array[String]]
    def self.call(node)
      name = node.name.to_s
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      return [] if !own || node.safe_navigation?
      return node.receiver.nil? && node.block.nil? ? [[]] : [] if RAISES.include?(name)

      name.match?(/\A[a-z_]\w*[?!]?\z/) ? [[name]] : []
    end
    private_class_method :call
  end
end
