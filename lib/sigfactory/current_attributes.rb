# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "class_checks"
require_relative "closed_world"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The reader of an attribute of a subclass of
  # ActiveSupport::CurrentAttributes, from every write of it in the code
  # sigfactory reads. It is pure: the attributes, the calls the checker
  # reached, and the names in the checked text in; a decision for the
  # reader on the instance and on the class out. It knows no checker, no
  # file, and no Rails.
  #
  # The type it gives is used only in the rounds, as a hidden signature
  # like NIL_SIGNATURE, never in the file: a direct read of the reader
  # (`Current.user`, `@u = Current.user`) stays untyped at check time, so
  # it is no finding where the value can be nil. The win is downstream,
  # where a read goes on to call a method that nil does not answer
  # (`Current.user.books`): the rounds resolve it to a type that names
  # neither the value class nor nil, written to the file and sound because
  # the line raises if the value is nil. Workspace marks the hidden type
  # with an interface under Sigfactory (Workspace.current_hidden) so that
  # every decision whose type still names it is written untyped
  # (Workspace.clear_current).
  #
  # Active Support keeps an attribute in the one instance of the class for
  # the current execution context, which starts empty and is reset before
  # each request and each job, so a read gives a value some write stored
  # in that context, or nil. The writes are the calls of the attribute's
  # writer, on the instance or on the class, which hands it to the
  # instance. So the reader gives the union of what every such call
  # passes, with nil. It stands on the condition of the closed world
  # (Parameters::CLOSED_WORLD): no code outside the files sigfactory checks
  # writes the attribute. Every way in that the checker does not resolve
  # keeps the reader untyped: an attribute that no plain statement of the
  # class names, since its default is a value too, a reader or a writer
  # that the app defines itself, a call the checker could not resolve, a
  # name that something may call, a call of the send family, and
  # `attributes` and `attributes=`, which write attributes by a key that
  # is a value. `set` and `with` write the ones that their keywords name.
  #
  # A writer of the app's own that hands its value on before anything else
  # stores what each call of it passes, as Active Support's own does:
  #
  #     def session=(value)
  #       super
  #       self.user = value.user if value
  #     end
  module CurrentAttributes
    # One attribute: the class, as the checker names it ("::Current"), the
    # reader's name, and why every write is not seen, nil when it is.
    Attribute = Data.define(
      :owner, #: String
      :name, #: String
      :open #: String?
    )

    # The methods that write attributes by a key that is a value.
    BY_KEY = %w[attributes attributes=].freeze #: Array[String]

    # The methods that write the attributes that their keywords name.
    BY_KEYWORD = %w[set with].freeze #: Array[String]

    # What the texts may call on the class besides its attributes and its
    # own methods. Any other call may hand out the one instance, or define
    # the reader again.
    ON_CLASS = %w[set with reset resets before_reset after_reset reset_all].freeze #: Array[String]

    # The statements of the class's own body that write no attribute and
    # define no reader or writer of one that current_open does not see.
    IN_BODY = %w[attribute delegate resets before_reset after_reset private protected public].freeze #: Array[String]

    # What a method of the class may call on itself to reach the store of
    # its attributes, or to hand itself out.
    ON_SELF = %w[attributes attributes= send __send__ public_send method public_method instance_eval instance_exec instance_variable_get
                 instance_variable_set remove_instance_variable instance_variables define_singleton_method singleton_class extend class instance
                 instance_values with_options try try! itself tap then yield_self binding eval dup clone deep_dup presence].freeze #: Array[String]

    # The methods and the callbacks of a test that a framework runs and
    # whose value it drops.
    HOOKS = %w[setup teardown before after before_setup after_setup before_teardown after_teardown before_reset after_reset resets].freeze #: Array[String]

    # The files of the tests, whose framework runs a method or a block of HOOKS.
    TESTS = %r{\A(?:.*/)?(?:test|spec)/} #: Regexp

    # The calls whose block runs on the one instance.
    ON_INSTANCE = %w[before_reset after_reset resets].freeze #: Array[String]

    # The calls that ask for a method, or define one, by its name.
    NAMING = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, :define_method, :define_singleton_method, :alias_method].freeze #: Array[Symbol]

    LEFT = "so sigfactory leaves it untyped" #: String

    # The methods of a Hash that read it and give another value, never
    # the hash itself: a value used only so cannot be the store a key
    # writes into.
    READS = %w[[] fetch dig key? has_key? include? member? value? has_value? keys values size length count empty? any?
               none? all? each each_pair each_key each_value map flat_map filter_map select reject find detect min_by
               max_by sort_by sum to_a == != slice except merge reject transform_values transform_keys stringify_keys
               symbolize_keys with_indifferent_access as_json to_json].freeze #: Array[String]

    # The assertions of Minitest and Active Support that compare what they
    # are given and keep nothing of it.
    ASSERTIONS = %w[assert_equal assert_not_equal refute_equal assert_includes assert_not_includes refute_includes assert_nil
                    assert_not_nil refute_nil assert_empty assert_not_empty refute_empty].freeze #: Array[String]

    # The classes whose methods every object answers, the instance of a
    # class of attributes too.
    EVERY_OBJECT = %w[Object Kernel BasicObject CurrentAttributes].freeze #: Array[String]

    # What the texts say of a class: the attributes that its plain
    # statements name, and those whose writer the class defines once, with a
    # `super` that hands the value on before anything else.
    Stated = Data.define(
      :names, #: Set[String]
      :handing #: Set[String]
    )

    # A signature file with the types of the rows in place of `untyped`, or
    # nil where it names none of them. A member of several lines says more
    # than one thing and stays.
    # @rbs text: String
    # @rbs rows: Array[Results::Held]
    #: (String, Array[Results::Held]) -> String?
    def self.signed(text, rows)
      types = rows.to_h { [[_1.owner.delete_prefix("::"), _1.singleton ? "self.#{_1.name}" : _1.name], _1.type] }
      owner = nil #: String?
      lines = text.lines
      read = lines.each_with_index.map do |line, i|
        owner = line[/\A(?:class|module) (?:::)?([\w:]+)/, 1] || owner unless line.start_with?(" ")
        next line if owner.nil? || lines[i + 1]&.match?(/\A\s*\|/)

        name = line[/\A\s*(?:%a\{[^}]*\} )*(?:private )?def ((?:self\.)?[^\s:]+): .*-> untyped$/, 1] || line[/\A\s*(@\w+): untyped$/, 1]
        type = types.fetch([owner, name.to_s], nil) or next line
        line.sub(/untyped$/) { type }
      end.join
      read unless read == text
    end

    # What the texts say of each class that names an attribute or defines a
    # writer, by the name that the class statements around it give.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Hash[String, Stated]
    def self.stated(texts)
      names = Hash.new { |found, owner| found[owner] = Set.new } #: Hash[String, Set[String]]
      writers = Hash.new { |found, key| found[key] = [] } #: Hash[[String, String], Array[bool]]
      texts.each do |text|
        next unless text.match?(/\battribute\b|\bdef \w+=/)

        pending = [[Trees.parse(text).value, []]] #: Array[[Prism::Node, Array[String]]]
        pending.each do |node, nesting|
          case node
          when Prism::ClassNode, Prism::ModuleNode then nesting = [*nesting, node.constant_path.slice.delete_prefix("::")]
          when Prism::DefNode
            writers[[nesting.join("::"), node.name.to_s.delete_suffix("=")]] << hands_on?(node) if node.name.end_with?("=")
            next
          when Prism::CallNode
            given = node.arguments&.arguments || [] #: Array[Prism::Node]
            given.each { names[nesting.join("::")] << _1.unescaped if _1.is_a?(Prism::SymbolNode) } if node.name == :attribute && node.receiver.nil? && given.all?(Prism::SymbolNode)
          end
          pending.concat(node.compact_child_nodes.map { [_1, nesting] })
        end
      end
      handing = writers.select { |_, each| each == [true] }.keys.group_by(&:first).transform_values { |each| each.to_set(&:last) }
      (names.keys | handing.keys).to_h { |owner| [owner, Stated.new(names: names.fetch(owner, Set.new), handing: handing.fetch(owner, Set.new))] }
    end

    # Where a text does with a class of these attributes something other than
    # read, write, and call what the class itself defines, by class. The one
    # instance holds its attributes in a Hash, so code that gets hold of it
    # may write any of them with no writer, and code that opens the class by
    # a block may define the reader again or state a default. The class is
    # known by the last name of its path, as every mention of it ends.
    # @rbs texts: Hash[String, String]
    # @rbs known: Hash[String, Set[String]] -- the names of each class's attributes and own methods
    # @rbs unread: Set[String] -- the paths of the texts whose calls the checker does not show, where a write is more than a mention too
    #: (Hash[String, String], Hash[String, Set[String]], ?unread: Set[String]) -> Hash[String, String]
    def self.loose(texts, known, unread: Set.new)
      found = {} #: Hash[String, String]
      last = known.keys.group_by { _1.split("::").last.to_s }
      mention = /\b(?:#{Regexp.union("CurrentAttributes", *last.keys)})\b/
      # In a string, the name that code may stand around: a word after it
      # that no code has there makes it prose ("Current password"). The name
      # alone gives the class at most, and a call on that has no type.
      hooks = hooks(texts)
      coded = /(?!\A(?:::)?\w+\z)\b(#{Regexp.union("CurrentAttributes", *last.keys)})\b(?! +(?!(?:if|unless|and|or|then|while|until|do|rescue|in)\b)\w)/
      # The text that a template writes out runs only where code takes the page
      # for code again, and there a write has a call on the class.
      paged = /\b(#{Regexp.union("CurrentAttributes", *last.keys)})\b(?=\s*(?:&?\.|::)\s*\w)/
      texts.each do |path, text|
        next unless text.match?(mention)

        root = Trees.parse(text).value
        dropped = dropped(root, TESTS.match?(path) ? hooks : hooks & ON_INSTANCE)
        written = Set.new.compare_by_identity #: Set[Prism::Node]
        pending = [[root, nil]] #: Array[[Prism::Node, Prism::Node?]]
        pending.each do |node, parent|
          written << written_out(node) if node.is_a?(Prism::CallNode) && node.name == :safe_append=
          name = node.name.to_s if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
          at = "line #{node.location.start_line} of #{path}"
          if node.is_a?(Prism::StringNode) || node.is_a?(Prism::XStringNode)
            node.unescaped.scrub.scan(written.include?(node) ? paged : coded).flatten.uniq.each do |said|
              last.fetch(said.to_s, known.keys).each { found[_1] ||= "the string at #{at} names #{said}, and may be run as code" }
            end
          end
          if name == "CurrentAttributes" && !parent.is_a?(Prism::ClassNode) && !(parent.is_a?(Prism::CallNode) && parent.name == :reset_all)
            known.each_key { found[_1] ||= "#{at} takes the class of every such class" }
          end
          last.fetch(name.to_s, []).each do |owner|
            next if node.is_a?(Prism::ConstantPathNode) && another?(node, owner, texts)

            found[owner] ||= "#{at} does more with #{owner} than read and write it" unless plain_mention?(node, parent, dropped, known.fetch(owner))
            found[owner] ||= "#{at} writes an attribute of #{owner} where the checker does not read" if unread.include?(path) && parent.is_a?(Prism::CallNode) && (parent.name.end_with?("=") || BY_KEYWORD.include?(parent.name.to_s))
          end
          if node.is_a?(Prism::ClassNode) && (owners = last[node.constant_path.slice.split("::").last.to_s])
            line = own_reach(node, dropped)
            owners.each { found[_1] ||= "line #{line} of #{path} may reach every attribute of #{_1}" } if line
          end
          pending.concat(node.compact_child_nodes.map { [_1, node] })
        end
      end
      found
    end

    # The string that a compiled template appends to its page, as
    # `@output_buffer.safe_append='<p>'.freeze` does, or the call itself.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node
    def self.written_out(node)
      return node unless node.receiver.is_a?(Prism::InstanceVariableReadNode) && node.receiver.slice == "@output_buffer"

      value = node.arguments&.arguments&.first || node
      value = value.receiver || value if value.is_a?(Prism::CallNode) && value.name == :freeze
      value
    end

    # The calls of a text whose value nothing takes. The last statement of a
    # def or a block is its value, but where a test's framework runs it, and
    # one in brackets or in a branch is the value of what holds it.
    # hooks are the names that a framework runs.
    # @rbs root: Prism::Node
    # @rbs hooks: Array[String]
    #: (Prism::Node, Array[String]) -> Set[Prism::Node]
    def self.dropped(root, hooks)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      pending = [[root, true]] #: Array[[Prism::Node, bool]]
      pending.each do |node, unused|
        found << node if unused && (node.is_a?(Prism::CallNode) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode))
        case node
        when Prism::StatementsNode
          pending.concat(node.body.map { |each| [each, unused || !each.equal?(node.body.last)] })
        when Prism::ProgramNode, Prism::ParenthesesNode, Prism::ElseNode, Prism::ClassNode, Prism::ModuleNode
          pending.concat(node.compact_child_nodes.map { |each| [each, unused && !each.is_a?(Prism::ConstantPathNode)] })
        when Prism::IfNode, Prism::UnlessNode
          pending.concat(node.compact_child_nodes.map { |each| [each, unused && !each.equal?(node.predicate)] })
        when Prism::BeginNode
          pending.concat(node.compact_child_nodes.map { |each| [each, unused || each.is_a?(Prism::EnsureNode)] })
        when Prism::EnsureNode then pending.concat(node.compact_child_nodes.map { |each| [each, true] })
        when Prism::RescueNode
          pending.concat(node.compact_child_nodes.map { |each| [each, unused && (each.equal?(node.statements) || each.equal?(node.subsequent))] })
        when Prism::DefNode
          pending.concat(node.compact_child_nodes.map { |each| [each, each.equal?(node.body) && hooks.include?(node.name.to_s)] })
        when Prism::CallNode
          pending.concat((node.compact_child_nodes - [node.block]).map { |each| [each, false] })
          block = node.block or next
          hook = node.receiver.nil? && hooks.include?(node.name.to_s) && block.is_a?(Prism::BlockNode)
          pending.concat(block.is_a?(Prism::BlockNode) ? block.compact_child_nodes.map { |each| [each, hook && each.equal?(block.body)] } : [[block, false]])
        else pending.concat(node.compact_child_nodes.map { |each| [each, false] })
        end
      end
      found
    end

    # The names of HOOKS that a framework alone runs: no text has a method of
    # the name that takes a block or an argument, takes what one gives, or asks
    # for one by its name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]
    def self.hooks(texts)
      taken = Set.new #: Set[String]
      word = /\b(?:#{Regexp.union(HOOKS)})\b/
      texts.each_value do |text|
        next unless text.match?(word)

        root = Trees.parse(text).value
        dropped = dropped(root, HOOKS)
        pending = [[root, nil]] #: Array[[Prism::Node, Prism::DefNode?]]
        pending.each do |node, within|
          case node
          when Prism::DefNode
            within = node
            taken << node.name.to_s if node.parameters
          when Prism::YieldNode then taken << within.name.to_s if within
          when Prism::SuperNode, Prism::ForwardingSuperNode then taken << within.name.to_s if within && !dropped.include?(node)
          when Prism::CallNode
            taken << node.name.to_s unless dropped.include?(node) || node.block || node.arguments
            taken.merge((node.arguments&.arguments || []).map { Outline.literal_name(_1).to_s }) if NAMING.include?(node.name)
          when Prism::AliasMethodNode then taken << Outline.literal_name(node.new_name).to_s << Outline.literal_name(node.old_name).to_s
          end
          pending.concat(node.compact_child_nodes.map { [_1, within] })
        end
      end
      HOOKS - taken.to_a
    end

    # Whether a path names another class than the owner at the top, as
    # `ActiveStorage::Current` does: Ruby looks a path up in what stands
    # before it, and finds a constant of the top there only through Object.
    # The names before it may be Object where a text writes one of them.
    # @rbs node: Prism::ConstantPathNode
    # @rbs owner: String
    # @rbs texts: Hash[String, String]
    #: (Prism::ConstantPathNode, String, Hash[String, String]) -> bool
    def self.another?(node, owner, texts)
      parent = node.parent or return false
      before = Outline.written(parent).to_s.split("::").reject(&:empty?)
      return false if owner.delete_prefix("::").include?("::") || before.empty? || before.include?("Object")

      named = /\b(?:#{Regexp.union(before)})\b/
      set = /\bconst_set\b(?!\W+(?!(?:#{Regexp.union(before)})\b)[A-Z]\w*\W*,)/
      texts.none? { |_, text| text.match?(set) || (text.match?(named) && writes_constant?(text, before)) }
    end

    # Whether a text writes a constant of one of the names.
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> bool
    def self.writes_constant?(text, names)
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      pending.any? do |node|
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode,
             Prism::ConstantPathTargetNode
          names.include?(node.name.to_s)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
          names.include?(node.target.name.to_s)
        end
      end
    end

    # Whether a mention of the class only names it to read an attribute, to
    # write one, to call a method of its own, or to open its body. The
    # checker lists no call of the writer for `Current.user ||= one` or
    # `Current.user, one = both`, so neither is such a mention.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs dropped: Set[Prism::Node]
    # @rbs known: Set[String]
    #: (Prism::Node, Prism::Node?, Set[Prism::Node], Set[String]) -> bool
    def self.plain_mention?(node, parent, dropped, known)
      case parent
      when Prism::ClassNode then node.equal?(parent.constant_path)
      when Prism::ConstantPathNode then true
      when Prism::CallNode
        name = parent.name.to_s
        return false unless node.equal?(parent.receiver) && !parent.block.is_a?(Prism::BlockArgumentNode)
        # What reset gives back is the Hash that holds the attributes.
        return dropped.include?(parent) if name.start_with?("reset") && name != "resets"

        return false if ON_INSTANCE.include?(name) && !quiet?(parent, dropped)

        known.include?(name) || ON_CLASS.include?(name)

      else false
      end
    end

    # The first line of the class's own body that may write an attribute by
    # a key, hand its object out, or define a method by a call, nil when
    # none does.
    # @rbs node: Prism::ClassNode
    # @rbs dropped: Set[Prism::Node]
    #: (Prism::ClassNode, Set[Prism::Node]) -> Integer?
    def self.own_reach(node, dropped)
      body = node.body
      reach(body, node, false, dropped) if body
    end

    # Whether what a call hands the class to run on its instance is written
    # there and reaches no attribute by a key.
    # @rbs call: Prism::CallNode
    # @rbs dropped: Set[Prism::Node]
    #: (Prism::CallNode, Set[Prism::Node]) -> bool
    def self.quiet?(call, dropped)
      given = [*call.arguments&.arguments, *call.block]
      given.all? { |each| each.is_a?(Prism::SymbolNode) || ((each.is_a?(Prism::BlockNode) || each.is_a?(Prism::LambdaNode)) && reach(each, call, true, dropped).nil?) }
    end

    # The first line under a node that may do so. inside says that it runs on
    # the instance.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node
    # @rbs inside: bool
    # @rbs dropped: Set[Prism::Node]
    #: (Prism::Node, Prism::Node, bool, Set[Prism::Node]) -> Integer?
    def self.reach(node, parent, inside, dropped)
      pending = [[node, parent, inside]] #: Array[[Prism::Node, Prism::Node, bool]]
      pending.each do |each, parent, inside|
        case each
        when Prism::ClassNode, Prism::ModuleNode then next
        when Prism::SingletonClassNode, Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode
          return each.location.start_line if each.is_a?(Prism::SingletonClassNode) || each.name == :@attributes
        when Prism::SelfNode
          return each.location.start_line unless parent.is_a?(Prism::DefNode) || (parent.is_a?(Prism::CallNode) && parent.receiver.equal?(each))
        when Prism::CallNode
          own = each.receiver.nil? || each.receiver.is_a?(Prism::SelfNode)
          return each.location.start_line if own && each.name.start_with?("reset") && each.name != :resets && !dropped.include?(each)
          return each.location.start_line if own && !inside && each.name == :delegate && !told?(each)
          return each.location.start_line if own && (inside ? ON_SELF.include?(each.name.to_s) : !IN_BODY.include?(each.name.to_s))
        end
        within = inside || each.is_a?(Prism::DefNode) || each.is_a?(Prism::BlockNode)
        pending.concat(each.compact_child_nodes.map { [_1, each, within] })
      end
      nil
    end

    # Whether a delegate line names a target that is no way to the store.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.told?(call)
      pairs = (call.arguments&.arguments || []).flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements : [] } #: Array[Prism::Node]
      targets = pairs.filter_map { _1.value if _1.is_a?(Prism::AssocNode) && Outline.literal_name(_1.key) == "to" }
      name = Outline.literal_name(targets.first).to_s
      targets.one? && pairs.all?(Prism::AssocNode) && name.match?(/\A[a-z]\w*\z/) && !name.start_with?("reset") && !ON_SELF.include?(name)
    end

    # Whether a writer starts with a `super` that hands its value on, and
    # has no other. A check of the value's class may stand ahead of it, as
    # `raise TypeError unless Session === value`: it raises or does nothing.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.hands_on?(node)
      body = node.body
      taken = node.parameters
      return false unless node.receiver.nil? && body.is_a?(Prism::StatementsNode) && taken && taken.compact_child_nodes.one? && (value = taken.requireds.first).is_a?(Prism::RequiredParameterNode)

      supers = [body] #: Array[Prism::Node]
      supers.each { supers.concat(_1.compact_child_nodes) }
      supers = supers.select { _1.is_a?(Prism::SuperNode) || _1.is_a?(Prism::ForwardingSuperNode) }
      first = body.body.drop_while { ClassChecks.guard?(_1) }.first
      return false unless supers.one? && supers.first.equal?(first)
      return true unless first.is_a?(Prism::SuperNode)

      given = first.arguments&.arguments || []
      given.one? && (one = given.first).is_a?(Prism::LocalVariableReadNode) && one.name == value.name
    end

    # The lines of the text where every call of a reader
    # named `attributes` with a receiver and no argument gives a value that
    # is only read: the receiver of a method of READS, an operand of `||`
    # or `&&` whose value is so, or a local variable that is written with
    # it and whose every read in its def is so. Such a call cannot hand
    # out the attributes of a CurrentAttributes for a key to write, so an
    # untyped one leaves the readers closed. Neither can a call on self in a
    # def of some other class, whose self is never the instance; `loose`
    # reads the class itself. A def that the texts give the name of an
    # assertion may keep what it is given, so its name is in own.
    # @rbs path: String
    # @rbs text: String
    # @rbs own: Set[String]
    #: (String, String, ?Set[String]) -> Array[[String, Integer]]
    def self.read_only_lines(path, text, own = Set.new)
      return [] unless text.include?("attributes")

      tree = Tree.new(parents: {}, scopes: {}, calls: [])
      root = Trees.parse(text).value
      index(tree, root, nil, root)
      lines = tree.calls.group_by { _1.location.start_line }
      lines.select { |_line, found| found.all? { on_self?(tree, _1) || (_1.name == :attributes && read?(tree, _1, 0, own)) } }.keys.map { [path, _1] }
    end

    # Each node's parent and the def it is written in, by object id, and
    # the calls of a reader named `attributes` and of its writer.
    Tree = Data.define(
      :parents, #: Hash[Integer, Prism::Node]
      :scopes, #: Hash[Integer, Prism::Node]
      :calls #: Array[Prism::CallNode]
    )

    # @rbs tree: Tree
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs scope: Prism::Node
    #: (Tree, Prism::Node, Prism::Node?, Prism::Node) -> void
    def self.index(tree, node, parent, scope)
      tree.parents[node.object_id] = parent if parent
      tree.scopes[node.object_id] = scope
      tree.calls << node if node.is_a?(Prism::CallNode) && ((node.name == :attributes && node.arguments.nil? && node.block.nil?) || node.name == :attributes=)
      inner = node.is_a?(Prism::DefNode) ? node : scope
      node.compact_child_nodes.each { index(tree, _1, node, inner) }
    end

    # Whether the call is on the self of a def that stands in a class or
    # module of its own, with no block around the call that may run on
    # another object.
    # @rbs tree: Tree
    # @rbs node: Prism::CallNode
    #: (Tree, Prism::CallNode) -> bool
    def self.on_self?(tree, node)
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      around = tree.parents[node.object_id]
      around = tree.parents[around.object_id] until around.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::BlockNode) || around.is_a?(Prism::LambdaNode)
      return false unless around.is_a?(Prism::DefNode) && around.receiver.nil?

      # `private def one` is an argument of a call in the body.
      holder = tree.parents[around.object_id]
      holder = tree.parents[holder.object_id] until holder.nil? || !passes_def?(holder)
      (holder.is_a?(Prism::ClassNode) || holder.is_a?(Prism::ModuleNode)) && !EVERY_OBJECT.include?(holder.constant_path.slice.split("::").last.to_s)
    end

    # Whether a def under the node still stands in the body around the node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.passes_def?(node) = node.is_a?(Prism::StatementsNode) || node.is_a?(Prism::ArgumentsNode) || (node.is_a?(Prism::CallNode) && node.receiver.nil?)

    # Whether the value of the node is only read. depth bounds the walk
    # through operands and locals.
    # @rbs tree: Tree
    # @rbs node: Prism::Node
    # @rbs depth: Integer
    # @rbs own: Set[String]
    #: (Tree, Prism::Node, Integer, Set[String]) -> bool
    def self.read?(tree, node, depth, own)
      return false if depth > 8

      parent = tree.parents[node.object_id]
      case parent
      when Prism::CallNode
        parent.receiver.equal?(node) && READS.include?(parent.name.to_s)
      when Prism::ArgumentsNode
        call = tree.parents[parent.object_id]
        call.is_a?(Prism::CallNode) && call.receiver.nil? && ASSERTIONS.include?(call.name.to_s) && !own.include?(call.name.to_s)
      when Prism::StatementsNode
        # A statement list gives its last value; one in the middle is dropped.
        !parent.body.last.equal?(node) || read?(tree, parent, depth + 1, own)
      when Prism::OrNode, Prism::AndNode, Prism::ParenthesesNode
        read?(tree, parent, depth + 1, own)
      when Prism::LocalVariableWriteNode
        uses = [] #: Array[Prism::Node]
        local_uses(tree.scopes.fetch(node.object_id), parent.name, uses)
        uses.all? { _1.is_a?(Prism::LocalVariableReadNode) && read?(tree, _1, depth + 1, own) }
      else
        false
      end
    end

    # Every node in the scope that reads or writes the local variable,
    # other than its plain writes.
    # @rbs at: Prism::Node
    # @rbs name: Symbol
    # @rbs uses: Array[Prism::Node]
    #: (Prism::Node, Symbol, Array[Prism::Node]) -> void
    def self.local_uses(at, name, uses)
      case at
      when Prism::LocalVariableReadNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
           Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
        uses << at if at.name == name
      end
      at.compact_child_nodes.each { local_uses(_1, name, uses) }
    end

    # @rbs attributes: Array[Attribute]
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs unchecked: Hash[String, String]
    # @rbs read_only: Array[[String, Integer]]
    # @rbs plain: ^(String) -> String -- the type of a value, with none of the names that the rounds alone declare
    #: (Array[Attribute], Array[Parameters::Call], Array[Parameters::Name], Hash[String, String], ?read_only: Array[[String, Integer]], ?plain: ^(String) -> String) -> Array[Results::Decision]
    def self.decide(attributes, calls, names, unchecked, read_only: [], plain: ->(type) { type })
      by_name = calls.group_by(&:name)
      attributes.flat_map do |attribute|
        type, reason = reader(attribute, by_name, calls, names, unchecked, read_only.to_set, plain)
        [false, true].map do |singleton|
          Results::Decision.new(owner: attribute.owner, name: attribute.name, singleton:, type:, reason:, pure: false, steady: false, takes: nil)
        end
      end
    end

    # @rbs attribute: Attribute
    # @rbs by_name: Hash[String, Array[Parameters::Call]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs unchecked: Hash[String, String]
    # @rbs read_only: Set[[String, Integer]]
    # @rbs plain: ^(String) -> String
    #: (Attribute, Hash[String, Array[Parameters::Call]], Array[Parameters::Call], Array[Parameters::Name], Hash[String, String], Set[[String, Integer]], ^(String) -> String) -> [String?, String?]
    def self.reader(attribute, by_name, calls, names, unchecked, read_only, plain)
      reason = opening(attribute, by_name, calls, names, unchecked, read_only)
      return [nil, reason] if reason

      writer = "#{attribute.name}="
      targets = ["#{attribute.owner}##{writer}", "#{attribute.owner}.#{writer}"]
      types = [] #: Array[String]
      by_name.fetch(writer, []).each do |call|
        next unless call.reached.intersect?(targets)

        value = call.arguments.first
        return [nil, "the call at #{call.path}:#{call.line} passes no plain value to #{writer}, #{LEFT}"] if value.nil? || call.spread
        return [nil, "the value written at #{call.path}:#{call.line} is untyped, #{LEFT}"] if Parameters::ANY.include?(value[1]) || value[1].include?("untyped")

        types << plain.call(value[1])
      end
      BY_KEYWORD.flat_map { by_name.fetch(_1, []) }.each do |call|
        value = call.keywords[attribute.name] if on?(attribute, call)
        next unless value
        return [nil, "the value written at #{call.path}:#{call.line} is untyped, #{LEFT}"] if value.include?("untyped") || Parameters::ANY.include?(value)

        types << plain.call(value)
      end
      return [nil, "no call the checker read writes #{attribute.name}, #{LEFT}"] if types.empty?

      [Results.union(types + ["nil"]), nil]
    end

    # The first way a write may come in that the checker does not show.
    # @rbs attribute: Attribute
    # @rbs by_name: Hash[String, Array[Parameters::Call]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs unchecked: Hash[String, String]
    # @rbs read_only: Set[[String, Integer]]
    #: (Attribute, Hash[String, Array[Parameters::Call]], Array[Parameters::Call], Array[Parameters::Name], Hash[String, String], Set[[String, Integer]]) -> String?
    def self.opening(attribute, by_name, calls, names, unchecked, read_only)
      return "#{attribute.open}, #{LEFT}" if attribute.open

      writer = "#{attribute.name}="
      # The reader's own name only reads, as `attribute :user` itself names
      # it; a write by name spells the writer.
      named = names.find { %w[symbol string].include?(_1.how) && _1.name == writer }
      return "#{named.name} is named at #{named.path}:#{named.line}, and something may write it by that name, #{LEFT}" if named

      ran = names.find { _1.how == "run" && [nil, writer].include?(_1.name) }
      return "the code run at #{ran.path}:#{ran.line} may write it, #{LEFT}" if ran

      # A send with no receiver runs on the class it is written in; one with
      # a receiver is a call that `sent` weighs by the receiver's type.
      dynamic = names.find { %w[dynamic public].include?(_1.how) && _1.owner == attribute.owner && [nil, 1].include?(_1.passes) }
      return "a call at #{dynamic.path}:#{dynamic.line} names the method it calls at run time, #{LEFT}" if dynamic

      # A writer takes one argument, and a call with another count raises
      # before it writes, as Parameters.accepts? reads a public method.
      sent = calls.find { Parameters.by_name_on_any?(_1, Set[attribute.owner]) && (_1.spread || !_1.keywords.empty? || _1.arguments.size - 1 == 1) }
      return "a call of #{sent.name} at #{sent.path}:#{sent.line} names its method at run time, #{LEFT}" if sent

      open = by_name.fetch(writer, []).find { _1.kind != "typed" }
      return "the checker could not resolve the call at #{open.path}:#{open.line} (#{open.kind}), which may write it, #{LEFT}" if open

      BY_KEY.each do |name|
        keyed = by_name.fetch(name, []).find do |call|
          # An untyped reader whose value is only read writes no key.
          kept = read_only.include?([call.path, call.line])
          on?(attribute, call) || (call.kind != "typed" && !kept)
        end
        return "the call of #{name} at #{keyed.path}:#{keyed.line} may write attributes by key, #{LEFT}" if keyed
      end
      spelled = BY_KEYWORD.flat_map { by_name.fetch(_1, []) }.find do |call|
        # A plain Hash or a splat may hold any key.
        unsaid = !call.arguments.empty? || !call.spread.nil?
        on?(attribute, call) ? unsaid : call.kind != "typed" && (unsaid || call.keywords.key?(attribute.name))
      end
      return "the call of #{spelled.name} at #{spelled.path}:#{spelled.line} may write it by its name, #{LEFT}" if spelled

      path = unchecked.fetch(writer, nil)
      return "#{path} names #{writer}, and the checker gave no answer for that file, #{LEFT}" if path

      nil
    end

    # Whether the call runs on the class of the attribute, or on its
    # instance.
    # @rbs attribute: Attribute
    # @rbs call: Parameters::Call
    #: (Attribute, Parameters::Call) -> bool
    def self.on?(attribute, call)
      [call.receiver_type.to_s, *call.reached].any? { _1.match?(/(?<![\w:])#{Regexp.escape(attribute.owner)}(?![\w:])/) }
    end
  end
end
