# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "computed_names"
require_relative "parameters"

module Sigfactory
  # What the texts say of the calls of an attribute writer that no call of it
  # shows. `Order.new(note: "x")` runs `note=`, and Active Model makes that name
  # of the hash's key, so a writer of such a class takes what every hash with
  # that key holds. `order.note += 1` and `order.note, x = pair` run it too, and
  # a checker may read neither as a call.
  #
  # A key stands in a text as a symbol, a string, or a label, which is why any
  # of them that spells the attribute keeps the writer open. Data has keys that
  # no text spells: a call that may hand such a hash to a record (FILLS) keeps
  # the writers of that record open, unless the checker says that the value is
  # no hash (PLAIN), or that it is the parameters of a request, whose keys
  # Action Controller takes only where the text permits them by name. A `super`
  # in a def that such a call runs is one too, and so is a send of its name. What
  # hands the name on for a later call shows no value, so it opens every writer.
  #
  # Pure: texts and calls in, reasons out. It knows Prism and nothing of Steep,
  # Rails, or files.
  class KeyedWriters
    # The methods of Active Record and Active Model that write each key of the
    # hash they are given, on the object or on one that they make.
    FILLS = /\A(?:new|create!?|create_or_find_by!?|find_or_(?:create|initialize)_by!?|first_or_(?:create|initialize)!?|update!?|build|(?:build|create)_\w+!?|assign_attributes|attributes=|from_json|where|rewhere|create_with|with|set)\z/ #: Regexp

    # The defs whose `super` hands on what such a call was given.
    FILLED = /\A(?:initialize|#{FILLS.source.delete_prefix("\\A").delete_suffix("\\z")})\z/ #: Regexp

    # The types of values that hold no key. Active Model takes any object that
    # answers `each_pair`, which a class of the app may define.
    PLAIN = /\A(?:nil|true|false|bool|::(?:String|Symbol|Integer|Float|NilClass|TrueClass|FalseClass)|:\w+[?!=]?|"[^"\\]*"|-?\d+)\z/ #: Regexp

    # The calls that run the method they are given the name of at once, with the
    # rest of what they are given.
    SENDS = (ClosedWorld::SENDS + ClosedWorld::TRIES).to_set.freeze #: Set[Symbol]

    # The calls that take the name of a method for a later call, or give it
    # another name. Which value that call hands on shows nowhere near.
    HANDS = (ClosedWorld::METHOD_OBJECTS + ComputedNames::ENUMERATORS + ComputedNames::DELEGATORS + ComputedNames::SENDERS.keys + ComputedNames::LISTED +
             %i[alias_method define_method inject reduce]).to_set.freeze #: Set[Symbol]

    # What gives a class a writer that takes the hashes of other records.
    NESTS = /accepts_nested_attributes_for|_attributes=/ #: Regexp

    # The ones that take the name of one attribute.
    NAMED = %w[update_attribute update_attribute!].freeze #: Array[String]

    # Calls of a class body that name an attribute and write none.
    DECLARES = /\A(?:attr_(?:reader|writer|accessor)|public|private|protected|validates?|validates_\w+)\z/ #: Regexp

    # Libraries that write to an object of any class by the names a text spells.
    BUILDERS = /\b(?:FactoryBot|FactoryGirl|Fabricator|Fabricate|Machinist|OptionParser|OptParse)\b/ #: Regexp

    # Text that lets a request choose the keys.
    PERMITS_ANY = /\b(?:permit!|permit_all_parameters)/ #: Regexp

    # What a library class above brings that writes no attribute from a hash.
    QUIET = Set["BasicObject", "Object", "Kernel", "ActiveModel::Validations", "ActiveModel::Validations::HelperMethods", "ActiveSupport::Callbacks",
                "ActiveModel::Conversion", "ActiveModel::Naming"].freeze #: Set[String]

    # Calls that run a block on an object that they are given, so that the class
    # around the block says nothing of its self.
    ELSEWHERE = %i[class_eval module_eval class_exec module_exec instance_eval instance_exec].freeze #: Array[Symbol]

    # A call in the texts, by its path, line, and name.
    # @rbs!
    #   type place = [String, Integer, String]

    # @rbs @words: Hash[String, String]
    # @rbs @swapped: Hash[String, String]
    # @rbs @written: Hash[String, Array[place]]
    # @rbs @fills: Hash[place, String?] -- with the class the call stands in, nil where the text does not say one
    # @rbs @nesting: Array[String]
    # @rbs @around: String?
    # @rbs @modules: Set[String]
    # @rbs @mixed: Set[String]
    # @rbs @permits: String?
    # @rbs @builds: bool
    # @rbs @nests: bool
    # @rbs @handed: String? -- a place that hands on the name of such a call
    # @rbs @swaps: String? -- a call of Object#with whose keys no text spells
    # @rbs @within: Prism::DefNode?

    # mixed names each module that the booted app mixes into something. A
    # module that is not one of them may still be put into any class.
    # @rbs texts: Hash[String, String]
    # @rbs mixed: Set[String]
    #: (Hash[String, String], ?mixed: Set[String]) -> void
    def initialize(texts, mixed: Set.new)
      @mixed = mixed
      @modules = Set.new
      @words = {}
      @swapped = {}
      @written = {}
      @fills = {}
      @nesting = []
      @around = nil
      @within = nil
      @handed = nil
      @swaps = nil
      @nests = texts.any? { |_, text| text.match?(NESTS) }
      @permits = texts.find { |_, text| text.match?(PERMITS_ANY) }&.first
      @builds = texts.any? { |_, text| text.match?(BUILDERS) }
      texts.each { |path, text| read(Prism.parse(text).value, path) }
    end

    # The methods with a reason where one is a writer that a call the checker
    # does not show may run. around gives, for each writer, what
    # stands above the classes that hold it, outside the app and in it, and
    # nothing for a writer of a class itself, which no hash reaches.
    # @rbs methods: Array[Parameters::Method]
    # @rbs calls: Array[Parameters::Call]
    # @rbs around: Hash[[String, String], [Array[String], Array[String]]]
    #: (Array[Parameters::Method], Array[Parameters::Call], Hash[[String, String], [Array[String], Array[String]]]) -> Array[Parameters::Method]
    def opened(methods, calls, around)

      return methods if methods.none? { _1.open.nil? && _1.name.end_with?("=") }

      places = calls.group_by { |call| [call.path, call.line, call.name] } #: Hash[place, Array[Parameters::Call]]
      methods.map do |method|
        next method if method.open || !method.name.end_with?("=")


        above, family = around.fetch([method.owner, method.name])
        reason = why(Parameters.called_as(method), above, family, places)
        reason ? method.with(open: reason) : method
      end
    end

    # Why a call that the checker does not show may run the writer, nil where
    # none may. above names what the classes that hold the writer inherit from
    # and mix in outside the app, and family the app's classes whose objects or
    # whose own methods may stand for them.
    # @rbs writer: String
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (String, Array[String], Array[String], Hash[place, Array[Parameters::Call]]) -> String?
    def why(writer, above, family, calls)
      word = writer.delete_suffix("=")
      place = @written.fetch(writer, []).find { |at| calls.fetch(at) { [] }.none? { !_1.arguments.empty? } }
      return "the write at #{place[0]}:#{place[1]} calls #{writer}, and the checker gives no type of what it passes" if place

      keyed = @builds || !above.all? { QUIET.include?(_1) }
      spelled = @swapped[word] || (@words[word] if keyed)
      return "a hash may hand it to #{writer} by the name at #{spelled}" if spelled
      return "#{@swaps} may hand it to #{writer} by a key that no text spells" if @swaps
      return unless keyed
      return "#{@handed} hands on the name of a method that fills an object from a hash" if @handed

      filled = @fills.each_key.find { fills?(_1, family, calls) }
      "the call of #{filled[2]} at #{filled[0]}:#{filled[1]} may hand it a hash whose keys no text spells" if filled
    end

    private

    # Whether the call may give a hash of unknown keys to an object of the
    # family. A call with no answer of the checker may.
    # @rbs place: place
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (place, Array[String], Hash[place, Array[Parameters::Call]]) -> bool
    def fills?(place, family, calls)
      # A `super` is no call of the checker's, and is on the class around it.
      return own?(@fills[place], family) if place[2] == "super"

      calls.fetch(place) { return true }.any? do |call|
        next false unless @nests || call.kind != "typed" || on?(call, @fills[place], family)

        given = [*call.arguments.map(&:last), *call.keywords.values_at("**").compact, call.spread].compact
        given.any? { hash?(_1) }
      end
    end

    # Whether the receiver may be of the family. A call with no receiver is on
    # the class around it, or on an object of it.
    # @rbs call: Parameters::Call
    # @rbs around: String?
    # @rbs family: Array[String]
    #: (Parameters::Call, String?, Array[String]) -> bool
    def on?(call, around, family)
      return own?(around, family) if [nil, "self"].include?(call.receiver)

      type = call.receiver_type.to_s
      type.empty? || type.match?(/\buntyped\b/) || family.any? { type.match?(/::#{Regexp.escape(_1)}(?!\w)/) }
    end

    # @rbs around: String?
    # @rbs family: Array[String]
    #: (String?, Array[String]) -> bool
    def own?(around, family) = @nests || around.nil? || family.include?(around) || (@modules.include?(around) && !@mixed.include?(around))

    # @rbs type: String
    #: (String) -> bool
    def hash?(type) = Results.arms(type).any? { |arm| !arm.match?(PLAIN) && (!@permits.nil? || arm != "::ActionController::Parameters") }

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> void
    def read(node, path)
      line = node.location.start_line
      place = "#{path}:#{line}"
      case node
      when Prism::SymbolNode, Prism::StringNode then @words[node.unescaped] ||= place
      when Prism::CallTargetNode then written(node.name, path, line)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then written(node.write_name, path, line)
      when Prism::SuperNode then above(path, line) unless (node.arguments&.arguments || []).all? { spelled?(_1) }
      # A def may have changed what it was given.
      when Prism::ForwardingSuperNode then above(path, line) if @within&.parameters
      when Prism::AliasMethodNode then @handed ||= "the alias at #{place}" if fills_named?(node.old_name)
      when Prism::BlockArgumentNode then @handed ||= "the block at #{place}" if fills_named?(node.expression)
      when Prism::CallNode
        return declared(node, path) if node.receiver.nil? && node.name.match?(DECLARES)

        # A factory names an attribute with a call: `note { "x" }`.
        @words[node.name.to_s] ||= place if @builds && node.receiver.nil?
        called(node, path)
      end
      outer = [@nesting, @around, @within] #: [Array[String], String?, Prism::DefNode?]
      stand(node)
      node.compact_child_nodes.each { read(_1, path) }
      @nesting, @around, @within = outer
    end

    # Keeps the class whose body or whose method the node's parts stand in. A
    # path in a nesting, as `class A::B` in a module, may name a class that
    # stands elsewhere.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def stand(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        sure = @nesting.empty? || !written.include?("::")
        @nesting += [written.delete_prefix("::")]
        @around = sure ? @nesting.join("::") : nil
        @modules << @nesting.join("::") if node.is_a?(Prism::ModuleNode)
      when Prism::DefNode then @within = node
      when Prism::SingletonClassNode then @around = nil unless node.expression.is_a?(Prism::SelfNode)
      when Prism::CallNode
        # Active Support makes the block of a concern its module ClassMethods.
        if node.name == :class_methods && node.receiver.nil? && @around
          @nesting += ["ClassMethods"]
          @modules << (@around = @nesting.join("::"))
        elsif ELSEWHERE.include?(node.name)
          @around = nil
        end
      end
    end

    # @rbs name: Symbol
    # @rbs path: String
    # @rbs line: Integer
    #: (Symbol, String, Integer) -> void
    def written(name, path, line)
      (@written[name.to_s] ||= []) << [path, line, name.to_s]
      # No call shows the value, so this place has none that the checker types.
      @fills[[path, line, "#{name} in a multiple or an operator write"]] = nil if name.match?(FILLS) || nested_name?(name.to_s)
    end

    # A `super` that hands on what a call of FILLS may have been given.
    # @rbs path: String
    # @rbs line: Integer
    #: (String, Integer) -> void
    def above(path, line)
      name = @within&.name.to_s
      @fills[[path, line, "super"]] = @around if name.empty? || name.match?(FILLED) || nested_name?(name)
    end

    # Whether the node spells the name of a call that fills an object.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def fills_named?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && (node.unescaped.match?(FILLS) || nested_name?(node.unescaped))

    # Whether the name is a writer of nested records.
    # @rbs name: String
    #: (String) -> bool
    def nested_name?(name) = name.end_with?("_attributes=")

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> void
    def declared(node, path)
      given = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      [*given, node.block].compact.each { read(_1, path) }
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> void
    def called(node, path)
      given = node.arguments&.arguments || []
      line = node.location.start_line
      if NAMED.include?(node.name.to_s)
        first = given.first
        @fills[[path, line, node.name.to_s]] = @around unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
      elsif (node.name.match?(FILLS) || nested_name?(node.name.to_s)) && !given.all? { spelled?(_1) }
        @fills[[path, line, node.name.to_s]] = @around
      elsif SENDS.include?(node.name)
        # A name that the text does not give may be any of them.
        named = given.first
        spelt = named.unescaped if named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
        @fills[[path, line, node.name.to_s]] = @around if (spelt.nil? || fills_named?(named)) && !given.drop(1).all? { spelled?(_1) }
        swapping(given.drop(1), "#{path}:#{line}") if [nil, "with", "set"].include?(spelt)
      elsif HANDS.include?(node.name)
        literal = given.all? { |one| one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode) || one.is_a?(Prism::KeywordHashNode) }
        @handed ||= "the call of #{node.name} at #{path}:#{line}" if given.any? { fills_named?(_1) } || (!literal && !%i[inject reduce].include?(node.name) && ClosedWorld::METHOD_OBJECTS.include?(node.name))
      end
      swapping(given, "#{path}:#{line}") if %i[with set].include?(node.name)
    end

    # Active Support's Object#with and CurrentAttributes.set write to an object
    # of any class, each by the labels that it is given. A key that the text does
    # not spell is one of any writer.
    # @rbs given: Array[Prism::Node]
    # @rbs place: String
    #: (Array[Prism::Node], String) -> void
    def swapping(given, place)
      given.each do |hash|
        @swaps ||= "the call at #{place}" if hash.is_a?(Prism::SplatNode) || hash.is_a?(Prism::ForwardingArgumentsNode)
        next unless hash.is_a?(Prism::KeywordHashNode)

        hash.elements.each do |pair|
          key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
          if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) then @swapped[key.unescaped] ||= place
          else @swaps ||= "the call at #{place}"
          end
        end
      end
    end

    # Whether the value holds no key that the text does not spell: a hash with
    # each key written out, or a value that is no hash.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def spelled?(node)
      case node
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.all? do |pair|
          next false unless pair.is_a?(Prism::AssocNode)

          key = pair.key
          name = key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) ? key.unescaped : nil
          # The hashes of nested records stand under a key of this form.
          !name.nil? && (!name.end_with?("_attributes") || nested?(pair.value))
        end
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::InterpolatedStringNode then true
      else false
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def nested?(node) = node.is_a?(Prism::ArrayNode) ? node.elements.all? { nested?(_1) } : node.is_a?(Prism::HashNode) && spelled?(node)
  end
end
