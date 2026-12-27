# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../trees"
require_relative "pending_associations"

module Sigfactory
  # The collections that may hold a record with no row yet, since a text of
  # the app puts one there: `order.line_items.build`. The collection keeps
  # that record, so any later read of the same collection may give it.
  #
  # It asks backwards. From the receiver of each call that adds a record it
  # follows the value to the names it may come from: a local, an instance
  # variable, a parameter and its callers, what a method gives, a block's
  # parameter. An association on that way counts, on every model that has one
  # of the name, since a text does not say what class a receiver has. What a
  # library hands on, and a name that code computes, is not seen.
  #
  # Pure: texts and models in, names out. It knows Prism and no file.
  class KeptRecords
    # The calls that put a record into the collection they are sent to. A
    # create whose save fails leaves its record there too.
    FILLS = %i[
      build new create create! << push append concat replace find_or_initialize_by first_or_initialize
      find_or_create_by find_or_create_by! first_or_create first_or_create! create_or_find_by create_or_find_by!
      target= add_to_target
    ].to_set.freeze #: Set[Symbol]

    # The calls that give the collection back, a relation that builds into
    # it, or something that holds it.
    CARRIES = %i[
      where rewhere not order reorder in_order_of reverse_order includes preload eager_load joins left_joins left_outer_joins
      references limit offset distinct group having unscope only except merge or and all none select create_with
      extending readonly lock strict_loading annotate with spawn load load_async reload reset scoping invert_where
      records target load_target proxy_association association scope
      tap then yield_self itself presence freeze dup clone
      [] fetch dig first last values to_h to_a each map
    ].to_set.freeze #: Set[Symbol]

    # The calls that hand their first argument on as the name of a method.
    NAMED = %i[send public_send __send__ try try! association method].to_set.freeze #: Set[Symbol]

    # The calls that take the attributes of a record.
    ATTRIBUTES = (PendingAssociations::BULK + %i[new build create create! create_with first_or_initialize first_or_create first_or_create! permit insert expect]).to_set.freeze #: Set[Symbol]

    # A value's origin: a kind and the names that say which one it is.
    # @rbs!
    #   type origin = [Symbol, String, String]

    # Each such association (`Order#line_items`) with the file that fills it.
    # @rbs texts: Hash[String, String]
    # @rbs models: Array[Facts::Model]
    #: (Hash[String, String], Array[Facts::Model]) -> Hash[String, String]
    def self.found(texts, models)
      names = models.flat_map { |model| model.associations.select { _1.collection && _1.model }.map(&:name) }.to_set
      return {} if names.empty?

      extended = models.flat_map { |model| model.associations.select { _1.collection && (_1.extended || !_1.extensions.empty?) }.map(&:name) }.to_set
      scopes = models.flat_map { |model| model.scopes }.to_set
      filled = new(names, extended, scopes).filled(texts)
      models.flat_map { |model| model.associations.filter_map { |one| ["#{model.name}##{one.name}", filled.fetch(one.name)] if one.collection && one.model && filled.key?(one.name) } }.to_h
    end

    # @rbs @names: Set[String]
    # @rbs @extended: Set[String]
    # @rbs @scopes: Set[String]
    # @rbs @from: Hash[origin, Array[origin]]
    # @rbs @fills: Array[[origin, String]]
    # @rbs @filled: Hash[String, String]
    # @rbs @path: String
    # @rbs @around: Around

    # The def a node stands in, by its name and where it is written, whether
    # a module holds it, and the parameters it was read with.
    Around = Data.define(
      :name, #: String
      :place, #: String
      :module #: bool
    )

    # @rbs names: Set[String] -- the collections of the models
    # @rbs extended: Set[String] -- those that a module or a block extends
    # @rbs scopes: Set[String]
    #: (Set[String], Set[String], Set[String]) -> void
    def initialize(names, extended, scopes)
      @names = names
      @extended = extended
      @scopes = scopes
      @from = Hash.new { |all, key| all[key] = [] }
      @fills = []
      @filled = {}
      @path = ""
      @around = Around.new(name: "", place: "", module: false)
    end

    # Each name with the first file that fills it.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def filled(texts)
      texts.each do |path, text|
        @path = path
        @around = Around.new(name: "", place: path, module: false)
        read(Trees.of(text).value)
      end
      seen = Set.new #: Set[origin]
      @fills.each do |origin, path|
        left = [origin]
        while (one = left.pop)
          next unless seen.add?(one)

          @filled[one[1]] ||= path if one[0] == :name
          left.concat(@from.fetch(one, []))
        end
      end
      @filled
    end

    private

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> void
    def read(node)
      return if node.nil?

      case node
      when Prism::ModuleNode, Prism::ClassNode, Prism::SingletonClassNode
        within(Around.new(name: "", place: "#{@path}:#{node.location.start_offset}", module: node.is_a?(Prism::ModuleNode) || (node.is_a?(Prism::SingletonClassNode) && @around.module))) { children(node) }
      when Prism::DefNode
        within(Around.new(name: node.name.to_s, place: "#{@path}:#{node.location.start_offset}", module: @around.module)) do
          parameters(node.parameters, node.name.to_s)
          from(:def, node.name.to_s, node.body) if node.body
          children(node)
        end
      else
        note(node)
        # The block of an association runs in a module of its own.
        return within(@around.with(module: true)) { children(node) } if node.is_a?(Prism::CallNode) && node.block && %i[has_many has_and_belongs_to_many].include?(node.name)

        children(node)
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def children(node) = node.compact_child_nodes.each { read(_1) }

    # @rbs around: Around
    # @rbs &block: () -> void
    #: (Around) { () -> void } -> void
    def within(around)
      outer = @around #: Around
      @around = around
      yield
      @around = outer
    end

    # @rbs kind: Symbol
    # @rbs name: String
    # @rbs value: Prism::Node?
    # @rbs place: String
    #: (Symbol, String, Prism::Node?, ?String) -> void
    def from(kind, name, value, place = "")
      found = origins(value)
      @from[[kind, name, place]].concat(found) unless found.empty?
    end

    # What a parameter of a def holds: what the callers pass in its place.
    # @rbs parameters: Prism::ParametersNode?
    # @rbs name: String
    #: (Prism::ParametersNode?, String) -> void
    def parameters(parameters, name)
      return if parameters.nil?

      called = name == "initialize" ? "new" : name
      [*parameters.requireds, *parameters.optionals, *parameters.posts].each_with_index do |one, index|
        next unless one.is_a?(Prism::RequiredParameterNode) || one.is_a?(Prism::OptionalParameterNode)

        local = [:local, one.name.to_s, @around.place] #: origin
        @from[local].push([:argument, called, index.to_s], [:argument, called, "*"])
        @from[local].concat(origins(one.value)) if one.is_a?(Prism::OptionalParameterNode)
      end
      parameters.keywords.each do |one|
        next unless one.is_a?(Prism::RequiredKeywordParameterNode) || one.is_a?(Prism::OptionalKeywordParameterNode)

        @from[[:local, one.name.to_s, @around.place]].push([:argument, called, "#{one.name}:"], [:argument, called, "*"])
      end
      [parameters.rest, parameters.keyword_rest].each do |one|
        next unless (one.is_a?(Prism::RestParameterNode) || one.is_a?(Prism::KeywordRestParameterNode)) && one.name

        @from[[:local, one.name.to_s, @around.place]] << [:argument, called, "any"]
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def note(node)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        from(:local, node.name.to_s, node.value, @around.place)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
           Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode
        from(:variable, node.name.to_s, node.value)
      when Prism::MultiWriteNode
        [*node.lefts, node.rest, *node.rights].compact.each { target(_1, node.value) }
      when Prism::ReturnNode
        node.arguments&.arguments&.each { from(:def, @around.name, _1) } unless @around.name.empty?
      when Prism::YieldNode
        node.arguments&.arguments&.each { from(:yield, @around.name, _1) }
      when Prism::AliasMethodNode
        renamed(PendingAssociations.key(node.new_name), PendingAssociations.key(node.old_name))
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        written(node.write_name.to_s.delete_suffix("="), node.value)
      when Prism::CallNode then call(node)
      end
    end

    # @rbs node: Prism::Node
    # @rbs value: Prism::Node
    #: (Prism::Node, Prism::Node) -> void
    def target(node, value)
      case node
      when Prism::LocalVariableTargetNode then from(:local, node.name.to_s, value, @around.place)
      when Prism::InstanceVariableTargetNode then from(:variable, node.name.to_s, value)
      when Prism::CallTargetNode then written(node.name.to_s.delete_suffix("="), value)
      when Prism::SplatNode then node.expression&.then { target(_1, value) }
      when Prism::MultiTargetNode then [*node.lefts, node.rest, *node.rights].compact.each { target(_1, value) }
      end
    end

    # A write by a name: of the collection itself, or of an attribute that
    # keeps one.
    # @rbs name: String
    # @rbs value: Prism::Node?
    #: (String, Prism::Node?) -> void
    def written(name, value)
      if @names.include?(name)
        # An empty list takes records out and puts none in.
        @filled[name] ||= @path unless value.is_a?(Prism::ArrayNode) && value.elements.empty?
      else
        from(:variable, "@#{name}", value)
      end
    end

    # @rbs now: String?
    # @rbs old: String?
    #: (String?, String?) -> void
    def renamed(now, old)
      @from[[:def, now, ""]].concat(named(old)) if now && old
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def call(node)
      name = node.name
      given = node.arguments&.arguments || []
      if NAMED.include?(name) && (sent = PendingAssociations.key(given.first))
        name = sent.to_sym
        given = given.drop(1)
      end
      written(name.to_s.delete_suffix("="), given.last) if name.end_with?("=") && !given.empty? && !%i[== != === <= >= []=].include?(name)
      renamed(PendingAssociations.key(given[0]), PendingAssociations.key(given[1])) if %i[alias_method alias_attribute].include?(name)
      declared(name, given)
      attributes(given) if ATTRIBUTES.include?(name)
      passed(name, given)
      block(node)
      return unless FILLS.include?(name)

      receiver = node.receiver
      if receiver.nil? || receiver.is_a?(Prism::SelfNode)
        # In a module, or in the block of the association, self may be the
        # collection that the module extends.
        @extended.each { |one| @fills << [[:name, one, ""], @path] } if @around.module || @around.name.empty?
      else
        origins(receiver).each { @fills << [_1, @path] }
      end
    end

    # A form fills a collection by its nested attributes, and a belongs_to
    # with an inverse puts its owner into the other side's collection.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> void
    def declared(name, given)
      case name
      when :accepts_nested_attributes_for
        given.filter_map { PendingAssociations.key(_1) }.each { |one| @filled[one] ||= @path if @names.include?(one) }
      when :belongs_to
        inverses = pairs(given).filter_map { |key, value| PendingAssociations.key(value) if key == "inverse_of" }
        inverses.each { |one| @filled[one] ||= @path if @names.include?(one) }
      when :automatically_invert_plural_associations=
        @names.each { @filled[_1] ||= @path } unless given.first.is_a?(Prism::FalseNode)
      end
    end

    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> void
    def attributes(given)
      pairs(given).each do |key, value|
        name = key.to_s.delete_suffix("_attributes")
        written(name, value) if @names.include?(name)
      end
    end

    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[[String?, Prism::Node]]
    def pairs(given)
      found = [] #: Array[[String?, Prism::Node]]
      given.each do |one|
        next unless one.is_a?(Prism::KeywordHashNode) || one.is_a?(Prism::HashNode)

        one.elements.each { |pair| found << [PendingAssociations.key(pair.key), pair.value] if pair.is_a?(Prism::AssocNode) }
      end
      found
    end

    # What a call passes, by the name it calls.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> void
    def passed(name, given)
      spread = false
      given.each_with_index do |one, index|
        case one
        when Prism::SplatNode
          spread = true
          from(:argument, name.to_s, one.expression, "*")
        when Prism::KeywordHashNode
          one.elements.each do |pair|
            key = pair.is_a?(Prism::AssocNode) ? PendingAssociations.key(pair.key) : nil
            from(:argument, name.to_s, pair.value, key ? "#{key}:" : "*")
            from(:argument, name.to_s, pair.value, "any")
          end
        else
          from(:argument, name.to_s, one, spread ? "*" : index.to_s)
          from(:argument, name.to_s, one, "any")
        end
      end
    end

    # The parameters of a block hold what the call hands it: what its
    # receiver holds, or what a def of the name yields.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def block(node)
      block = node.block
      return unless block.is_a?(Prism::BlockNode)

      found = origins(node.receiver)
      found << [:yield, node.name.to_s, ""]
      names = case (given = block.parameters)
              when Prism::BlockParametersNode then (given.parameters&.requireds || []).filter_map { _1.name.to_s if _1.is_a?(Prism::RequiredParameterNode) }
              when Prism::NumberedParametersNode then (1..given.maximum).map { "_#{_1}" }
              when Prism::ItParametersNode then ["it"]
              else [] #: Array[String]
              end
      names.each { @from[[:local, _1, @around.place]].concat(found) }
    end

    # Where a value may come from, as far as its own expression says.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[origin]
    def origins(node)
      case node
      when Prism::LocalVariableReadNode then origin(:local, node.name.to_s, @around.place)
      when Prism::ItLocalVariableReadNode then origin(:local, "it", @around.place)
      when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode then origin(:variable, node.name.to_s)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
        written = node.name.start_with?("@") ? [:variable, node.name.to_s, ""] : [:local, node.name.to_s, @around.place] #: origin
        origins(node.value) + [written]
      when Prism::ParenthesesNode then origins(node.body)
      when Prism::StatementsNode then origins(node.body.last)
      when Prism::BeginNode then all([node.statements, node.rescue_clause&.statements, node.else_clause&.statements])
      when Prism::IfNode then all([node.statements, node.subsequent])
      when Prism::UnlessNode then all([node.statements, node.else_clause])
      when Prism::ElseNode then origins(node.statements)
      when Prism::CaseNode then all([*node.conditions.grep(Prism::WhenNode).map(&:statements), node.else_clause])
      when Prism::OrNode, Prism::AndNode then all([node.left, node.right])
      when Prism::ArrayNode then all(node.elements)
      when Prism::SplatNode then origins(node.expression)
      when Prism::HashNode, Prism::KeywordHashNode then all(node.elements.map { |one| one.respond_to?(:value) ? one.value : nil })
      when Prism::ImplicitNode then origins(node.value)
      when Prism::SuperNode, Prism::ForwardingSuperNode then origin(:def, @around.name)
      when Prism::CallNode then given_by(node)
      else []
      end
    end

    # @rbs nodes: Array[Prism::Node?]
    #: (Array[Prism::Node?]) -> Array[origin]
    def all(nodes)
      found = [] #: Array[origin]
      nodes.each { found.concat(origins(_1)) }
      found
    end

    # @rbs kind: Symbol
    # @rbs name: String
    # @rbs place: String
    #: (Symbol, String, ?String) -> Array[origin]
    def origin(kind, name, place = "") = [[kind, name, place]]

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[origin]
    def given_by(node)
      name = node.name
      if NAMED.include?(name) && (sent = PendingAssociations.key(node.arguments&.arguments&.first))
        name = sent.to_sym
      end
      return named(name.to_s) if @names.include?(name.to_s)

      found = named(name.to_s)
      found.concat(origins(node.receiver)) if node.receiver && (CARRIES.include?(name) || @scopes.include?(name.to_s))
      # What a block gives back, as `then { |order| order.line_items }` does.
      found.concat(origins(node.block.body)) if node.block.is_a?(Prism::BlockNode) && CARRIES.include?(name)
      found
    end

    # What a call of the name may give: the association, or what a def or an
    # attribute of the name gives.
    # @rbs name: String
    #: (String) -> Array[origin]
    def named(name) = @names.include?(name) ? [[:name, name, ""], [:def, name, ""]] : [[:def, name, ""], [:variable, "@#{name}", ""]]
  end
end
