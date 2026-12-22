# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Where a Ruby text writes the params of a Grape endpoint, or hands the
  # params object to code that may. Grape converts the params after the
  # before filters and right before the endpoint's block, so a type of
  # `params[:key]` stands where no code between that and the read writes
  # the key.
  #
  # It lists the reads that hand back a value or a new object and takes
  # every other use of `params` for a write, since the ways to write a Hash
  # have no end: `params.itself`, `params.tap`, and `other = params` give
  # the same object. A write that names its key in the text counts for that
  # key alone.
  #
  # Knows Prism and nothing of Grape's objects or files: a text and lines
  # in, keys out. Endpoints asks it, inside the app.
  class EndpointParams
    # The key of a write whose text names none: it may be any.
    ANY = "*" #: String

    # The calls on params that change nothing and give a value it holds, a
    # new object, or true or false. HashWithIndifferentAccess#to_hash and
    # #dup copy it. A value it holds may be a Hash of its own, whose keys
    # have no type here.
    READS = %i[
      [] fetch dig values_at slice except key? has_key? include? member? keys size length count
      empty? any? none? blank? present? to_h to_hash dup inspect to_s to_json as_json == !=
      select filter reject map flat_map filter_map to_a sort_by sum merge compact transform_values
    ].freeze #: Array[Symbol]

    # The calls that name in their first argument the one key they write.
    KEY_WRITES = %i[[]= store delete].freeze #: Array[Symbol]

    # The statements of a Grape API whose block is an endpoint's own.
    ROUTES = %i[get post put patch delete head options route].freeze #: Array[Symbol]

    # The variables Grape::Endpoint and Grape::Request keep params in.
    VARIABLES = %i[@params @request @env].freeze #: Array[Symbol]

    # @rbs @text: String
    # @rbs @root: Prism::Node?
    # @rbs @opening: Hash[Integer, Array[Prism::Node]]?
    # @rbs @routes: Set[Integer]?
    # @rbs @writes: Hash[Integer, Hash[String, Integer]]

    # @rbs text: String
    #: (String) -> void
    def initialize(text)
      @text = text
      @writes = {}
    end

    # The keys written in the def or the blocks that open on the line, with
    # the line of each write. A text that Ruby refuses, or a line with no
    # code that opens there, may write any key.
    # @rbs line: Integer
    #: (Integer) -> Hash[String, Integer]
    def writes(line)
      @writes[line] ||= begin
        opened = opening[line] || []
        found = opened.map { |node| EndpointParams.found(node) { |receiver| receiver.nil? || receiver.is_a?(Prism::SelfNode) } }
        found.empty? ? { ANY => line } : found.reduce { |all, keys| all.merge(keys) { |_, one, other| [one, other].min } }
      end
    end

    # The keys the text writes on the params of another object, as
    # `endpoint.params[:id] = 1` does: a service, an entity, or a
    # subscriber that was handed the endpoint or its request.
    #: () -> Hash[String, Integer]
    def writes_on_others
      tree = @text.include?(".params") ? root : nil
      return {} unless tree

      EndpointParams.found(tree) { |receiver| receiver && !receiver.is_a?(Prism::SelfNode) }
    end

    # Whether the line opens the literal block of a route, and nothing else:
    # a block handed as `&block` can run on another object too.
    # @rbs line: Integer
    #: (Integer) -> bool
    def route?(line)
      routes.include?(line) && opening.fetch(line).one?
    end

    # The writes in a node, of the calls of params whose receiver the block
    # takes.
    # @rbs node: Prism::Node
    # @rbs &takes: (Prism::Node?) -> boolish
    #: (Prism::Node) { (Prism::Node?) -> boolish } -> Hash[String, Integer]
    def self.found(node, &takes)
      keys = {} #: Hash[String, Integer]
      all = nodes(node)
      read = all.filter_map { _1.arguments if _1.is_a?(Prism::CallNode) && copies?(_1) }
      all.each do |parent|
        line = parent.location.start_line
        case parent
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          keys[ANY] ||= line if VARIABLES.include?(parent.name) && takes.call(nil)
        end
        parent.compact_child_nodes.each do |child|
          next unless child.is_a?(Prism::CallNode) && params?(child) && takes.call(child.receiver) && read.none? { _1.equal?(parent) }

          key = written(parent, child)
          keys[key] ||= line if key
        end
      end
      keys
    end

    # The key a use of params writes, ANY where it may write any, nil for a
    # read.
    # @rbs parent: Prism::Node
    # @rbs child: Prism::Node
    #: (Prism::Node, Prism::Node) -> String?
    def self.written(parent, child)
      case parent
      when Prism::CallNode
        return ANY unless child.equal?(parent.receiver)
        return nil if READS.include?(parent.name)

        KEY_WRITES.include?(parent.name) ? key(parent.arguments) : ANY
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        child.equal?(parent.receiver) ? key(parent.arguments) : ANY
      else ANY
      end
    end

    # Whether a call only reads the params it takes as an argument: Grape's
    # `declared(params)`, and the two classes whose new copies a Hash.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.copies?(call)
      return call.name == :declared if call.receiver.nil?

      call.name == :new && call.receiver.slice.match?(/\A(?:::)?(?:ActionController::Parameters|ActiveSupport::HashWithIndifferentAccess)\z/)
    end

    # @rbs arguments: Prism::ArgumentsNode?
    #: (Prism::ArgumentsNode?) -> String
    def self.key(arguments)
      first = arguments&.arguments&.first
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : ANY
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.params?(call) = call.name == :params && call.arguments.nil?

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes(node)
      found = [node] #: Array[Prism::Node]
      found.each { |inner| found.concat(inner.compact_child_nodes) }
      found
    end

    private

    # The lines that open the literal block of a statement of a route.
    #: () -> Set[Integer]
    def routes
      @routes ||= begin
        tree = root
        found = Set[] #: Set[Integer]
        none = [] #: Array[Prism::Node]
        (tree ? EndpointParams.nodes(tree) : none).each do |node|
          next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && ROUTES.include?(node.name)

          block = node.block
          found << block.location.start_line if block.is_a?(Prism::BlockNode)
        end
        found
      end
    end

    #: () -> Prism::Node?
    def root
      return @root if defined?(@root)

      parsed = Prism.parse(@text)
      @root = parsed.success? ? parsed.value : nil
    end

    # The outermost defs and blocks that open on each line.
    #: () -> Hash[Integer, Array[Prism::Node]]
    def opening
      @opening ||= begin
        found = Hash.new { |held, line| held[line] = [] } #: Hash[Integer, Array[Prism::Node]]
        within = [] #: Array[[Prism::Node?, Array[Integer]]]
        none = [] #: Array[Integer]
        within << [root, none]
        within.each do |node, above|
          next unless node

          if node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
            line = node.location.start_line
            found[line] << node unless above.include?(line)
            above += [line]
          end
          node.compact_child_nodes.each { within << [_1, above] }
        end
        found.to_h
      end
    end
  end
end
