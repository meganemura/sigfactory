# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Which text of the app may give a controller another view than the one its
  # `helpers` gave when the app booted. It is pure: the app's texts in, the
  # first place out. A controller's `helpers` is a view that two variables
  # keep, made of the class that view_context_class gives from the modules in
  # _helpers. A text that names one of these counts, and so does a call of
  # `helper`, `helper_method`, or `helper_attr`, which write to that module,
  # but where the boot ran it: as a statement of a class body, or of the
  # `included` block of a module that the boot mixed in. It knows Prism and
  # nothing of files, Rails, or Steep: the caller says what the boot ran.
  module ViewWrites
    NAMES = %w[helper_proxy @helper_proxy @_helper_proxy _helpers _helpers= @_helpers clear_helpers view_context_class view_context_class=
               build_view_context_class _build_view_context_class @view_context_class @_view_context_class].to_set.freeze #: Set[String]

    # The same in a text that the tree does not show as code, such as a
    # string that is run.
    SPELLED = /helper_proxy\b|(?<!\w)_helpers\b|\bclear_helpers\b|view_context_class\b/ #: Regexp
    # The macros that give the module of the helpers another method.
    MACROS = %w[helper helper_method helper_attr].to_set.freeze #: Set[String]
    # The keys whose value is the kind of a spec group or a word of HTML,
    # never the name of a method to run.
    WORDS = %w[type class].to_set.freeze #: Set[String]
    # A name can also be written with an escape, or as literals side by side.
    HINT = /helper|_context|\\|["']\s*["']/ #: Regexp

    # The calls that put a module on an object or into a class.
    MIXES = /\b(?:extend|include|prepend)\b(?!\?)/ #: Regexp

    # Whether the code of a page may mix a module in, as `<% extend Loud %>`
    # does with its own view: a call by one of those names, or the name as a
    # symbol or a string of its own, which may be sent. The words of the page
    # are strings of the code too.
    # @rbs code: String
    #: (String) -> bool
    def self.mixes?(code)
      return false unless code.match?(MIXES)

      tree = Trees.parse(code)
      return true unless tree.success?

      !tree.value.breadth_first_search { |node|
        name = case node
               when Prism::CallNode then node.name.to_s
               when Prism::SymbolNode, Prism::StringNode then node.unescaped
               end
        %w[extend include prepend].include?(name)
      }.nil?
    end

    # ran holds the files whose class bodies the boot ran, and hosted the
    # statements of a concern's `included` block that ran as the boot mixed
    # the concern in, and that nothing runs later, each by its path and its
    # offset. hooks gives the classes that each load hook ran for, by its
    # name, and is empty where a text may run a hook itself.
    # @rbs texts: Hash[String, String]
    # @rbs ran: Set[String]
    # @rbs hosted: Set[[String, Integer]]
    # @rbs hooks: Hash[String, Array[String?]]
    #: (Hash[String, String], ran: Set[String], hosted: Set[[String, Integer]], ?hooks: Hash[String, Array[String?]]) -> String?
    def self.place(texts, ran:, hosted:, hooks: {})
      texts.sort.each do |path, text|
        return path if text.match?(SPELLED)
        next unless text.match?(HINT)

        root = Trees.parse(text).value
        booted = statements(root, path, hosted, hooks, ran.include?(path))
        nodes = [root] #: Array[Prism::Node]
        nodes.each do |node|
          return "#{path}:#{node.location.start_line}" if written?(node, booted)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    # The statements that ran as the text was read: those of its top level,
    # of each class and module body there, and the hosted ones. One under a
    # condition may have been skipped, so it is none of them. The block of a
    # load hook ran where the hook did. In a file that the boot did not run
    # (loaded), only what runs on a mailer is left, whose helpers are no
    # controller's.
    # @rbs root: Prism::Node
    # @rbs path: String
    # @rbs hosted: Set[[String, Integer]]
    # @rbs hooks: Hash[String, Array[String?]]
    # @rbs loaded: bool
    #: (Prism::Node, String, Set[[String, Integer]], Hash[String, Array[String?]], bool) -> Set[Prism::Node]
    def self.statements(root, path, hosted, hooks, loaded)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      bodies = [root] #: Array[Prism::Node?]
      bodies.each do |body|
        case body
        when Prism::ProgramNode then bodies << body.statements
        when Prism::StatementsNode
          body.body.each do |node|
            found << node if loaded
            case node
            when Prism::ClassNode, Prism::ModuleNode then bodies << node.body
            when Prism::CallNode
              block = node.block
              bases = hook_bases(node, hooks)
              if bases.any? && block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
                bodies << block.body if loaded
                found.merge(block.body.body) if bases.all? { _1.to_s.start_with?("ActionMailer::") }
              end
              inside = block.body if node.name == :included && node.receiver.nil? && block.is_a?(Prism::BlockNode)
              bodies << inside if inside.is_a?(Prism::StatementsNode) && inside.body.all? { hosted.include?([path, _1.location.start_offset]) }
            end
          end
        end
      end
      found
    end
    private_class_method :statements

    # The classes that the block of `ActiveSupport.on_load(:name)` runs on.
    # @rbs node: Prism::CallNode
    # @rbs hooks: Hash[String, Array[String?]]
    #: (Prism::CallNode, Hash[String, Array[String?]]) -> Array[String?]
    def self.hook_bases(node, hooks)
      given = node.arguments&.arguments || []
      return [] unless node.name == :on_load && node.receiver&.slice&.delete_prefix("::") == "ActiveSupport" && given.size == 1

      hooks.fetch(literal(given.first).to_s, [])
    end
    private_class_method :hook_bases

    # @rbs node: Prism::Node
    # @rbs booted: Set[Prism::Node]
    #: (Prism::Node, Set[Prism::Node]) -> bool
    def self.written?(node, booted)
      return true if NAMES.include?(literal(node))

      case node
      when Prism::CallNode
        # With no argument and no block, `helper` is the view of a spec.
        return true if MACROS.include?(node.name.to_s) && (node.arguments || node.block) && !(own?(node) && booted.include?(node))

        (node.arguments&.arguments || []).any? { macro?(_1) }
      when Prism::ArrayNode then node.elements.any? { macro?(_1) }
      when Prism::AliasMethodNode then macro?(node.old_name)
      when Prism::AssocNode then macro?(node.value) && !WORDS.include?(literal(node.key))
      when Prism::LocalVariableWriteNode, Prism::ConstantWriteNode, Prism::InstanceVariableWriteNode then macro?(node.value)
      else false
      end
    end
    private_class_method :written?

    # Whether a literal spells one of the macros, which a send, a method
    # object, a delegate, or another name for the method takes.
    #: (Prism::Node) -> bool
    def self.macro?(node) = MACROS.include?(literal(node))
    private_class_method :macro?

    #: (Prism::CallNode) -> bool
    def self.own?(node) = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
    private_class_method :own?

    # What a symbol or a string spells, with the literals that Ruby joins.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped.scrub
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub : "\0" }.join
      end
    end
    private_class_method :literal
  end
end
