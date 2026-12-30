# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Says whether the app's own texts may give an object or a class a method,
  # while the app runs, under a name that no text spells. The booted process
  # says what its classes answer, and it ran the body of each class, so what
  # runs later can add to that, and a body that takes names from data, which may
  # be other data by now:
  #
  # - a module that is not the app's own is mixed in, since its methods are in
  #   no text of the app
  # - a method is defined by a name that comes from data
  # - a computed text runs as code
  #
  # It lists what is known to add nothing unseen. It is pure: texts in, yes or
  # no out. It knows Prism and nothing of Rails, the checker, or files.
  class LateMethods
    TEXTS = /\b(?:singleton_class|class\.\w+|[A-Z]\w*\.(?:define_|attr|alias|delegate|class_attribute|scope|enum|store|has_|belongs_to)|include|extend|prepend|extending|define_\w*method|attr_\w+|alias_method|\w+_eval|\w+_exec|eval)\b/ #: Regexp
    MIXERS = %i[include extend prepend extending].freeze #: Array[Symbol]
    DEFINERS = %i[define_method define_singleton_method attr_accessor attr_reader attr_writer attr alias_method].freeze #: Array[Symbol]
    # Macros of Rails and Ruby that define methods by the names they take, for
    # the class that a method hands them to.
    MACROS = /\A(?:define_\w+|(?:[cm]|config_|class_|thread_[cm])?attr(?:_\w+)?|alias_\w+|delegate(?:_\w+)?|(?:instance_|single_)?delegate|def_(?:instance_)?delegators?|class_attribute|attribute|scope|enum|store_accessor|store|has_\w+|belongs_to|composed_of|serialize|encrypts|normalizes|generates_\w+|accepts_\w+)\z/ #: Regexp
    # Where the body of a class may run one of them.
    BODIES = /^\s*(?:define_\w+|\w*attr\w*|alias_\w+|delegate\w*|scope|enum|store\w*|has_\w+|belongs_to|class_attribute|serialize|encrypts|normalizes|composed_of|generates_\w+|accepts_\w+)\b|\b(?:define_method|attr_\w+|attribute|scope|delegate)\b/ #: Regexp
    # Lists of the schema and of the class's own text, which the facts are read
    # again for.
    LISTS = %i[column_names attribute_names columns columns_hash defined_enums reflect_on_all_associations constants instance_methods public_instance_methods].freeze #: Array[Symbol]
    CLASSES = /(?:\A|\.)(?:singleton_class|class)\z|(?:\A|::)[A-Z]\w*\z/ #: Regexp
    EVALS = %i[class_eval module_eval instance_eval class_exec module_exec instance_exec eval].freeze #: Array[Symbol]
    SENDS = %i[send __send__ public_send].freeze #: Array[Symbol]
    # A class or a module that the code makes on the spot is nobody else's.
    MADE = /\A(?:::)?(?:Class|Module)\.new\b/ #: Regexp
    CONCERN = /\A(?:::)?ActiveSupport::Concern\z/ #: Regexp

    # @rbs @texts: Array[String]
    # The modules a text opens, each with the constants its body mixes in.
    # @rbs @modules: Hash[String, Array[Prism::Node]]

    # @rbs texts: Array[String]
    #: (Array[String]) -> void
    def initialize(texts)
      @texts = texts
      @modules = {}
      texts.each { |text| collect(Trees.of(text).value, "") if text.match?(/\bmodule\b/) }
    end

    #: () -> bool
    def any? = @texts.any? { |text| (text.match?(TEXTS) || text.match?(BODIES)) && late?(Trees.of(text).value, false, []) }

    private

    # @rbs node: Prism::Node
    # @rbs around: String
    #: (Prism::Node, String) -> void
    def collect(node, around)
      case node
      when Prism::ClassNode then around = "#{around}::#{node.constant_path.slice}"
      when Prism::ModuleNode
        around = "#{around}::#{node.constant_path.slice}"
        (@modules[around] ||= []).concat(brings(node.body))
      end
      node.compact_child_nodes.each { collect(_1, around) }
    end

    # What a module hands on to what includes it. One it extends stays its own.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def brings(body)
      nodes = body ? Trees.nodes(body) : [] #: Array[Prism::Node]
      nodes.flat_map do |node|
        none = [] #: Array[Prism::Node]
        next none unless node.is_a?(Prism::CallNode) && MIXERS.include?(node.name)

        (node.arguments&.arguments || []).reject { _1.slice.match?(CONCERN) }
      end
    end

    # late says whether the node is in a method. The boot ran the body of each
    # class. loops holds the calls whose blocks stand around the node there.
    # @rbs node: Prism::Node
    # @rbs late: bool
    # @rbs loops: Array[Prism::CallNode]
    #: (Prism::Node, bool, Array[Prism::CallNode]) -> bool
    def late?(node, late, loops)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        late = false
        loops = [] #: Array[Prism::CallNode]
      when Prism::SingletonClassNode then late ||= !node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode then late = true
      when Prism::CallNode
        late = false if node.block && node.slice.match?(MADE)
        return true if (late || !node.receiver.nil?) && !node.receiver&.slice.to_s.match?(MADE) && adds?(node)
        return true if !late && node.receiver.nil? && from_data?(node, loops)

        loops += [node] if node.block
      end
      node.compact_child_nodes.any? { late?(_1, late, loops) }
    end

    # Whether the body of a class defines a method there by a name that neither
    # the text nor the schema gives. The boot ran it with the rows and the files
    # of that time.
    # @rbs node: Prism::CallNode
    # @rbs loops: Array[Prism::CallNode]
    #: (Prism::CallNode, Array[Prism::CallNode]) -> bool
    def from_data?(node, loops)
      return false unless DEFINERS.include?(node.name) || node.name.match?(MACROS)

      first = node.arguments&.arguments&.first
      return false if first.nil? || literal?(first) || listed?(first)

      loops.empty? || loops.any? { !listed?(_1.receiver) }
    end

    # Whether the elements of the value stand in the text.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def listed?(node)
      case node
      when Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::DefNode then true
      when Prism::ConstantReadNode, Prism::ConstantPathNode then written_list?(node.slice[/\w+\z/].to_s)
      when Prism::SplatNode then listed?(node.expression)
      when Prism::ParenthesesNode then !(body = node.body).nil? && body.compact_child_nodes.all? { listed?(_1) }
      when Prism::CallNode
        receiver = node.receiver
        return LISTS.include?(node.name) if receiver.nil? || receiver.is_a?(Prism::SelfNode)

        # `Row.pluck(:code)` asks a class, and `NAMES.map(&:to_s)` a list.
        listed?(receiver)
      else false
      end
    end

    # Whether the texts write the constant as a list or a hash.
    # @rbs name: String
    #: (String) -> bool
    def written_list?(name)
      writes = @texts.flat_map { |text| text.scan(/(?<![:.\w])#{name}[ \t]*=(?![=~>])\s*[^\s]/) }
      !writes.empty? && writes.all? { _1.to_s.end_with?("[", "{", "%") }
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def adds?(node)
      name = node.name
      given = node.arguments&.arguments || []
      if SENDS.include?(name)
        first = given.first
        return false unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

        name = first.unescaped.to_sym
        given = given.drop(1)
      end
      if MIXERS.include?(name) then given.any? { |one| unseen?(one, name, node.receiver) }
      # A name written out, or one that begins or ends with a written part, is
      # found by its spelling.
      elsif DEFINERS.include?(name) then !given.first.is_a?(Prism::SymbolNode) && !written?(given.first)
      elsif name.match?(MACROS) && node.receiver&.slice.to_s.match?(CLASSES) then given.any? { !literal?(_1) }
      elsif EVALS.include?(name) then !given.empty? && node.block.nil? && !written?(given.first)
      else false
      end
    end

    # A name or an option that the text writes.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def literal?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::KeywordHashNode) || written?(node)

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def written?(node)
      case node
      when Prism::StringNode then true
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then [node.parts.first, node.parts.last].any? { _1.is_a?(Prism::StringNode) && _1.unescaped.match?(/[a-zA-Z]/) }
      else false
      end
    end

    # Whether the argument of a mixer may be a module whose methods no text of
    # the app shows.
    # @rbs one: Prism::Node
    # @rbs mixer: Symbol
    # @rbs receiver: Prism::Node?
    #: (Prism::Node, Symbol, Prism::Node?) -> bool
    def unseen?(one, mixer, receiver)
      case one
      when Prism::ConstantReadNode, Prism::ConstantPathNode then !own?(one.slice, [])
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::KeywordHashNode then false
      # A list and a string answer include and prepend too.
      else %i[extend extending].include?(mixer) || receiver.nil? || receiver.slice.match?(/(?:\A|::)[A-Z]\w*[a-z]\w*\z|\Aself\z|class\z/)
      end
    end

    # Whether every module that the name may stand for is written in the texts,
    # with all it brings.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, Array[String]) -> bool
    def own?(name, seen)
      written = "::#{name.delete_prefix("::")}"
      return true if seen.include?(written)

      found = @modules.select { |full, _| full.end_with?(written) }
      !found.empty? && found.each_value.all? { |brought| brought.all? { |one| (one.is_a?(Prism::ConstantReadNode) || one.is_a?(Prism::ConstantPathNode)) && own?(one.slice, seen + [written]) } }
    end
  end
end
