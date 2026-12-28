# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Pure: the trees of the app's texts in, the names that a string of Ruby
  # there may give a method once it runs as a file, out. Code from outside the
  # app is taken to change no type (ClosedWorld::OUTSIDE), and a file that it
  # writes and then loads is no code from outside:
  #
  #   File.write(path, "class Order; def title = 1; end")
  #   load(path)
  #
  # It asks for the string alone and not for the way it takes to the file,
  # since a text has more ways to write a file than a reader can list. The
  # string may be put together from parts that are no Ruby by themselves
  # (`"class Order; " + "def title = 1; end"`), in one place or in many, so a
  # part that opens a class or starts a def counts too (FRAGMENT). Once there is
  # one, every other string that reads as a call may be another part of it.
  # It says what the texts show, and the premise carries the rest: code that a
  # program puts together in another way (`code.split("one").join("two")`)
  # is code that the texts do not hold as a whole. Not seen either: a keyword that no text spells whole (`"de" + name`), but for
  # parts that stand beside each other as literals.
  # A class that such a string opens may be any, so its names count on every
  # class: the methods it defines, calls, or spells, since a macro of the app
  # may define one by the name it is handed. Where it does more than that, as
  # with a variable that it writes, any name may be one of them.
  # It knows Prism and nothing of files.
  module WrittenCode
    # A word that each string it looks for holds.
    WORDS = /\b(?:class|module|def|define_\w+|undef_method|remove_method|alias_method|attr\w*|\w*eval|\w*exec|send|__send__|public_send|include|prepend|extend|refine|instance_variable_set|const_set)\b/ #: Regexp

    # The calls that change a class, or an object, that stands in front of
    # them. The main object has few of them itself, and `include` gives a
    # module to every object there.
    CHANGES = %i[
      define_method define_singleton_method undef_method remove_method alias_method attr attr_reader attr_writer attr_accessor
      class_eval module_eval instance_eval class_exec module_exec instance_exec send __send__ public_send include prepend extend refine
      instance_variable_set const_set
    ].freeze #: Array[Symbol]
    # The ones that need nothing in front of them.
    AT_THE_TOP = %i[include define_method eval using].freeze #: Array[Symbol]

    # What stands for a part of a string that the text does not give.
    PART = "zz_part" #: String
    # What a string of code may write besides a method.
    WRITES = [
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode,
      Prism::ClassVariableWriteNode, Prism::ClassVariableAndWriteNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::ClassVariableTargetNode,
      Prism::GlobalVariableWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableOperatorWriteNode, Prism::GlobalVariableTargetNode,
      Prism::ConstantWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode,
      Prism::ConstantPathWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathTargetNode,
      Prism::AliasGlobalVariableNode, Prism::SingletonClassNode, Prism::UndefNode, Prism::InterpolatedSymbolNode
    ].freeze #: Array[Class]

    # A name in a part of a string of code.
    NAME = '[A-Za-z_:][\w:]*' #: String
    # What a string that is no Ruby by itself holds where it is a part of code
    # that changes a class: a class or a module that opens on a line of its
    # own, a def, or a definer that is called. A sentence has the words
    # without the signs around them.
    FRAGMENT = /
      (?:\A|[;\n]|\bdo\b)\s*(?:class|module)\s+(?:(?:<<\s*)?#{NAME}(?:\s*<\s*#{NAME})?\s*(?:[;\n]|\z)|<<\s*\z|<?%[-<={\w\s]|\z)
      |\bdef\s+(?:<%|\z|(?:#{NAME}\.)?(?:\w+[?!=]?|[^\s\w(;]{1,3})\s*(?:[(;=\n]|\z))
      |(?:\.\s*|\A\s*|[;\n]\s*)(?:define_method|define_singleton_method|undef_method|remove_method|alias_method|attr_(?:reader|writer|accessor)|(?:class|module|instance)_e(?:val|xec)
        |instance_variable_set|const_set|send|__send__|public_send|prepend|extend|include|refine|eval)\s*(?:[(:{]|\bdo\b|\z)
      |(?:\A|[;\n])\s*(?:alias|undef)\s+(?::?\w+[?!=]?(?:\s+:?\w+[?!=]?)?\s*(?:[;\n]|\z)|\z)
    /x #: Regexp
    # A part that ends where a name may go on in the next one, or that has one
    # from a template or a format.
    CUT = /\b(?:def|alias|undef)\s+[^\s(;=]*\z|\bdef\s+(?:\S+\.)?<%|\b(?:class|module)\s+<?%|(?:\b(?:def|alias|undef)\s+[^\s(;=]*|:)%[-<{\w]/ #: Regexp
    # The calls that give a string another text, by which a name in it changes.
    REWRITES = %i[sub gsub sub! gsub! tr tr! tr_s tr_s! % []= insert replace delete delete! squeeze squeeze! prepend succ next reverse swapcase downcase upcase].freeze #: Array[Symbol]

    # The names, none where no string changes a class, and nil where one may
    # change more than methods of names that the text shows.
    # Without the calls, the names are the ones that it may define: a call
    # runs a method, and what defines one is handed the name.
    # @rbs trees: Array[Prism::Node]
    # @rbs calls: bool
    #: (Array[Prism::Node], ?calls: bool) -> Array[String]?
    def self.names(trees, calls: true)
      found = [] #: Array[String]
      others = [] #: Array[String]
      parts = [] #: Array[String]
      changed = nil #: Set[Prism::Node]?
      trees.each do |tree|
        literals(tree).each do |node|
          strings(node).uniq.each do |text|
            if (nodes = code(text))
              return nil if text.match?(CUT)

              found.concat(given(nodes, calls:) || (return nil))
            elsif text.match?(FRAGMENT) && !Trees.parse(text).success?
              parts << text
            else
              others << text
              next
            end
            return nil if (changed ||= rewritten(trees)).include?(node)
          end
        end
      end
      return found.uniq if parts.empty?
      return nil if parts.any? { _1.match?(CUT) }

      read = Read.new(trees)
      # A class has no lower-case name: the other form of the same literal says it.
      parts.reject { _1.match?(/(?:\b(?:class|module)\s+|<\s*)#{PART}/) }.each { |text| found.concat(partly(Trees.nodes(Trees.parse(text).value), read, calls:) || (return nil)) }
      others.uniq.each { |text| found.concat(beside(text, read, calls:) || (return nil)) }
      found.uniq
    end

    # What a template writes that may give a class a method, or run a text
    # that may.
    TAGGED = /(?:\A|[;\s({|])(?:class\s+(?:<<|[A-Z:])|module\s+[A-Z:]|def\s|alias\s|undef\s)|(?<![\w:])(?:define_method|define_singleton_method|undef_method|remove_method|alias_method|instance_variable_set|const_set|send|__send__|public_send|include|prepend|extend|refine|eval|(?:class|module|instance)_(?:eval|exec))(?![\w?!:])|(?<![\w:])attr(?:_reader|_writer|_accessor)?\s*[(:]/ #: Regexp

    # Whether a text holds a tag of a template whose code may change a class.
    # A tag may be cut by the end of the text, or open before it starts, since
    # a program may put a template together from parts.
    # @rbs text: String
    #: (String) -> bool
    def self.tagged?(text)
      text = text.scrub
      return false unless text.include?("<%") || text.include?("%>")

      parts = text.split("<%", -1)
      front = parts.shift.to_s
      tags = parts.reject { _1.start_with?("%", "#") }.map { _1.split("%>", 2).first.to_s }
      tags << front.split("%>", 2).first.to_s if front.include?("%>")
      tags.any? { _1.sub(/\A[=-]/, " ").match?(TAGGED) }
    end

    # Whether a string of the texts is such a template.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.template?(trees)
      trees.any? { |tree| literals(tree).any? { |node| strings(node).any? { tagged?(_1) } } }
    end

    # The literals of a tree that hold a text: the outermost ones, since a line
    # of a heredoc is a node of its own, and the calls that join literals to
    # one text. A joined text that is no Ruby by itself is read by its parts.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.literals(tree)
      found = [] #: Array[Prism::Node]
      pending = [tree] #: Array[Prism::Node]
      pending.each do |node|
        case node
        when Prism::StringNode then found << node
        when Prism::InterpolatedStringNode
          found << node
          pending.concat(node.parts.grep_v(Prism::StringNode))
        else
          if node.is_a?(Prism::CallNode) && (text = joined(node)) && Trees.parse(text.scrub).success?
            found << node
          else
            pending.concat(node.compact_child_nodes)
          end
        end
      end
      found
    end
    private_class_method :literals

    # The text of literals that `+`, `<<`, `concat`, or `join` puts together,
    # nil where a part of it is no literal.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.joined(node)
      case node
      when Prism::StringNode then node.unescaped
      when Prism::ParenthesesNode
        body = node.body
        joined(body.body.first) if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        receiver = node.receiver
        if node.name == :join && receiver.is_a?(Prism::ArrayNode) && given.size <= 1
          between = given.empty? ? "" : joined(given.first)
          parts = receiver.elements.map { joined(_1) }
          parts.join(between) if between && !parts.include?(nil)
        elsif %i[+ << concat].include?(node.name) && given.size == 1 && (front = joined(receiver)) && (back = joined(given.first))
          front + back
        end
      end
    end
    private_class_method :joined

    # The nodes whose text a call may change before it runs, where they stand
    # or by the name that they are written to: a local in its own text, any
    # other name in every text.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[Prism::Node]
    def self.rewritten(trees)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      shared = Set.new #: Set[Symbol]
      read = trees.to_h do |tree|
        locals = Set.new #: Set[Symbol]
        Trees.nodes(tree).each do |call|
          next unless call.is_a?(Prism::CallNode) && REWRITES.include?(call.name) && (receiver = call.receiver)

          case receiver
          when Prism::LocalVariableReadNode then locals << receiver.name
          when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode then shared << receiver.name.to_s.to_sym
          else found.merge(Trees.nodes(receiver))
          end
        end
        [tree, locals]
      end
      read.each do |tree, locals|
        Trees.nodes(tree).each do |write|
          case write
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableOperatorWriteNode then found.merge(Trees.nodes(write.value)) if locals.include?(write.name)
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableWriteNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
            found.merge(Trees.nodes(write.value)) if shared.include?(write.name)
          when Prism::ConstantPathWriteNode then found.merge(Trees.nodes(write.value)) if shared.include?(write.target.name)
          end
        end
      end
      found
    end
    private_class_method :rewritten

    # The names in a string that is no code by itself, where others open a
    # class: a call with signs of code around what it is handed, and what a
    # variable is given. A sentence is a row of calls to Ruby.
    # @rbs text: String
    # @rbs read: Read
    # @rbs calls: bool
    #: (String, Read, calls: bool) -> Array[String]?
    def self.beside(text, read, calls:)
      parsed = Trees.parse(text)
      return [] unless parsed.success?

      nodes = Trees.nodes(parsed.value)
      signs = nodes.any? do |node|
        next true if WRITES.any? { node.is_a?(_1) } && !node.is_a?(Prism::InterpolatedSymbolNode)
        next false unless node.is_a?(Prism::CallNode)

        node.opening_loc || node.block || node.arguments&.arguments&.any? { _1.location.start_offset != node.message_loc&.end_offset && (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::IntegerNode)) }
      end
      signs ? partly(nodes, read, calls:) : []
    end
    private_class_method :beside

    # The names in one part of a string of code, nil where it may change more.
    # A piece that the text does not give is read where its own literal stands,
    # or comes from outside the project, so it counts here only as the name of
    # a method: of a def, or for a macro that makes one. The class that opens
    # may have any name, since the names of the methods count on every class.
    # @rbs nodes: Array[Prism::Node]
    # @rbs read: Read
    # @rbs calls: bool
    #: (Array[Prism::Node], Read, calls: bool) -> Array[String]?
    def self.partly(nodes, read, calls:)
      found = nodes.flat_map do |node|
        return nil if WRITES.any? { node.is_a?(_1) } && !node.is_a?(Prism::ConstantWriteNode) && !node.is_a?(Prism::InterpolatedSymbolNode)

        case node
        when Prism::ConstantWriteNode
          return nil if read.constant?(node.name)

          []
        when Prism::InterpolatedSymbolNode then []
        when Prism::DefNode
          return nil if node.name == :initialize || part?(node.name)

          [node.name.to_s]
        when Prism::AliasMethodNode
          return nil if part?(node.new_name.slice)

          []
        when Prism::CallNode
          return nil if node.name == :new && makes?(node, read)
          return nil if (node.receiver || node.arguments) && (CHANGES.include?(node.name) || AT_THE_TOP.include?(node.name))
          return nil if read.definer?(node.name) && Trees.nodes(node).any? { |each| (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) || (each.is_a?(Prism::CallNode) && !each.equal?(node))) && part?(each.slice) }

          part?(node.name) || !calls ? [] : [node.name.to_s]
        when Prism::CallTargetNode then [node.name.to_s]
        when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode then calls ? [node.read_name.to_s, node.write_name.to_s] : []
        when Prism::SymbolNode, Prism::StringNode
          return nil if code(node.unescaped.scrub)

          [node.unescaped.scrub]
        else []
        end
      end
      found.reject { part?(_1) }
    end
    private_class_method :partly

    #: (String | Symbol) -> bool
    def self.part?(name) = name.to_s.downcase.include?(PART)
    private_class_method :part?

    # Whether a `new` may make an object of a class of the texts. The word
    # stands in sentences too.
    # @rbs node: Prism::CallNode
    # @rbs read: Read
    #: (Prism::CallNode, Read) -> bool
    def self.makes?(node, read)
      receiver = node.receiver
      case receiver
      when nil then !node.opening_loc.nil?
      when Prism::ConstantReadNode, Prism::ConstantPathNode then part?(receiver.slice) || read.opened?(receiver.name.to_s)
      else true
      end
    end
    private_class_method :makes?

    # What the texts read of constants, for a part that writes one: a class
    # that it opens again may then hold another value under a name that the
    # class reads. And the classes that they open, and the methods that make a
    # method by themselves.
    class Read
      # A call that makes a method by the name it is given.
      MAKES = /\A(?:define_\w+|alias_method|attr\w*|(?:class|module)_(?:eval|exec)|eval)\z/ #: Regexp

      # @rbs @names: Set[Symbol]
      # @rbs @opened: Set[String]
      # @rbs @definers: Set[Symbol]

      # @rbs trees: Array[Prism::Node]
      #: (Array[Prism::Node]) -> void
      def initialize(trees)
        nodes = trees.flat_map { Trees.nodes(_1) }
        classes = nodes.filter_map { _1.constant_path if _1.is_a?(Prism::ClassNode) }
        modules = nodes.filter_map { _1.constant_path if _1.is_a?(Prism::ModuleNode) }
        paths = Set.new.compare_by_identity #: Set[Prism::Node]
        paths.merge(classes).merge(modules)
        @opened = paths.to_set { last(_1) }
        @definers = nodes.filter_map { |each| each.name if each.is_a?(Prism::DefNode) && Trees.nodes(each).any? { makes?(_1) } }.to_set
        # A class cannot open a module again.
        apart = modules.to_set { last(_1) } - classes.to_set { last(_1) }
        @names = nodes.filter_map do |node|
          next if paths.include?(node)

          case node
          when Prism::ConstantReadNode then node.name
          when Prism::ConstantPathNode then node.name unless (parent = node.parent).nil? || apart.include?(last(parent))
          end
        end.to_set
      end

      # @rbs name: Symbol
      #: (Symbol) -> bool
      def constant?(name) = @names.include?(name)

      # @rbs name: String
      #: (String) -> bool
      def opened?(name) = @opened.include?(name)

      # @rbs name: Symbol
      #: (Symbol) -> bool
      def definer?(name) = @definers.include?(name)

      private

      # Whether a node makes a method by a name that it does not write.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def makes?(node)
        return false unless node.is_a?(Prism::CallNode) && node.name.match?(MAKES)

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        given.any? { !_1.is_a?(Prism::SymbolNode) && !_1.is_a?(Prism::StringNode) }
      end

      # The last name of a path.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String
      def last(node) = node.slice[/\w+\z/].to_s
    end

    # The string that a literal writes, with a name in place of each part that
    # the text does not give: one of a class (`class #{name}`), and one of a
    # local.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.strings(node)
      case node
      when Prism::StringNode then [node.unescaped.scrub]
      when Prism::CallNode then [joined(node).to_s.scrub]
      when Prism::InterpolatedStringNode then [PART.capitalize, PART].map { |name| node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : name }.join.scrub }
      else []
      end
    end
    private_class_method :strings

    # The nodes of a text that parses and holds a statement that may change a
    # class.
    #: (String) -> Array[Prism::Node]?
    def self.code(text)
      return unless text.match?(WORDS)

      parsed = Trees.parse(text)
      return unless parsed.success?

      nodes = Trees.nodes(parsed.value)
      nodes if nodes.any? do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode then true
        when Prism::CallNode then AT_THE_TOP.include?(node.name) || (!node.receiver.nil? && CHANGES.include?(node.name))
        else false
        end
      end
    end
    private_class_method :code

    # The names in a string of code, nil where it may change more.
    # @rbs nodes: Array[Prism::Node]
    # @rbs calls: bool
    #: (Array[Prism::Node], calls: bool) -> Array[String]?
    def self.given(nodes, calls:)
      found = nodes.flat_map do |node|
        return nil if WRITES.any? { node.is_a?(_1) }

        case node
        when Prism::DefNode, Prism::CallTargetNode
          # What a class keeps of an object stands on every value that its
          # objects are made from, and not on the name of a method.
          return nil if node.name == :initialize

          [node.name.to_s]
        when Prism::CallNode
          return nil if node.name == :new || CHANGES.include?(node.name) || AT_THE_TOP.include?(node.name)

          # A call may be the one that hands a private method another value. A
          # name that the text does not give counts with either.
          calls || part?(node.name) ? [node.name.to_s] : []
        when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode then calls ? [node.read_name.to_s, node.write_name.to_s] : []
        when Prism::SymbolNode, Prism::StringNode
          return nil if code(node.unescaped.scrub)

          [node.unescaped.scrub]
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InterpolatedStringNode then node.slice.downcase.include?(PART) ? [PART] : []
        else []
        end
      end
      found unless found.any? { _1.downcase.include?(PART) }
    end
    private_class_method :given
  end
end
