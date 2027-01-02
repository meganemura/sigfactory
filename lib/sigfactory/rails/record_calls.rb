# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../every_value"
require_relative "../names/held_builders"
require_relative "../redefined"
require_relative "../stand_ins"
require_relative "../trees"

module Sigfactory
  # The calls that stand on what a polymorphic belongs_to gives, for a rename
  # tool. Nothing types such a reader, since the row names the class, yet
  # Active Record keeps only a record there: it finds the class of the stored
  # name by its table, and for an object that code assigns it asks the class
  # for `primary_key` and `polymorphic_name` before it keeps the object, which
  # no class but a model answers. So `comment.subject.destroy` reaches no
  # action `destroy` of a controller, and `comment.subject.title` only the
  # `title` of some model. Which models is not asked, since any may stand
  # there.
  #
  # Active Record asks the object for its class, so one that answers `class`
  # with another than its own passes for a record: a presenter with
  # `def class = __getobj__.class`, or a proxy below BasicObject that hands
  # every call on. So does one whose class hands its own calls on to a model.
  # No call is listed where a text writes such a class, or names one that the
  # booted app holds (posers).
  #
  # No type comes from it. A reader typed as a bare record would have a check
  # refuse each method that only some models have, and that code is right.
  # PREMISE says what the list takes for granted, and the tool has to print it.
  #
  # Pure: the checker's calls and the texts in, the calls by name and path out.
  # It knows Prism and nothing of files, the checker, or tydy.
  module RecordCalls
    # What a list takes for granted, as a rename tool prints it.
    PREMISE = "a polymorphic belongs_to gives nil or a record of Active Record, and no library puts another object in its place, as one that stands in for a record" #: String

    # What Active Record asks of an object before an association keeps it, and
    # the methods behind that question. A text that spells one of them may keep
    # an object of another class there.
    ASKED = Regexp.union(%w[polymorphic_name polymorphic_class_for replace_keys raise_on_type_mismatch! inversed_from set_inverse_instance
                            association_instance_set SingularAssociation BelongsToAssociation BelongsToPolymorphicAssociation] + [/\bclass\s+(?:\w+::)*Association\b/]) #: Regexp

    # Names that are common elsewhere, so they count only where Ruby writes
    # by them: `association(:subject).target = value`.
    WRITTEN = %w[target= @target @association_cache].freeze #: Array[String]

    # A call that gives a class, or its objects, a method_missing.
    MISSING = %w[method_missing delegate_missing_to].freeze #: Array[String]

    # What gives a class, or the objects of one, a method by its name in a
    # string of code.
    CLASS_DEF = /\bdef\s+(?:\w+\.)?class\b(?!:)/ #: Regexp

    # The calls that take the word `class` for a key of data, as
    # `node["class"]` takes an attribute of HTML. Any other call that is
    # handed it may make a method of it, or take Ruby's own away.
    KEYED = %i[[] []= delete fetch key? has_key? dig slice except values_at attribute set_attribute remove_attribute].to_set.freeze #: Set[Symbol]

    # The calls of a test that put another method in place of the one they
    # name, on one object or on all of a class: `comment.stub(:subject, box)`,
    # `allow(comment).to receive(:subject)`, `comment.expects(:subject)`.
    STUBS = /stub|receive|expect|allow|mock|double|fake|replace/i #: Regexp

    # The ones of Mocha, RSpec, and Minitest that take the names as data, so a
    # name that the text does not write may be any: `stub_everything(**given)`.
    # The place is the one of the last argument that may hold names.
    NAMING = { stub: 0, stubs: 0, stub_everything: 1, mock: 1, expects: 0, double: 1, instance_double: 1, class_double: 1, object_double: 1, spy: 1, instance_spy: 1, class_spy: 1, object_spy: 1,
               receive: 0, receive_messages: 0, receive_message_chain: 0 }.freeze #: Hash[Symbol, Integer]

    # An OpenStruct answers each name it was given, `class` among them, and
    # nil to any other.
    STRUCT = /\bOpenStruct\b/ #: Regexp

    # The first text that may keep an object of another class in an
    # association, or give a reader of one another answer, for which no call
    # is listed. A class that answers every call by itself answers Active
    # Record's question too.
    # @rbs texts: Hash[String, String]
    # @rbs names: Set[String] -- the associations
    # @rbs posers: Array[String] -- the classes of the booted app whose objects may pass for a record (Reflect.posers)
    # @rbs pages: Set[String] -- the paths of the templates
    #: (Hash[String, String], Set[String], Array[String], ?Set[String]) -> String?
    def self.held_open(texts, names, posers, pages = texts.keys.to_set)
      found = texts.find do |_, text|
        plain = text.scrub
        next true if plain.match?(ASKED) || plain.match?(CLASS_DEF) || plain.match?(STRUCT)

        parsed = Trees.parse(text)
        # A text that is no Ruby runs nowhere here, but a template that did
        # not compile may hold any of it.
        parsed.success? ? opens?(parsed.value, names) : (MISSING + %w[.target BasicObject]).any? { plain.include?(_1) }
      end&.first
      found || Redefined.definitions(texts).find { |each| !each.names.nil? && ClosedWorld.gives?(each, "class") }&.path || posing(texts, posers, pages)
    end

    # The library classes of posers that a text names without keeping an
    # object of one: the builder that Jbuilder's handler writes into each
    # template, and an image that a test makes and only measures.
    BUILDERS = /\AJbuilder(?:Template)?\z/ #: Regexp
    IMAGE = "Vips::Image" #: String

    # The first text that names a class whose objects may pass for a record.
    # BasicObject is one of them, so a class below it is seen where a text
    # opens it.
    # @rbs texts: Hash[String, String]
    # @rbs posers: Array[String]
    # @rbs pages: Set[String]
    #: (Hash[String, String], Array[String], Set[String]) -> String?
    def self.posing(texts, posers, pages)
      builders, rest = posers.partition { _1.match?(BUILDERS) }
      images, rest = rest.partition { _1 == IMAGE }
      unless builders.empty?
        # A page that takes the builder from another one names no class.
        handing = texts.find { |path, text| pages.include?(path) ? HeldBuilders.held?(text, page: true) : HeldBuilders.reaches?(text) }
        return handing.first if handing
      end
      named(texts, rest) ||
        named(texts.reject { |_, text| text.include?("Jbuilder") && !HeldBuilders.held?(text, page: true) }, builders) ||
        named(texts.reject { |_, text| text.include?("Vips") && Trees.parse(text).success? && !EveryValue.holds_image?(text) }, images)
    end

    # The first text that names one of the classes.
    # @rbs texts: Hash[String, String]
    # @rbs classes: Array[String]
    #: (Hash[String, String], Array[String]) -> String?
    def self.named(texts, classes)
      return if classes.empty? || !StandIns.named?(texts, classes)

      texts.keys.find { |path| StandIns.named?(texts.slice(path), classes) } || texts.keys.first
    end
    private_class_method :named
    private_class_method :posing

    # Whether some code writes what an association holds, gives a class
    # methods for every name, in a `class << self`, on self or a constant,
    # in a block, or in a module, which may extend a class, or gives an
    # object another answer to `class` or to the association's name.
    # @rbs root: Prism::Node
    # @rbs names: Set[String]
    #: (Prism::Node, Set[String]) -> bool
    def self.opens?(root, names)
      pending = [[root, true, nil]] #: Array[[Prism::Node, bool, Prism::CallNode?]]
      pending.each do |node, open, taker|
        takes = taker
        case node
        when Prism::DefNode
          return true if node.name == :method_missing && (open || node.receiver)

          takes = nil
        when Prism::CallNode, Prism::CallTargetNode
          return true if node.name == :target= || (open && node.name == :delegate_missing_to)

          if node.is_a?(Prism::CallNode)
            return true if STUBS.match?(node.name.to_s) && stubbed?(node, names)
            return true if ClosedWorld::SENDS.include?(node.name) && association?(node.receiver) && !literal?(node.arguments&.arguments&.first)

            takes = node
          end
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          return true if node.write_name == :target=
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          # A block may run on the association, and a module may be mixed in
          # there. Self in a def of a class is an object of that class.
          return true if node.name == :@association_cache || (node.name == :@target && open && !node.is_a?(Prism::InstanceVariableReadNode))
        when Prism::UndefNode
          return true unless node.names.all? { |each| each.is_a?(Prism::SymbolNode) && each.unescaped != "class" }
        when Prism::SymbolNode, Prism::StringNode
          text = node.unescaped.scrub
          return true if WRITTEN.include?(text) || MISSING.include?(text) || text.match?(/(?:\.target|@target)\s*(?:\|\||&&)?=(?![=~])/)
          return true if text == "class" && !(taker && KEYED.include?(taker.name))
        when Prism::AssocNode
          # `class: "price"` is a key.
          pending << [node.value, open, nil]
          pending << [node.key, open, nil] unless Outline.spelled(node.key) == "class"
          next
        when Prism::ClassNode then open = !(node.superclass.nil? || node.superclass.is_a?(Prism::ConstantReadNode) || node.superclass.is_a?(Prism::ConstantPathNode))
        when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then open = true
        end
        return true if node.is_a?(Prism::CallNode) && %i[undef_method remove_method].include?(node.name) && !(node.arguments&.arguments || []).all? { literal?(_1) }

        pending.concat(node.compact_child_nodes.map { [_1, open, takes] })
      end
      false
    end
    private_class_method :opens?

    # Whether a call of STUBS is handed an association's name, or `class`, by
    # itself or as a key, or a name that the text does not write.
    # @rbs call: Prism::CallNode
    # @rbs names: Set[String]
    #: (Prism::CallNode, Set[String]) -> bool
    def self.stubbed?(call, names)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      last = NAMING.fetch(call.name, -1) # no place of any other call
      given.each_with_index.any? do |one, place|
        pairs = one.elements if one.is_a?(Prism::KeywordHashNode) || one.is_a?(Prism::HashNode)
        each = pairs ? pairs.map { _1.key if _1.is_a?(Prism::AssocNode) } : [one] #: Array[Prism::Node?]
        each.any? do |name|
          text = name && Outline.spelled(name)
          text ? names.include?(text) || text == "class" : last >= 0 && (!pairs.nil? || place <= last) && !constant?(name)
        end
      end
    end
    private_class_method :stubbed?

    # Whether the node names a class, as the first argument of
    # `instance_double(Order)` does.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # Whether the node is a call that gives an association itself.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.association?(node) = node.is_a?(Prism::CallNode) && node.name == :association
    private_class_method :association?

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.literal?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    private_class_method :literal?

    # The calls whose receiver is a call of one of the readers, by the name
    # and the path, each as the line and the column it starts at, in
    # characters. Two calls of a name may start at one place, as in
    # `tag.subject.close.close`, and there each has to stand on a reader.
    # @rbs files: Array[Hash[String, untyped]] -- the checker's calls of each text
    # @rbs readers: Set[String] -- the readers as the checker names them
    # @rbs texts: Hash[String, String] -- each text as the checker read it
    #: (Array[Hash[String, untyped]], Set[String], Hash[String, String]) -> Hash[String, Hash[String, Array[[Integer, Integer]]]]
    def self.found(files, readers, texts)
      listed = {} #: Hash[String, Hash[String, Array[[Integer, Integer]]]]
      files.each do |file|
        path = file.fetch("path") #: String
        reads = Array(file["calls"]).group_by { range(_1) }.select { |_, calls| calls.all? { reads?(_1, readers) } } #: Hash[Array[untyped], untyped]
        next if reads.empty?

        places = Hash.new { |hash, key| hash[key] = [] } #: Hash[[String, [Integer, Integer]], Array[bool]]
        nodes = [Trees.parse(texts.fetch(path)).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          # `one.title.title ||= 3` calls `title` on the value of `title` too,
          # at the same place, and not by a call node.
          case node
          when Prism::CallNode, Prism::CallTargetNode then called = [node.name]
          when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then called = [node.read_name, node.write_name]
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode then called = %i[[] []=]
          else next
          end

          at = [node.location.start_line, node.location.start_character_column] #: [Integer, Integer]
          receiver = node.receiver&.location
          stands = node.is_a?(Prism::CallNode) && !receiver.nil? && reads.key?([receiver.start_line, receiver.start_character_column, receiver.end_line, receiver.end_character_column])
          called.each { places[[_1.to_s, at]] << stands }
        end
        places.select { |_, stands| stands.all? }.each_key { |name, at| ((listed[name] ||= {})[path] ||= []) << at }
      end
      listed.sort.to_h.transform_values { |paths| paths.sort.to_h.transform_values(&:sort) }
    end

    # The options of a `delegate` line that leave the name of the call and what
    # it stands on as they are written.
    PLAIN = %w[to allow_nil private].freeze #: Array[String]

    # The names that a `delegate` line of a model hands on to one of its
    # readers, as `delegate :title, to: :commentable` calls `title` on what
    # the reader gives. Each is a symbol, by its name and its own place. Only
    # a line in the very body of the class counts, since a block there may run
    # on another class, and none does where a text gives a class a `delegate`
    # of its own.
    # @rbs texts: Hash[String, String]
    # @rbs readers: Set[String]
    #: (Hash[String, String], Set[String]) -> Hash[String, Hash[String, Array[[Integer, Integer]]]]
    def self.handed(texts, readers)
      listed = {} #: Hash[String, Hash[String, Array[[Integer, Integer]]]]
      texts.sort.each do |path, text|
        next unless text.include?("delegate")

        bodies = [[Trees.parse(text).value, ""]] #: Array[[Prism::Node?, String]]
        bodies.each do |body, owner|
          body = body.statements if body.is_a?(Prism::ProgramNode)
          next unless body.is_a?(Prism::StatementsNode)

          body.body.each do |line|
            case line
            when Prism::ClassNode, Prism::ModuleNode
              name = line.constant_path.slice
              bodies << [line.body, name.start_with?("::") ? name : "#{owner}::#{name}"]
            when Prism::CallNode
              handed_names(line, owner, readers).each { |one| ((listed[one.unescaped] ||= {})[path] ||= []) << [one.location.start_line, one.location.start_character_column] }
            end
          end
        end
      end
      listed
    end

    # @rbs line: Prism::CallNode
    # @rbs owner: String
    # @rbs readers: Set[String]
    #: (Prism::CallNode, String, Set[String]) -> Array[Prism::SymbolNode]
    def self.handed_names(line, owner, readers)
      return [] unless line.name == :delegate && line.receiver.nil? && line.block.nil?

      *names, options = line.arguments&.arguments || []
      return [] unless options.is_a?(Prism::KeywordHashNode)

      given = options.elements.to_h { |pair| pair.is_a?(Prism::AssocNode) ? [Outline.spelled(pair.key), pair.value] : [nil, pair] } #: Hash[String?, Prism::Node]
      to = given["to"]
      return [] unless (given.keys - PLAIN).empty? && to.is_a?(Prism::SymbolNode) && readers.include?("#{owner}##{to.unescaped}")

      names.filter_map { |name| name if name.is_a?(Prism::SymbolNode) }
    end
    private_class_method :handed_names

    # Whether the call reaches nothing but the readers. A call on a value that
    # may be nil is followed past the nil, where the call raises or is not made.
    # @rbs call: Hash[String, untyped]
    # @rbs readers: Set[String]
    #: (Hash[String, untyped], Set[String]) -> bool
    def self.reads?(call, readers)
      told = call["past_nil"] || call
      reached = Array(told["method_decls"])
      told["kind"] == "typed" && !reached.empty? && reached.all? { readers.include?(_1) }
    end
    private_class_method :reads?

    # @rbs call: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[untyped]
    def self.range(call) = [*call.fetch("start").values_at("line", "column"), *call.fetch("end").values_at("line", "column")]
    private_class_method :range
  end
end
