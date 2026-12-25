# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # The defs that no controller answers with, since they stand in the body of
  # a class that none descends from, as a patch in an initializer does:
  #
  #   class PageCache
  #     module Quiet
  #       def cache(...) = super
  #     end
  #     prepend Quiet
  #   end
  #
  # A module in such a class counts with it only where every word for it is
  # its own line or the argument of a mixin that stands in the class's body
  # with no receiver. Any other word may hand it to a controller, as
  # `ActionController::Base.prepend(Quiet)` in that body does.
  #
  # Rails hands the controller to its own classes, so a def there may still
  # run a method of it, as `context.controller.wipe` does. None of a class
  # counts where its body runs something by a name that its text does not
  # give, and Guarded asks about each name that a text calls on a receiver.
  #
  # It is pure: the trees and the names of the classes that controllers
  # descend from in, the places of the defs out. It knows Prism and nothing of
  # files.
  module ForeignDefs
    # What Rails puts above every controller, by the last name of each.
    ROOTS = %w[Base API Metal Object BasicObject].freeze #: Array[String]
    # What Rails or Ruby asks an object for by name where no library defines it.
    ASKED = %w[action_missing to_ary to_str to_hash to_proc to_path to_io to_int].freeze #: Array[String]
    # The calls that run a method, a block, or a text that their own text does
    # not show, or that write a variable by its name.
    HIDING = %i[send __send__ public_send try try! method public_method instance_method call instance_exec instance_eval class_exec class_eval module_exec module_eval eval binding
                instance_variable_set remove_instance_variable process process_action send_action dispatch run_callbacks].freeze #: Array[Symbol]
    MIXINS = %i[include prepend extend].freeze #: Array[Symbol]
    ENDS = %w[ActionController::Base ActionController::API ActionController::Metal ActionMailer::Base].freeze #: Array[String]

    # The last names of the controllers and of each class above them, nil
    # where the superclass of one is not known down to a class of Rails.
    # @rbs names: Array[String]
    # @rbs &superclass: (String) -> String?
    #: (Array[String]) { (String) -> String? } -> Set[String]?
    def self.hosts(names, &superclass)
      found = Set.new(ROOTS) #: Set[String]
      names.each do |name|
        seen = Set.new #: Set[String]
        klass = name.delete_prefix("::")
        until ENDS.include?(klass)
          return unless seen.add?(klass)

          found << klass.split("::").last.to_s
          above = superclass.call(klass) or return
          klass = above.delete_prefix("::")
        end
      end
      found
    end

    # The defs, each by its path and its offset.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs hosts: Set[String]?
    #: (Hash[String, Prism::Node], Set[String]?) -> Set[[String, Integer]]
    def self.places(trees, hosts)
      found = Set.new #: Set[[String, Integer]]
      return found unless hosts

      named = Hash.new { |all, name| all[name] = [] } #: Hash[String, Array[[String, Integer]]]
      said = Set.new #: Set[String]
      written = Set.new #: Set[String]
      own = Set.new #: Set[String]
      classes = [] #: Array[[String, Prism::ClassNode]]
      trees.each do |path, tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          case node
          when Prism::ConstantReadNode, Prism::ConstantPathNode then named[node.name.to_s] << [path, node.location.start_offset]
          when Prism::StringNode, Prism::SymbolNode
            return found if node.unescaped == "const_set"

            said.merge(node.unescaped.scrub.scan(/\b[A-Z]\w*/).map(&:to_s))
          when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantPathTargetNode then written << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then written << node.target.name.to_s
          when Prism::ModuleNode then own << last(node.constant_path)
          when Prism::ClassNode
            own << last(node.constant_path)
            classes << [path, node]
          when Prism::CallNode
            # `const_set(:Store, ActionController::Base)` gives the name to a
            # class of Rails.
            written << (spelled(node.arguments&.arguments&.first || node) || (return found)) if node.name == :const_set
          end
          nodes.concat(node.compact_child_nodes)
        end
      end
      foreign = classes.reject do |_, node|
        name = last(node.constant_path)
        hosts.include?(name) || written.include?(name) || name.match?(/Controller|Mailer/)
      end
      foreign.each do |path, node|
        next if hides?(node, own | written)

        harmless = own_words(node)
        within(node, path, found) { |inner| !written.include?(inner) && !said.include?(inner) && named[inner].all? { |at, offset| at == path && harmless.include?(offset) } }
      end
      found
    end

    #: (Prism::Node) -> String?
    def self.spelled(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil
    private_class_method :spelled

    # The last name of a constant as it is written.
    #: (Prism::Node) -> String
    def self.last(node) = node.slice.split("::").last.to_s
    private_class_method :last

    # Whether the class's body may run a method of the controller's that its
    # text does not name, or hands something to a class of the app that may.
    # What it does name, Guarded asks about.
    # @rbs klass: Prism::ClassNode
    # @rbs own: Set[String] -- the last names of the constants that the texts define
    #: (Prism::ClassNode, Set[String]) -> bool
    def self.hides?(klass, own)
      nodes = [klass.body].compact #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        next false unless node.is_a?(Prism::CallNode)

        on = node.receiver
        given = !node.arguments.nil? && (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)) && own.include?(last(on))
        given || HIDING.include?(node.name) || (node.block.is_a?(Prism::BlockArgumentNode) && !node.block.expression.is_a?(Prism::SymbolNode))
      end
    end
    private_class_method :hides?

    # Where the class's body names a module of its own, or mixes one into
    # itself. A block or a def in it may run on another class.
    #: (Prism::ClassNode) -> Set[Integer]
    def self.own_words(klass)
      body = klass.body
      return Set.new unless body.is_a?(Prism::StatementsNode)

      body.body.each_with_object(Set.new) do |node, found| #$ Set[Integer]
        case node
        when Prism::ModuleNode then found << node.constant_path.location.start_offset
        when Prism::CallNode
          given = node.arguments&.arguments || []
          found.merge(given.map { _1.location.start_offset }) if node.receiver.nil? && node.block.nil? && MIXINS.include?(node.name) && given.all?(Prism::ConstantReadNode)
        end
      end
    end
    private_class_method :own_words

    # Takes the defs of a body: a block or a def in it may run on any object.
    # @rbs body: Prism::ClassNode | Prism::ModuleNode
    # @rbs path: String
    # @rbs found: Set[[String, Integer]]
    # @rbs &own: (String) -> bool
    #: (Prism::ClassNode | Prism::ModuleNode, String, Set[[String, Integer]]) { (String) -> bool } -> void
    def self.within(body, path, found, &own)
      nodes = [body.body].compact #: Array[Prism::Node]
      while (node = nodes.pop)
        case node
        when Prism::DefNode then found << [path, node.location.start_offset] if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when Prism::ModuleNode then within(node, path, found, &own) if own.call(last(node.constant_path))
        when Prism::ClassNode, Prism::BlockNode, Prism::LambdaNode then next
        when Prism::SingletonClassNode then nodes.concat(node.compact_child_nodes) if node.expression.is_a?(Prism::SelfNode)
        else nodes.concat(node.compact_child_nodes)
        end
      end
    end
    private_class_method :within
  end
end
