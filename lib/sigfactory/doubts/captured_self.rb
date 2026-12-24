# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, two places where the checkers' word `self` may
  # mean another object than the one it was said of, out.
  #
  # - A local read in a block that runs on another self (names): with
  #   `me = self`, both checkers take `me` in `other.instance_eval { me }`
  #   for the type of `other`. Whether the local holds such a type is the
  #   checker's to say, so the caller asks it of each write (held?).
  # - A `return` in a block (returns): in `run { return self }`, nothing
  #   says on which object `run` runs its block. A block that writes self to
  #   a local from outside it (`x = self; run { x = self }; x`) is the same,
  #   so each such local is a capture too, by its writes in blocks.
  # - A copy of a class (copies): the checkers give `dup` and `clone` the
  #   type of their receiver, and the copy of a class is another class,
  #   whose objects are none of the first one's.
  #
  # It knows Prism and nothing of Steep, files, or Rails.
  module CapturedSelf
    # The methods whose signature in RBS gives their block another self. An
    # app's own signature may do so too: the caller names those.
    CHANGES = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method
                 refine shareable_proc shareable_lambda].to_set.freeze #: Set[Symbol]

    # The classes whose new or define runs its block on what it makes.
    MAKERS = %w[Class Module Struct Data].freeze #: Array[String]

    # The bodies with locals of their own.
    SCOPES = NextValues::SCOPES

    # The locals that such blocks of one def, or of one body around defs,
    # read: the line the scope opens on, the places of their plain writes,
    # whether one gets a value in another way, as a block's parameter does,
    # and the lines of the calls and instance variable writes in the scope.
    Capture = Data.define(
      :line, #: Integer
      :writes, #: Array[[Integer, Integer]]
      :given, #: bool
      :lines #: Set[Integer]
    )

    # A call that may give a copy of a class: the line its scope opens on,
    # its own line, whether the text alone says that it may (`dup` on the
    # self of a class, or the name as a symbol, whose receiver is not
    # known), whether self may be a class there, and the lines that carry a value in the scope.
    Copy = Data.define(
      :line, #: Integer
      :at, #: Integer
      :shown, #: bool
      :apart, #: bool
      :lines #: Set[Integer]
    )

    # captures has the scopes with such a local, returns the lines that the
    # defs with a `return` in a block open on, and copies the calls that may
    # copy a class.
    Found = Data.define(
      :captures, #: Array[Capture]
      :returns, #: Set[Integer]
      :copies #: Array[Copy]
    )

    # The methods that give a copy of their receiver.
    COPIES = %w[dup clone].freeze #: Array[String]

    # The classes of Ruby's own whose instance methods a class answers too.
    ABOVE = %w[Class Module Object Kernel BasicObject].freeze #: Array[String]

    # A type with a class among its values.
    CLASSES = /(?<![\w:@$.'"])(?:singleton\(|class\b(?!\?:|[!:\w])|(?:::)?(?:Class|Module)\b(?!::))/ #: Regexp

    # The word, where it stands for a type: not a key, a symbol, or a part
    # of a longer name.
    WORD = /(?<![\w:@$.'"])(?:self|instance|class)\b(?!\?:|[!:\w])/ #: Regexp

    # Whether a type says self, or the class or an instance of self.
    # @rbs type: String
    #: (String) -> bool
    def self.said?(type) = type.match?(WORD)

    # The type as another owner's signature has to say it: the class whose
    # object gives the value, in place of the word. nil where that is not
    # known, as in a type that also holds a text, which may spell the word.
    # @rbs type: String
    # @rbs klass: String
    #: (String, String) -> String?
    def self.copied(type, klass)
      return type unless said?(type)
      return if type.include?('"')

      copy = type.gsub(WORD) { |word| word == "self" ? klass : word }
      copy unless said?(copy)
    end

    # @rbs text: String
    # @rbs changes: Set[Symbol] -- the names of CHANGES, with the app's own
    #: (String, ?Set[Symbol]) -> Found
    def self.scan(text, changes = CHANGES)
      captures = [] #: Array[Capture]
      returns = Set.new #: Set[Integer]
      copies = [] #: Array[Copy]
      root = Trees.parse(text).value #: Prism::Node
      scopes = [root] #: Array[Prism::Node]
      instances = instance_defs(root)
      while (scope = scopes.shift)
        apart = !instances.include?(scope.location.start_offset)
        reads = Set.new #: Set[String]
        plain = {} #: Hash[String, Array[[Integer, Integer]]]
        given = Set.new #: Set[String]
        outer = {} #: Hash[String, Array[[Integer, Integer]]]
        copied = [] #: Array[[Integer, bool]]
        walk(scope, nil, [], changes, scopes) do |node, blocks|
          case node
          when Prism::ReturnNode then returns << scope.location.start_line if scope.is_a?(Prism::DefNode) && !blocks.empty?
          when Prism::LocalVariableReadNode
            # The block nearest to the read that changes self, and whether
            # the local is from outside it.
            depth = blocks.reverse.index(true)
            reads << node.name.to_s if depth && node.depth > depth
          when Prism::LocalVariableWriteNode
            place = [node.location.start_line, node.location.start_character_column] #: [Integer, Integer]
            (plain[node.name.to_s] ||= []) << place
            (outer[node.name.to_s] ||= []) << place if node.depth.positive?
          when Prism::CallNode
            own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            copied << [node.location.start_line, own && apart] if COPIES.include?(node.name.to_s)
          when Prism::SymbolNode, Prism::StringNode
            copied << [node.location.start_line, true] if COPIES.include?(node.unescaped)
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
            given << node.name.to_s
          when Prism::BlockParametersNode then given.merge(parameters(node))
          end
        end
        next if reads.empty? && outer.empty? && copied.empty?

        lines = Set.new #: Set[Integer]
        NextValues.carriers(scope, scope, lines)
        copied.each { |at, shown| copies << Copy.new(line: scope.location.start_line, at: at, shown: shown, apart: apart, lines: lines) }
        captures << Capture.new(line: scope.location.start_line, writes: outer.values.flatten(1), given: false, lines: lines) unless outer.empty?
        next if reads.empty?

        captures << Capture.new(line: scope.location.start_line, writes: reads.flat_map { plain.fetch(_1, []) }, given: reads.intersect?(given), lines: lines)
      end
      Found.new(captures: captures, returns: returns, copies: copies)
    end

    # Whether a local of the capture may hold a value whose type says self.
    # A write that the checker gives no type of holds no such type.
    # @rbs capture: Capture
    # @rbs types: Hash[[Integer, Integer], String] -- the type of each write of a local in the text
    #: (Capture, Hash[[Integer, Integer], String]) -> bool
    def self.held?(capture, types) = capture.given || capture.writes.any? { said?(types.fetch(_1, "untyped")) }

    # Whether the call may copy a class. The checker knows the receiver of a
    # call that it names, and a call on self has no type of its own there.
    # @rbs copy: Copy
    # @rbs types: Array[String?] -- the receiver's type of each call of COPIES on the line
    #: (Copy, Array[String?]) -> bool
    def self.class?(copy, types) = copy.shown || types.any? { |type| type && (type.match?(CLASSES) || (copy.apart && said?(type))) }

    # The offsets of the defs whose self is no class: an instance method in
    # the text of a class. A module may be extended into one.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.instance_defs(root)
      found = Set.new #: Set[Integer]
      queue = [[root, false]] #: Array[[Prism::Node, bool]]
      while (pair = queue.shift)
        node, held = pair
        case node
        when Prism::ClassNode then held = !ABOVE.include?(node.constant_path.slice.delete_prefix("::"))
        when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then held = false
        when Prism::DefNode
          found << node.location.start_offset if held && node.receiver.nil?
          held = false
        end
        node.compact_child_nodes.each { queue << [_1, held] }
      end
      found
    end
    private_class_method :instance_defs

    # Every node of a scope, with whether each block around it runs on
    # another self, outermost first. The scopes in it are put aside.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs blocks: Array[bool]
    # @rbs changes: Set[Symbol]
    # @rbs scopes: Array[Prism::Node]
    # @rbs handed: bool -- whether the node is in the arguments of a call that gives them another self
    # @rbs &found: (Prism::Node, Array[bool]) -> void
    #: (Prism::Node, Prism::Node?, Array[bool], Set[Symbol], Array[Prism::Node], ?bool) { (Prism::Node, Array[bool]) -> void } -> void
    def self.walk(node, parent, blocks, changes, scopes, handed = false, &found)
      found.call(node, blocks)
      inner = blocks
      if node.is_a?(Prism::BlockNode)
        inner = [*blocks, parent.is_a?(Prism::CallNode) && (changes.include?(parent.name) || makes?(parent))]
      elsif node.is_a?(Prism::LambdaNode)
        inner = [*blocks, handed]
      end
      handed = changes.include?(parent.name) if node.is_a?(Prism::ArgumentsNode) && parent.is_a?(Prism::CallNode)
      handed = false if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
      node.compact_child_nodes.each do |child|
        SCOPES.any? { child.is_a?(_1) } ? scopes << child : walk(child, node, inner, changes, scopes, handed, &found)
      end
    end
    private_class_method :walk

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.makes?(call) = %i[new define].include?(call.name) && MAKERS.include?(call.receiver&.slice.to_s.delete_prefix("::"))
    private_class_method :makes?

    # The names of a block's parameters, those it takes apart included.
    # @rbs node: Prism::BlockParametersNode
    #: (Prism::BlockParametersNode) -> Array[String]
    def self.parameters(node)
      found = [] #: Array[String]
      queue = node.compact_child_nodes
      while (each = queue.shift)
        queue.concat(each.compact_child_nodes)
        case each
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
          found << each.name.to_s
        end
      end
      found
    end
    private_class_method :parameters
  end
end
