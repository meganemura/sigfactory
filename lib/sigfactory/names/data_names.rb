# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require "set"
require_relative "../closed_world"
require_relative "../outline"
require_relative "../redefined"

module Sigfactory
  # The literals that a call takes as plain data: `params[:period]`,
  # `describe "link_post"`, `before_action :set_book, only: :create`. A
  # symbol or a string may be the name by which code runs a method, so a
  # method of the app keeps its parameters untyped where a text spells its
  # name (Parameters). The calls of the lists below compare such a value,
  # look it up, show it, or make a method, a column, or a test of it, and
  # neither call a method by it nor hand it on to code that may.
  #
  # A name may still get out of such a call and come back as a value: the
  # columns of a table, the members of a Data, the keys of what `permit`
  # gives. It runs a method then only where a send or a macro takes it as a
  # value, and each such place counts by itself (Parameters, SettledSends,
  # DataNames.takes_value?).
  #
  # Each entry is a claim on the body of that method of Ruby, Rails, RSpec,
  # Minitest, Mocha, or WebMock, read there. So each literal comes with the
  # name that the call goes by, and the caller takes it for a name again
  # where the app defines a method of that name.
  #
  # It knows Prism, and nothing of Steep, files, or the app.
  module DataNames
    # Every literal argument, and those in a written list.
    ALL = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].freeze #: Array[Integer]

    # The calls with no receiver, each with the places of its arguments that
    # are data. A test's text names the test, or is compared. `Minitest` makes
    # `test_payload` of `test "payload"`, which is another name. factory_bot
    # keeps the name of a `trait` and compares it.
    OWN = {
      test: [0], assert_equal: [0, 1], assert_not_equal: [0, 1], refute_equal: [0, 1], assert_match: [0, 1], assert_includes: [1], eq: [0], eql: [0],
      require_relative: [0], require: [0], trait: [0], attr_reader: ALL, attr_writer: ALL, attr_accessor: ALL,
      create_table: [0], drop_table: [0], rename_table: [0, 1], add_column: [0, 1, 2], remove_column: [0, 1, 2], rename_column: [0, 1, 2], change_column: [0, 1, 2],
      change_column_null: [0, 1], change_column_default: [0, 1], add_index: [0, 1], remove_index: [0, 1], add_foreign_key: [0, 1], remove_foreign_key: [0, 1],
      add_reference: [0, 1], remove_reference: [0, 1], add_timestamps: [0]
    }.freeze #: Hash[Symbol, Array[Integer]]

    # The calls that keep the text of a group or an example of RSpec.
    TOLD = %i[describe context feature it specify example scenario].freeze #: Array[Symbol]

    # The calls of a test that put a stand-in where the method was, by which
    # nothing runs the method itself. What hands on the arguments of the
    # caller changes none of them.
    STUBS = %i[stubs expects receive have_received].freeze #: Array[Symbol]
    # The words of a text by which a stand-in gets hold of the method.
    WRAPS = %w[~and_wrap_original ~wrap_original].freeze #: Array[String]
    # What a key of `[]` asks: that no text holds a method object of a call
    # that takes a name, since such an object answers `[]` too, and
    # `method(:send)[:close, order]` runs close. A text gets one by a name.
    HELD = "~held" #: String
    SENDERS = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).map(&:to_s).freeze #: Array[String]
    # What stands before a word that takes the literal's place away where a
    # text spells it, and not only where the app defines it.
    SPELLED = "~" #: String

    # The filters of a controller and the checks of a model, whose on
    # is compared with the name of the context.
    FILTERS = %i[
      before_action after_action around_action prepend_before_action prepend_after_action prepend_around_action append_before_action append_after_action append_around_action
      skip_before_action skip_after_action skip_around_action rate_limit protect_from_forgery validate validates
    ].freeze #: Array[Symbol]
    COMPARED = %w[on].freeze #: Array[String]
    # The keywords whose value no method of a library takes for the name of a
    # method that it gives an argument. Where a method of the app takes one,
    # the value is one of its locals, and each place that may send a local
    # counts by itself.
    PLAIN_KEYS = %w[only except class disposition formats content_type param].freeze #: Array[String]

    # What stands before the words of a call by whose names a library may run
    # a method, but hands it no argument. Such a name counts for a method
    # that a call with none may run, whose body then holds the defaults. It
    # stands for a call in the body of a class alone (class_calls).
    BARE = "~bare" #: String
    # The macros that make the method of a name, and read a record or its class
    # by it.
    MADE = { attribute: ALL, belongs_to: [0], has_many: [0], has_one: [0], has_and_belongs_to_many: [0], enum: [0] }.freeze #: Hash[Symbol, Array[Integer]]
    # The macros whose names Active Support runs as callbacks, with a block at
    # most, and those whose names Active Model reads to check the value. The
    # callbacks of a save are left out: Active Admin has macros of the same
    # names that hand the method the record.
    RUN = (FILTERS + %i[before_validation after_validation after_commit after_create_commit after_update_commit after_destroy_commit after_save_commit after_rollback]).freeze #: Array[Symbol]
    # Their conditions, which run the same way.
    CONDITIONS = %w[if unless].freeze #: Array[String]

    # What stands before the name of a call on the object of the class around,
    # which the body of a def of that class makes outside every block. A method
    # that a class apart from it defines is then none that answers.
    ON_SELF = "=" #: String

    # What draws a route.
    ROUTES = %i[resources resource get post put patch delete match].freeze #: Array[Symbol]

    # What renders or sends, whose options pick a format or a header.
    RENDERS = %i[render render_to_string send_file send_data].freeze #: Array[Symbol]
    # `render :edit` names a template.
    TEMPLATED = %i[render render_to_string].freeze #: Array[Symbol]
    PICKED = %w[type status].freeze #: Array[String]

    # The helpers of a view that write an element, whose options are written
    # out as its attributes.
    ELEMENTS = %i[link_to button_to mail_to content_tag image_tag form_tag form_with submit_tag button_tag label_tag text_field_tag hidden_field_tag select_tag].freeze #: Array[Symbol]
    ATTRIBUTES = %w[id method name role type title style].freeze #: Array[String]

    # What gives the value under a key, on any object but a class. A method of
    # that name that calls a method by the key gives it no argument.
    KEYED = { "[]": [0], fetch: [0], dig: ALL, key?: [0], has_key?: [0], values_at: ALL }.freeze #: Hash[Symbol, Array[Integer]]
    # The same, and what picks a part, on what a request holds.
    PARTS = { require: ALL, permit: ALL, expect: ALL, include?: [0], delete: [0], slice: ALL, except: ALL }.freeze #: Hash[Symbol, Array[Integer]]
    REQUEST = %i[params session cookies flash].freeze #: Array[Symbol]

    # The methods of the table that a migration or a schema makes, whose
    # arguments are the names of its columns.
    COLUMNS = %i[
      string text integer bigint float decimal numeric boolean date time datetime timestamp binary blob json jsonb uuid inet column index references belongs_to
      remove rename change virtual
    ].freeze #: Array[Symbol]
    TABLES = %i[create_table change_table].freeze #: Array[Symbol]

    # The macros that make a method which hands its arguments on to the
    # method they name.
    FORWARDERS = %i[delegate helper_method def_delegator def_delegators def_instance_delegator def_instance_delegators def_single_delegator def_single_delegators].freeze #: Array[Symbol]

    # Whether a macro takes the name of a method that gets arguments from a
    # value, as `delegate(*Line.members, to: :line)` does.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.takes_value?(call)
      return false unless FORWARDERS.include?(call.name)

      (call.arguments&.arguments || []).any? do |each|
        case each
        when Prism::KeywordHashNode then false
        when Prism::SplatNode then !(list = each.expression).is_a?(Prism::ArrayNode) || list.elements.any? { !literal?(_1) }
        else !literal?(each) && !each.is_a?(Prism::ConstantReadNode) && !each.is_a?(Prism::ConstantPathNode)
        end
      end
    end

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::CallNode]
    def self.taking(tree)
      found = [] #: Array[Prism::CallNode]
      nodes = [tree] #: Array[Prism::Node]
      while (node = nodes.pop)
        found << node if node.is_a?(Prism::CallNode) && takes_value?(node)
        nodes.concat(node.compact_child_nodes)
      end
      found
    end

    # What the claims on the calls ask for and the texts do not leave: the
    # methods that a definition of the texts may give another body, and the
    # words of what would hand a method on.
    #
    # related gives, for each class of the booted app, the other classes whose
    # methods its objects run or that run its own.
    # @rbs names: Array[Parameters::Name]
    # @rbs texts: Hash[String, String]
    # @rbs related: Hash[String, Array[String]]
    #: (Array[Parameters::Name], Hash[String, String], ?Hash[String, Array[String]]) -> Array[String]
    def self.lost(names, texts, related = {})
      wanted = names.select { _1.how == "data" }.flat_map { asked(_1) }.uniq
      return wanted if wanted.empty?

      # A module of a gem that a text puts in is a library's code, as the
      # bodies that the lists speak of are.
      definitions = Redefined.definitions(texts).reject { _1.names.nil? && _1.label.match?(ClosedWorld::UNSEEN_BODY) }
      words = wanted.map { _1.delete_prefix(ON_SELF).split.first.to_s }.uniq
      spelled = Hash.new { |found, path| found[path] = Outline.spelled_names(Trees.parse(texts.fetch(path)).value, words).to_set } #: Hash[String, Set[String]]
      wanted.select do |asked|
        next holds_a_sender?(texts) if asked == HELD
        next texts.each_value.any? { |text| text.include?(asked.delete_prefix(SPELLED)) } if asked.start_with?(SPELLED)

        word, owner = asked.delete_prefix(ON_SELF).split
        definitions.any? { |each| ClosedWorld.gives_in_sight?(each, word.to_s) { spelled[each.path] } && !(owner && apart?(each, owner, related)) }
      end
    end

    # The words that would take the claim on a name away, a call on self with
    # the class that it is written in.
    # @rbs name: Parameters::Name
    #: (Parameters::Name) -> Array[String]
    def self.asked(name) = name.around.drop(1).map { |each| each.start_with?(ON_SELF) ? "#{each} #{name.owner}" : each }

    # Whether a definition is a def for the objects of a class that no object of
    # the owner is of. A module may be in any class, so its def is none.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs related: Hash[String, Array[String]]
    #: (Redefined::Definition, String, Hash[String, Array[String]]) -> bool
    def self.apart?(definition, owner, related)
      owners = definition.owners
      family = related[owner]
      return false if family.nil? || owners.nil? || owners.empty? || !definition.def || definition.singleton != false

      owners.map { "::#{_1.delete_prefix("::")}" }.all? { |each| each != owner && related.key?(each) && !family.include?(each) }
    end

    # Whether a text spells the name of a call that takes a name, as a name
    # and not as data: `form["method"]` holds no method. A string, such as the
    # label of `click_on "send"`, names a method only for a call that asks for
    # one by a name its text does not show.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.holds_a_sender?(texts)
      word = /\b(?:#{SENDERS.join("|")})\b/
      hows = texts.flat_map do |path, text|
        next [] unless text.match?(word)

        Parameters.names_in(path, text, data: true).filter_map { _1.how if SENDERS.include?(_1.name.to_s) }.uniq
      end
      return false unless hows.intersect?(%w[symbol string relay run])

      hows.intersect?(%w[symbol relay run]) || texts.each_value.any? { asks_for_a_method?(_1) }
    end

    # Whether a text asks for a method object by a name it does not show.
    # @rbs text: String
    #: (String) -> bool
    def self.asks_for_a_method?(text)
      words = ClosedWorld::METHOD_OBJECTS.join("|")
      return false unless text.match?(/\b(?:#{words})\b/)

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && ClosedWorld::METHOD_OBJECTS.include?(node.name)

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        next if given.empty? && node.block.nil?

        name = given.first
        spelled = name.unescaped if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
        return true if given.size != 1 || spelled.nil? || SENDERS.include?(spelled)
      end
      false
    end

    # The names without those that their call takes as data, which stay names
    # where the claim on the call is lost.
    # @rbs names: Array[Parameters::Name]
    # @rbs lost: Array[String]
    #: (Array[Parameters::Name], Array[String]) -> Array[Parameters::Name]
    def self.settled(names, lost)
      names.filter_map do |name|
        next name unless name.how == "data"

        taken = asked(name).intersect?(lost)
        name.with(how: name.around.first.to_s, around: Array.new(0), passes: taken ? nil : name.passes) if taken || name.passes
      end
    end

    # Each Ruby text with spaces in place of its comments and of the literals
    # that their call takes as data, for a reader that asks a text for a word:
    # the title of a test, or the name that a stub takes, runs nothing. A
    # literal that a macro runs with no argument stays. every holds all of the
    # app's texts, which may define such a call again.
    # @rbs texts: Hash[String, String]
    # @rbs every: Hash[String, String]
    #: (Hash[String, String], Hash[String, String]) -> Hash[String, String]
    def self.blanked(texts, every)
      trees = texts.select { |path, _| path.end_with?(".rb", ".rake") }.transform_values { Trees.of(_1) }.select { |_, result| result.success? }
      taken = trees.transform_values { |result| self.in(result.value).reject { |_, names| names.first == BARE } }
      names = taken.flat_map { |path, rows| rows.values.uniq.map { |asked| Parameters::Name.new(path:, line: 0, owner: nil, name: nil, how: "data", passes: nil, around: ["symbol", *asked]) } }
      gone = lost(names, every)
      texts.to_h do |path, text|
        result = trees[path] or next [path, text]
        rows = taken.fetch(path).reject { |_, asked| asked.map { _1.start_with?(ON_SELF) ? "#{_1} " : _1 }.intersect?(gone) }
        code = text.b
        (result.comments.map(&:location) + rows.keys.map(&:location)).each { |place| code[place.start_offset, place.length] = " " * place.length }
        [path, code.force_encoding(text.encoding)]
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.literal?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # Each literal of a tree that its call takes as data, by the node, with
    # the names whose definition in the app would take that away.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Hash[Prism::Node, Array[String]]
    def self.in(tree)
      found = {} #: Hash[Prism::Node, Array[String]]
      found.compare_by_identity
      nodes = [tree] #: Array[Prism::Node]
      selves = own_calls(tree)
      macros = class_calls(tree)
      while (node = nodes.pop)
        case node
        when Prism::CallNode
          own = selves.include?(node)
          taken = of(node)
          taken = taken.reject { |_, names| names.first == BARE } unless macros.include?(node)
          taken.each { |literal, names| found[literal] = own ? names.map { _1 == node.name.to_s ? "#{ON_SELF}#{_1}" : _1 } : names }
        # `config.filter_parameters += %i[token]` hides what a log shows.
        when Prism::CallOperatorWriteNode then spelled(node.value).each { found[_1] = [] } if node.read_name == :filter_parameters
        end
        nodes.concat(node.compact_child_nodes)
      end
      found
    end

    # The calls that stand in the body of a class or a module, or in the
    # `included` block there, by the node. The block of a library's own macro
    # may run on an object that answers the same words another way: in the
    # event of a state machine of AASM, after_commit hands on what the event got.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Prism::Node]
    def self.class_calls(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [[tree, false]] #: Array[[Prism::Node, bool]]
      while (node, inside = nodes.pop)
        case node
        when Prism::ClassNode, Prism::ModuleNode then nodes << [node.body, true] if node.body
        when Prism::DefNode, Prism::LambdaNode, Prism::SingletonClassNode then next
        when Prism::CallNode
          found << node if inside
          block = node.block
          nodes << [block.body, inside && node.name == :included && node.receiver.nil?] if block.is_a?(Prism::BlockNode) && block.body
        else node.compact_child_nodes.each { nodes << [_1, inside] }
        end
      end
      found
    end

    # The calls on self that a def of a class makes outside every block, by the
    # node. A block may run on another object, or hold a def of another class.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Prism::Node]
    def self.own_calls(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [[tree, false]] #: Array[[Prism::Node, bool]]
      while (node, inside = nodes.pop)
        case node
        when Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode then next
        when Prism::ClassNode, Prism::ModuleNode then inside = false
        when Prism::DefNode
          next if node.receiver

          inside = true
        when Prism::CallNode then found << node if inside && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        end
        node.compact_child_nodes.each { nodes << [_1, inside] }
      end
      found
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Prism::Node, Array[String]]]
    def self.of(call)
      name = call.name
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      return columns(call) if TABLES.include?(name) && call.receiver.nil? && call.block.is_a?(Prism::BlockNode)
      return [] if given.empty?

      none = [] #: Array[String]
      plain = options(given, PLAIN_KEYS).map { [_1, none] } #: Array[[Prism::Node, Array[String]]]
      plain + placed(call, given)
    end

    # The literals that the call itself takes as data.
    # @rbs call: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> Array[[Prism::Node, Array[String]]]
    def self.placed(call, given)
      name = call.name
      asked = [name.to_s]
      receiver = call.receiver
      if receiver.nil? || receiver.is_a?(Prism::SelfNode)
        return literals(given, OWN.fetch(name)).map { [_1, asked] } if OWN.key?(name)
        return literals(given, [0]).select { _1.is_a?(Prism::StringNode) }.map { [_1, asked] } if TOLD.include?(name)
        return literals(given, [0]).map { [_1, asked + WRAPS] } if name == :receive || name == :have_received
        bare = [BARE, *asked]
        plain = given.grep_v(Prism::KeywordHashNode)
        return literals(plain, MADE.fetch(name)).map { [_1, bare] } if MADE.key?(name)
        # `delegate :host, to: :request` reads the request with no argument. A
        # string there may be code that hands it one.
        return options(given, %w[to]).select { _1.is_a?(Prism::SymbolNode) }.map { [_1, bare] } if name == :delegate
        if RUN.include?(name)
          compared = options(given, COMPARED).map { [_1, asked] } #: Array[[Prism::Node, Array[String]]]
          run = (literals(plain, ALL) + options(given, CONDITIONS)).map { [_1, bare] } #: Array[[Prism::Node, Array[String]]]
          return compared + run
        end
        return (options(given, PICKED) + (TEMPLATED.include?(name) ? literals(given, [0]) : [])).map { [_1, asked] } if RENDERS.include?(name)
        return options(given, ATTRIBUTES).map { [_1, asked] } if ELEMENTS.include?(name)
        return options(given, %w[action]).map { [_1, asked] } if ROUTES.include?(name)
        # A matcher of RSpec; what a class includes is no string.
        return literals(given, ALL).select { _1.is_a?(Prism::StringNode) }.map { [_1, asked] } if name == :include
      elsif STUBS.include?(name) then return literals(given, [0]).map { [_1, asked] }
      elsif receiver.slice == "ENV" && KEYED.key?(name)
        none = [] #: Array[String]
        return literals(given, KEYED.fetch(name)).map { [_1, none] }
      elsif receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        written = receiver.slice.delete_prefix("::")
        return literals(given, ALL).map { [_1, %w[Data define]] } if written == "Data" && name == :define
        return literals(given, [0]).select { _1.is_a?(Prism::StringNode) }.map { [_1, asked] } if written == "RSpec" && TOLD.include?(name)
        return literals(given, [0]).map { [_1, %w[WebMock stub_request]] } if written == "WebMock" && name == :stub_request
      elsif element?(receiver) then return options(given, ATTRIBUTES).map { [_1, %w[tag]] }
      elsif PARTS.key?(name) then return (root = request(receiver)) ? literals(given, PARTS.fetch(name)).map { [_1, [root]] } : []
      elsif KEYED.key?(name)
        return literals(given, KEYED.fetch(name)).map { [_1, name == :[] ? [HELD] : Array.new(0)] }
      end
      []
    end

    # The literals at the places, with those of a list written there.
    # @rbs given: Array[Prism::Node]
    # @rbs places: Array[Integer]
    #: (Array[Prism::Node], Array[Integer]) -> Array[Prism::Node]
    def self.literals(given, places)
      return [] if given.first.is_a?(Prism::SplatNode)

      given.each_with_index.flat_map { |each, index| places.include?(index) ? spelled(each) : [] }
    end

    # The literals under the keys, in the keywords that a call writes.
    # @rbs given: Array[Prism::Node]
    # @rbs keys: Array[String]
    #: (Array[Prism::Node], Array[String]) -> Array[Prism::Node]
    def self.options(given, keys)
      words = given.last
      return [] unless words.is_a?(Prism::KeywordHashNode)

      words.elements.flat_map do |pair|
        next [] unless pair.is_a?(Prism::AssocNode)

        key = pair.key
        key.is_a?(Prism::SymbolNode) && keys.include?(key.unescaped) ? spelled(pair.value) : []
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.spelled(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then [node]
      when Prism::ArrayNode then node.elements.flat_map { spelled(_1) }
      # `permit(tags: [:name])`
      when Prism::KeywordHashNode, Prism::HashNode then node.elements.flat_map { |pair| pair.is_a?(Prism::AssocNode) ? spelled(pair.value) : [] }
      else []
      end
    end

    # Whether the receiver is Action View's builder of elements.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.element?(node) = node.is_a?(Prism::CallNode) && node.name == :tag && node.receiver.nil? && node.arguments.nil?

    # What of the request the receiver is a part of: `params` for
    # `params.require(:book)`, whose parts are strings, lists, and more of
    # the same, none of which calls a method by a key.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.request(node)
      return unless node.is_a?(Prism::CallNode) && node.block.nil?

      above = node.receiver
      return (node.name.to_s if REQUEST.include?(node.name) && node.arguments.nil?) if above.nil?

      request(above) if KEYED.key?(node.name) || PARTS.key?(node.name)
    end

    # The names of the columns that the block of `create_table` writes.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Prism::Node, Array[String]]]
    def self.columns(call)
      asked = [call.name.to_s]
      found = literals(call.arguments&.arguments || [], [0]).map { [_1, asked] } #: Array[[Prism::Node, Array[String]]]
      block = call.block
      return found unless block.is_a?(Prism::BlockNode)

      parameters = block.parameters
      table = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds&.first : nil
      return found unless table.is_a?(Prism::RequiredParameterNode)

      body = block.body
      lines = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
      lines.each do |line|
        next unless line.is_a?(Prism::CallNode) && COLUMNS.include?(line.name)

        on = line.receiver
        next unless on.is_a?(Prism::LocalVariableReadNode) && on.name == table.name

        literals(line.arguments&.arguments || [], ALL).each { found << [_1, asked] }
      end
      found
    end
  end
end
