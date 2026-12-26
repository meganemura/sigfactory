# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "controller_reach"
require_relative "trees"

module Sigfactory
  # Pure: the texts of the app and a call of `render` in, whether it runs a
  # `render` that a class of the app writes and not a controller's, out, as in
  # `Presentation.new(message).render`. ViewVariables leaves such a call out
  # of the renders that run a page. What that `render` runs in turn stands in
  # a text too and is looked at there.
  #
  # It lists what shows it. The receiver is `Name.new(...)`, and the path
  # written there leads to a class statement of the texts. Every class
  # statement of that last name writes `render` itself, with no `super`, and
  # holds nothing else but defs, constants, and the calls of PLAIN. Its defs
  # neither hand the object on nor change what it answers. No text
  # uses the name for anything but such a statement, a superclass, or a call
  # of `new`, since any other use may give the class or its objects another
  # method, and none holds it as a string or a symbol, or gives `new` another
  # body for every class.
  #
  # It knows Prism and nothing of the facts, the checker, or files.
  class OwnRenders
    # What a class body may call. None changes what `new` or `render` gives,
    # as long as its arguments do not name them.
    PLAIN = %i[attr_reader attr_writer attr_accessor private public protected private_constant delegate].freeze #: Array[Symbol]
    # The names that a class body may give to no call.
    NAMES = %w[render new initialize allocate].freeze #: Array[String]
    # The calls that give a method the name they are handed.
    DEFINERS = %i[define_method define_singleton_method alias_method attr_reader attr_accessor attr def_delegator def_delegators
                  def_instance_delegator def_instance_delegators instance_delegate delegate send public_send __send__].freeze #: Array[Symbol]
    # The classes of Rails whose objects render a page. The class statements
    # of the app say nothing of one that is reached under the same name.
    PAGES = %w[Base Metal API Renderer AbstractRenderer TemplateRenderer PartialRenderer CollectionRenderer ObjectRenderer StreamingTemplateRenderer
               Template].freeze #: Array[String]
    # What a def of the class may not call on self, since it gives the object
    # on or another method: those of ControllerReach, and the definers.
    CHANGES = (ControllerReach::GIVES + ControllerReach::ODD + ControllerReach::EVALS + ControllerReach::MIXES +
      %w[singleton_class class define_singleton_method instance_variable_set initialize_copy]).to_set.freeze #: Set[String]
    # The classes and modules whose methods every class has.
    ROOTS = %w[Class Module Object Kernel BasicObject].freeze #: Array[String]

    # @rbs @texts: Hash[String, String]
    # @rbs @shown: Hash[String, Set[String]]
    # @rbs @new: bool?
    # @rbs @spaces: Set[String]?

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
      @shown = {} #: Hash[String, Set[String]]
      @new = nil
    end

    # @rbs path: String -- the text that holds the call
    # @rbs call: Prism::CallNode
    #: (String, Prism::CallNode) -> bool
    def own?(path, call)
      made = call.receiver
      return false unless call.name == :render && made.is_a?(Prism::CallNode) && made.name == :new && !made.block.is_a?(Prism::BlockArgumentNode)

      name = OwnRenders.last_name(made.receiver)
      return false if name.nil? || PAGES.include?(name)

      held = @shown.fetch(name) { @shown[name] = plain_new? ? shown(name) : Set.new }
      return false if held.empty?

      reached = reached(@texts.fetch(path, ""), call, made.receiver&.slice.to_s)
      !reached.nil? && held.include?(reached)
    end

    # The full name of a class or a module opened in the space.
    # @rbs space: String?
    # @rbs written: String
    #: (String?, String) -> String
    def self.full(space, written)
      return written.delete_prefix("::") if space.nil? || written.start_with?("::")

      "#{space}::#{written}"
    end

    # The last part of a constant's name, when the node is one.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.last_name(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode then node.name&.to_s if node.parent.nil? || last_name(node.parent)
      end
    end

    private

    # The full name of the class that the path means at the call, or nil
    # where a class or a module that no text shows may hold the name: Ruby
    # asks the ones written around the call, then what the innermost of them
    # inherits from and mixes in, and the top last.
    # @rbs text: String
    # @rbs call: Prism::CallNode
    # @rbs written: String
    #: (String, Prism::CallNode, String) -> String?
    def reached(text, call, written)
      return written.delete_prefix("::") if written.start_with?("::")

      around = [] #: Array[Prism::ClassNode | Prism::ModuleNode]
      offset = call.location.start_offset
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        return nil if node.is_a?(Prism::SingletonClassNode)

        around << node if (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)) && offset >= (node.body&.location&.start_offset || offset + 1)
        pending = node.compact_child_nodes.select { |each| each.location.start_offset <= offset && offset < each.location.end_offset }
      end
      return written if around.empty?

      names = around.map { _1.constant_path.slice }
      return nil if names.any? { _1.start_with?("::") }

      first = written[/\A\w+/]
      (names.size - 1).downto(0) do |at|
        space = names[0..at].to_a.join("::")
        return "#{space}::#{written}" if spaces.include?("#{space}::#{first}")
      end
      inner = around.last
      return nil if inner.is_a?(Prism::ClassNode) && inner.superclass

      holds_mixin?(inner) ? nil : written
    end

    # The full name of each class and module that the texts open.
    #: () -> Set[String]
    def spaces
      @spaces ||= @texts.each_value.with_object(Set.new) do |text, found|
        pending = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
        while (pair = pending.pop)
          node, space = pair
          if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            space = OwnRenders.full(space, node.constant_path.slice)
            found << space
          end
          node.compact_child_nodes.each { pending << [_1, space] }
        end
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def holds_mixin?(node)
      pending = [node].compact #: Array[Prism::Node]
      while (part = pending.pop)
        return true if part.is_a?(Prism::CallNode) && ControllerReach::MIXES.include?(part.name.to_s)

        pending.concat(part.compact_child_nodes)
      end
      false
    end

    # The full names of the classes with that last name, or none where a
    # text uses the name in a way that is not known.
    # @rbs name: String
    #: (String) -> Set[String]
    def shown(name)
      bodies = [] #: Array[[Prism::ClassNode, String]]
      @texts.each_value do |text|
        next unless text.b.include?(name.b)

        tree = Trees.parse(text)
        return Set.new unless tree.success? && used?(tree.value, name, bodies)
      end
      bodies.all? { |node, _| writes_render?(node) } ? bodies.to_set(&:last) : Set.new
    end

    # Whether every use of the name below the node is one that this file
    # knows. It keeps the class statements of the name.
    # @rbs root: Prism::Node
    # @rbs name: String
    # @rbs bodies: Array[[Prism::ClassNode, String]]
    #: (Prism::Node, String, Array[[Prism::ClassNode, String]]) -> bool
    def used?(root, name, bodies)
      pending = [[root, nil]] #: Array[[Prism::Node, String?]]
      while (pair = pending.pop)
        node, space = pair
        known = [] #: Array[Prism::Node?]
        space = OwnRenders.full(space, node.constant_path.slice) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        case node
        when Prism::ClassNode
          bodies << [node, space.to_s] if node.name.to_s == name
          known = [node.constant_path, node.superclass]
        when Prism::CallNode
          known = [node.receiver] if node.name == :new
        when Prism::StringNode, Prism::XStringNode, Prism::SymbolNode
          return false if node.unescaped.b.include?(name.b)
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode,
             Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ModuleNode
          return false if node.name.to_s == name
        end
        node.compact_child_nodes.each do |each|
          # The name's own parts, such as the module it stands in, are read on.
          if known.any? { _1.equal?(each) } && OwnRenders.last_name(each) == name
            each.compact_child_nodes.each { pending << [_1, space] }
          else
            pending << [each, space]
          end
        end
      end
      true
    end

    # @rbs node: Prism::ClassNode
    #: (Prism::ClassNode) -> bool
    def writes_render?(node)
      return false if node.superclass

      body = node.body
      return false unless body.is_a?(Prism::StatementsNode)

      statements = body.body.flat_map { |each| kept(each) }
      renders = statements.select { _1.is_a?(Prism::DefNode) && _1.name == :render }
      # One that answers any name may send the call on, past a private render.
      return false if statements.any? { _1.is_a?(Prism::DefNode) && _1.name == :method_missing }

      statements.all? { plain?(_1) } && !renders.empty? && renders.none? { holds?(_1, Prism::ForwardingSuperNode, Prism::SuperNode) }
    end

    # The statement, or the def that `private def name` holds.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def kept(node)
      return [node] unless node.is_a?(Prism::CallNode) && %i[private public protected].include?(node.name) && node.receiver.nil?

      given = node.arguments&.arguments || []
      given.grep(Prism::DefNode) + (given.any?(Prism::DefNode) ? [] : [node])
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def plain?(node)
      case node
      when Prism::DefNode then node.receiver.nil? && !holds?(node, Prism::DefNode, Prism::SingletonClassNode, but: node) && keeps_self?(node)
      when Prism::ConstantWriteNode then !holds?(node, Prism::CallNode, but: nil) || node.value.is_a?(Prism::CallNode) && frozen?(node.value)
      when Prism::CallNode
        node.receiver.nil? && node.block.nil? && PLAIN.include?(node.name) &&
          (node.arguments&.arguments || []).none? { |each| names?(each) }
      else false
      end
    end

    # Whether the def leaves the object as the class makes it: it calls none
    # of CHANGES on self, and writes `self` as nothing but a receiver.
    # @rbs root: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def keeps_self?(root)
      pending = [root] #: Array[Prism::Node]
      while (node = pending.pop)
        return false if node.is_a?(Prism::SelfNode)

        own = node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) #: bool
        return false if own && node.is_a?(Prism::CallNode) && CHANGES.include?(node.name.to_s)

        pending.concat(node.compact_child_nodes.reject { own && _1.is_a?(Prism::SelfNode) })
      end
      true
    end

    # A literal that is frozen, `%w[a b].freeze`.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def frozen?(node)
      literal = node.receiver
      node.name == :freeze && !literal.nil? && !holds?(literal, Prism::CallNode, but: nil)
    end

    # Whether an argument may give one of NAMES to a macro: it spells one, or
    # it is no literal.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def names?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then NAMES.include?(node.unescaped.delete_suffix("="))
      when Prism::KeywordHashNode then node.elements.any? { !_1.is_a?(Prism::AssocNode) || _1.key.slice != "to:" && _1.key.slice != "allow_nil:" }
      else true
      end
    end

    # @rbs root: Prism::Node
    # @rbs *kinds: singleton(Prism::Node)
    # @rbs but: Prism::Node?
    #: (Prism::Node, *singleton(Prism::Node), ?but: Prism::Node?) -> bool
    def holds?(root, *kinds, but: nil)
      pending = [root] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if !node.equal?(but) && kinds.any? { node.is_a?(_1) }

        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # Whether no text gives `new` a body that every class would have. A
    # `def new` in a class of its own is an action or a factory of that class.
    #: () -> bool
    def plain_new?
      found = @new
      return found unless found.nil?

      @new = @texts.each_value.all? do |text|
        next true unless text.b.match?(/\bnew\b/n) && text.b.match?(/def\s+(?:[\w:]+\.)?new\b|\balias|define|delegat|\battr|send/n)

        tree = Trees.parse(text)
        tree.success? && !gives_new?(tree.value, false)
      end
    end

    # @rbs node: Prism::Node
    # @rbs own: bool -- whether the node stands in a class that is none of ROOTS
    #: (Prism::Node, bool) -> bool
    def gives_new?(node, own)
      case node
      when Prism::ClassNode
        own = !ROOTS.include?(node.name.to_s)
      when Prism::ModuleNode then own = false
      when Prism::DefNode
        return true if node.name == :new && (!own || !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)))
      when Prism::AliasMethodNode
        return true if !own && node.new_name.slice.delete_prefix(":") == "new"
      when Prism::CallNode
        own &&= node.receiver.nil?
        return true if !own && DEFINERS.include?(node.name) && (node.arguments&.arguments || []).any? { new_name?(_1) }
      end
      node.compact_child_nodes.any? { gives_new?(_1, own) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def new_name?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.b == "new"
  end
end
