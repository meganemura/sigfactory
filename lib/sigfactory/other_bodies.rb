# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # Pure: the texts of a project and the definitions in them (Redefined) in,
  # the defs that a method of another body may answer for out, each with the
  # reason, where the text that brings the two together names neither class:
  #
  # - A module that code mixes in while it runs, as `kind.include(Extra)` in
  #   a def does. Its methods stand ahead of those that the class inherits,
  #   and any class may be in `kind`. The caller says which modules
  #   (ReplacedCalls#given). A module that the texts name only where they mix
  #   it into a class they name (`Crate.prepend(Extra)`) is Redefined's. One
  #   that they mix in at the top of a text alone, as a script does with
  #   `include Extra`, goes into Object, behind the methods of every other
  #   class. The class's own methods stand ahead of the module's in turn, so
  #   a def of the name anywhere else may answer for the module's.
  # - A class or module opened again under another constant: after
  #   `Other = M`, a def in `module Other` is one of M. A def there counts
  #   for the class that the constant was given, and for any where the text
  #   does not say which one. A const_set under a computed name may give a
  #   class the name of any header.
  #
  # The name of the method decides, on either side of a class. It knows Prism
  # and nothing of Steep, files, or Rails.
  module OtherBodies
    # The calls that make a class of their own, which no other def is on.
    NEW = /\A(?:::)?(?:Class|Module|Struct|Data)\.(?:new|define)\b/ #: Regexp

    ANY = "*" #: String

    # A text that is the name of a constant.
    PATH = /\A(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)\z/ #: Regexp

    # The calls that give a module whose name their text may not spell.
    FOUND = /\b(?:const_get|(?:safe_)?constantize|constants|ancestors|included_modules|each_object)\b/ #: Regexp

    # The calls that mix the modules they are given into their receiver.
    MIXES = %i[include prepend extend].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs mixed: Set[String]? -- the last names of the modules mixed in late, nil for any
    # @rbs made: (^(String) -> String?)? -- the place of a struct or another made class with a member of the name
    #: (Hash[String, String], Array[Redefined::Definition], Set[String]?, ?made: (^(String) -> String?)?) -> Hash[[String, Integer], String]
    def self.reasons(texts, definitions, mixed, made: nil)
      trees = texts.transform_values { Trees.of(_1).value }
      modules = trees.each_value.with_object(Set.new) { |tree, all| all.merge(Redefined.modules_in(tree).first) } #: Set[String]
      mixed = held(trees, mixed) if mixed
      given, any = given(texts)
      placed = placed(trees, given.keys + modules.map { last(_1) }, any) #: Set[String]
      placed = Set.new if mixed.nil? && texts.each_value.any? { _1.match?(FOUND) }
      ahead = {} #: Hash[String, Array[[Redefined::Definition, Set[String]?, String, bool]]]
      headers = headers(trees)
      behind = behind(texts)
      classes = classes(trees)
      late = Set.new.compare_by_identity #: Set[Redefined::Definition]
      named = {} #: Hash[String, Array[Redefined::Definition]]
      definitions.each { |each| (each.names || []).each { |name| (named[name] ||= []) << each if name.is_a?(String) } }
      written = ->(each) { (each.owners || (headers[[each.path, each.offset]] if each.def) || []) } #: ^(Redefined::Definition) -> Array[String]
      definitions.each do |each|
        owners = written.(each).map { _1.delete_prefix("::") }
        why = nil #: String?
        on = nil #: Set[String]?
        rooted = false
        if each.singleton != true && owners.any? { |owner| modules.include?(owner) && put?(owner, mixed, placed) }
          why = "in a module that code mixes in while it runs"
          late << each
          rooted = owners.all? { |owner| !put?(owner, mixed, placed | behind) }
        elsif (name = owners.find { |owner| owner.split("::").any? { given.key?(_1) } })
          why = "under another name of its class"
          # A namespace under another name has each class in it under one.
          on = given.fetch(last(name), Set[ANY])
        elsif any && !owners.empty?
          why = "under a name that a const_set computes"
          on = any
        end
        next unless why

        (each.names || []).each { |name| (ahead[name] ||= []) << [each, on, why, rooted] if name.is_a?(String) }
      end
      return {} if ahead.empty?

      found = {} #: Hash[[String, Integer], String]
      definitions.each do |mine|
        next unless (mine.def || Redefined.copy?(mine)) && (name = mine.names&.first).is_a?(String)

        owners = written.(mine).to_set { _1.delete_prefix("::") }
        below = !owners.empty? && owners.all? { classes.include?(_1) }
        other, _, why = (ahead[name] || []).find do |each, on, _, rooted|
          !(rooted && below) && written.(each).none? { owners.include?(_1.delete_prefix("::")) } && (on.nil? || on.include?(ANY) || owners.any? { on.include?(last(_1)) })
        end
        found[[mine.path, mine.line]] ||= "#{other.label} at #{other.path}:#{other.line}, #{why}, may answer for it" if other
        next unless late.include?(mine)

        # The class that takes the module, which no text names, answers with a
        # method of its own first.
        over = named.fetch(name).find { |each| !each.equal?(mine) && written.(each).none? { owners.include?(_1.delete_prefix("::")) } }
        found[[mine.path, mine.line]] ||= "#{over.label} at #{over.path}:#{over.line}, in a class that may take this module while the code runs, may answer for it" if over
        place = made&.call(name)
        found[[mine.path, mine.line]] ||= "a member of the class made at #{place}, which may take this module while the code runs, may answer for it" if place
      end
      found
    end

    # The last names of the modules that the texts read only to mix them into
    # a class that stands there, or into Object at the top of a text. alone
    # asks for the ones that go into Object and nowhere else: a class that a
    # test opens to mix one in finds it ahead of what it inherits, and the
    # booted app does not show it there.
    # @rbs texts: Hash[String, String]
    # @rbs alone: bool
    #: (Hash[String, String], ?alone: bool) -> Set[String]
    def self.behind(texts, alone: false)
      return Set.new if texts.each_value.any? { Redefined.runs_text?(_1) }

      trees = texts.transform_values { Trees.of(_1).value }
      given, any = given(texts)
      placed(trees, given.keys + trees.each_value.flat_map { Redefined.modules_in(_1).first.map { |name| last(name) } }, any, root: true, stand: !alone)
    end

    # The name that the text writes for the class or module around each def,
    # by its path and offset. Redefined gives a def no owner where that name
    # may stand for another class, and which class is the question here.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Hash[[String, Integer], Array[String]]
    def self.headers(trees)
      found = {} #: Hash[[String, Integer], Array[String]]
      trees.each do |path, tree|
        pending = [[tree, nil]] #: Array[[Prism::Node, String?]]
        pending.each do |node, around|
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = node.constant_path.slice
            around = name.start_with?("::") ? name.delete_prefix("::") : [around, name].compact.join("::")
          when Prism::DefNode then found[[path, node.location.start_offset]] = [around] if around
          end
          node.compact_child_nodes.each { pending << [_1, around] }
        end
      end
      found
    end

    # The full names that the texts open as a class each time, but for Ruby's
    # own roots, which an include at the top of a text goes into.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Set[String]
    def self.classes(trees)
      found = Set.new #: Set[String]
      others = Set.new(%w[Object Kernel BasicObject]) #: Set[String]
      trees.each_value do |tree|
        pending = [[tree, nil]] #: Array[[Prism::Node, String?]]
        pending.each do |node, around|
          if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            name = node.constant_path.slice
            around = name.start_with?("::") ? name.delete_prefix("::") : [around, name].compact.join("::")
            (node.is_a?(Prism::ClassNode) ? found : others) << around
          end
          node.compact_child_nodes.each { pending << [_1, around] }
        end
      end
      found - others
    end

    # Whether code puts a module into a class that the text does not name. The
    # class methods of a concern go where the concern goes.
    # @rbs owner: String
    # @rbs mixed: Set[String]?
    # @rbs placed: Set[String]
    #: (String, Set[String]?, Set[String]) -> bool
    def self.put?(owner, mixed, placed)
      names = owner.split("::").last(2)
      names = names.last(1) unless names.last == "ClassMethods"
      names.any? { (mixed.nil? || mixed.include?(_1)) && !placed.include?(_1) }
    end

    # Each mixin with the modules that its module holds, which come along:
    # nil in place of a module stands for any.
    # @rbs texts: Hash[String, String]
    # @rbs mixins: Array[[String?, String]]
    #: (Hash[String, String], Array[[String?, String]]) -> Array[[String?, String?]]
    def self.carried(texts, mixins)
      return [] if mixins.empty?

      trees = texts.transform_values { Trees.of(_1).value }
      mixins.flat_map { |host, name| (held(trees, Set[name]) || [nil]).map { [host, _1] } }.uniq #: Array[[String?, String?]]
    end

    # The modules mixed in late with those that they hold, nil for any: a
    # module takes the ones of its own along.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs mixed: Set[String]
    #: (Hash[String, Prism::Node], Set[String]) -> Set[String]?
    def self.held(trees, mixed)
      inside = inside(trees)
      found = mixed.to_a
      found.each { |name| found.concat(inside.fetch(name, Set.new).to_a - found) }
      found.include?(ANY) ? nil : found.to_set
    end

    # The last names of what the texts mix into each class or module, by its
    # last name, with ANY for what no constant names.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Hash[String, Set[String]]
    def self.inside(trees)
      inside = {} #: Hash[String, Set[String]]
      trees.each_value do |tree|
        pending = [[tree, nil]] #: Array[[Prism::Node, String?]]
        while (row = pending.pop)
          node, name = row
          name = node.name.to_s if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
          if node.is_a?(Prism::CallNode) && MIXES.include?(node.name)
            into = constant(node.receiver) || name
            (node.arguments&.arguments || []).grep_v(Prism::SelfNode).each { (inside[into] ||= Set.new) << (constant(_1) || ANY) } if into
          end
          node.compact_child_nodes.each { pending << [_1, name] }
        end
      end
      inside
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.constant(node) = (node.name.to_s if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode))

    # The last names of the modules that the texts read only to mix them into
    # a class that stands there: one written before the call, by a name that
    # no text gives another class or a module, or the one whose body holds the call. The
    # call is a statement of that body, or of the top of a text: one in a def
    # runs after the signatures are read. root asks for the ones that the top
    # of a text mixes into Object by an include or an extend with no receiver,
    # and stand for the ones of a class.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs renamed: Array[String]
    # @rbs any: Set[String]?
    # @rbs root: bool
    # @rbs stand: bool
    #: (Hash[String, Prism::Node], Array[String], Set[String]?, ?root: bool, ?stand: bool) -> Set[String]
    def self.placed(trees, renamed, any, root: false, stand: true)
      found = Set.new #: Set[String]
      elsewhere = Set.new #: Set[String]
      trees.each_value do |tree|
        pending = [[tree, :top, false]] #: Array[[Prism::Node, Symbol?, bool]]
        while (row = pending.pop)
          node, place, mixed = row
          if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
            (mixed ? found : elsewhere) << node.name.to_s
          elsif (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)) && (name = node.unescaped.scrub[PATH, 1])
            # Code may look the module up by the word.
            elsewhere << name
          elsif node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            pending << [node.superclass, nil, false] if node.is_a?(Prism::ClassNode) && node.superclass
            pending << [node.body, node.is_a?(Prism::ClassNode) ? :body : nil, false] if node.body
            next
          end
          here = node.is_a?(Prism::CallNode) && MIXES.include?(node.name) && ((stand && stands?(node.receiver, place, renamed, any)) || (root && place == :top && node.name != :prepend && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))))
          inside = node.is_a?(Prism::StatementsNode) || node.is_a?(Prism::ProgramNode) ? place : nil
          node.compact_child_nodes.each do |child|
            pending << [child, inside, node.is_a?(Prism::ArgumentsNode) ? mixed : here && child.is_a?(Prism::ArgumentsNode)]
          end
        end
      end
      found - elsewhere
    end

    # @rbs receiver: Prism::Node?
    # @rbs place: Symbol?
    # @rbs renamed: Array[String]
    # @rbs any: Set[String]?
    #: (Prism::Node?, Symbol?, Array[String], Set[String]?) -> bool
    def self.stands?(receiver, place, renamed, any)
      return false if place.nil?
      return place == :body if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      any.nil? && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && !renamed.include?(receiver.name.to_s)
    end

    # The last names of the constants that a text gives a class, each with
    # the last names of what it may be given, or ANY, and what a const_set under a computed name gives
    # one: nil where no text holds such a call.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Hash[String, Set[String]], Set[String]?]
    def self.given(texts)
      found = {} #: Hash[String, Set[String]]
      any = nil #: Set[String]?
      texts.each_value do |text|
        next unless text.match?(/[A-Z]\w*\s*(?:\|\|)?=|const_set|[A-Z]\w*\s*,/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then give(found, node.name.to_s, node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then give(found, node.target.name.to_s, node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found[node.name.to_s] = Set[ANY]
          when Prism::CallNode
            next unless node.name == :const_set || Outline.literal_name(node.arguments&.arguments&.first) == "const_set"

            name, value = (node.arguments&.arguments || []).last(2)
            next if value.nil?

            if (written = Outline.literal_name(name)) then give(found, written, value)
            elsif (held = named(value)) then any = (any || Set.new) | held
            end
          end
        end
      end
      [found, any]
    end

    # @rbs found: Hash[String, Set[String]]
    # @rbs name: String
    # @rbs value: Prism::Node
    #: (Hash[String, Set[String]], String, Prism::Node) -> void
    def self.give(found, name, value)
      held = named(value) or return

      found[name] = found.fetch(name, Set.new) | held
    end

    # The last name of the constant that a value names, ANY for a value
    # that may be any class, and nil for one that is none of the project's.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> Set[String]?
    def self.named(value)
      return Set[value.name.to_s] if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)

      Set[ANY] if value.is_a?(Prism::LocalVariableReadNode) || value.is_a?(Prism::InstanceVariableReadNode) || (value.is_a?(Prism::CallNode) && !value.slice.match?(NEW))
    end

    # @rbs name: String
    #: (String) -> String
    def self.last(name) = name.split("::").last.to_s

    private_class_method :given, :put?, :held, :constant, :placed, :stands?, :give, :named, :last
  end
end
