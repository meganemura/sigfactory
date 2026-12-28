# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../redefined"
require_relative "../trees"
require_relative "given_names"
require_relative "written_code"
require_relative "../written_out"

module Sigfactory
  # The sends that take their name from a table of symbols in the text,
  # written out as one send for each name.
  #
  #   actual.send({ "more" => :>, "less" => :< }[compare], expected)
  #
  # becomes, on the same line,
  #
  #   (case ({ "more" => :>, "less" => :< }[compare]) when :> then actual.send(:>, expected) else actual.send(:<, expected) end)
  #
  # A reader takes a send by a name that it cannot read for a call of any
  # method, one that defines methods too. It reads these for what they are,
  # and no reader has to know the table. A key that the table lacks gives
  # nil, for which Ruby raises, so the last name may stand for it.
  #
  # The table is a literal in the call, one that `then` hands its block, or
  # a frozen constant of a class or module around the call. A local may hold
  # what the table gave. Each of these is followed only where the text shows
  # that nothing else can stand there.
  #
  # A method object that is only asked for its parameters, its arity, or its
  # place runs nothing, whatever its name is. `instance_method(body).arity`
  # is written with a method of Ruby's own, behind the name.
  #
  # It is pure: texts in, texts out, with every line kept. It knows Prism and
  # nothing of the checker, files, or Rails.
  module TableSends
    # A text that may hold a table of names, or a method object.
    MAY = /\b(?:send|__send__|public_send|instance_method|public_instance_method)\b/ #: Regexp

    # The questions that a method object answers without running the method.
    ASKS = %i[parameters arity source_location].freeze #: Array[Symbol]
    UNBOUND = %i[instance_method public_instance_method].freeze #: Array[Symbol]

    # What a table and its block call, and the classes that answer them.
    LOOKUPS = %i[[] fetch].freeze #: Array[Symbol]
    HANDS = %i[then yield_self].freeze #: Array[Symbol]
    # What Ruby asks of a table on the way: a constant is the table that its
    # freeze gives back, and a key that the table lacks gives its default.
    KEEPS = %i[freeze default].freeze #: Array[Symbol]
    OWNERS = %w[Hash Enumerable Object Kernel BasicObject].to_set.freeze #: Set[String]

    # What may give a constant another value by its name.
    SETS = /\b(?:const_set|remove_const|const_missing|stub_const)\b/ #: Regexp

    # The nodes that an expression which stands in the text more than once
    # may not hold: the ones with a scope of their own.
    WHOLE = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::BeginNode].freeze #: Array[Class]

    # Where a node stands: the def around it, the class and module bodies
    # around it, and the block of a `then` with the name of its table.
    Place = Data.define(
      :method, #: Prism::DefNode?
      :bodies, #: Array[Prism::Node]
      :block, #: Prism::BlockNode?
      :table #: Prism::HashNode?
    )

    # The texts that change, by path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.of(texts)
      trees = texts.filter_map { |path, text| [path, Trees.of(text).value] if text.match?(MAY) && Trees.of(text).success? } #: Array[[String, Prism::Node]]
      found = trees.to_h { |path, tree| [path, edits(tree, texts)] }.reject { |_, edits| edits.empty? }
      return {} if found.empty?

      changed = found.to_h { |path, edits| [path, WrittenOut.changed(texts.fetch(path), edits)] }.select { |_, text| Trees.of(text).success? }
      # The sends are read together. The first that ran a method of another
      # name would need another Hash#[], which a definition of these texts
      # gives. No send in here does before that one.
      replaced?(texts.merge(changed)) ? {} : changed
    end

    # Whether a definition of the texts may answer in place of what a table,
    # its block, or a method object calls. A def of a class's own does not
    # reach a Hash, and one of a module may.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.replaced?(texts)
      reach = OWNERS + texts.each_value.flat_map { |text| Trees.nodes(Trees.of(text).value).grep(Prism::ModuleNode).map { |node| node.is_a?(Prism::ModuleNode) ? node.name.to_s : "" } }
      made = nil #: Array[String]?
      Redefined.definitions(texts).any? do |each|
        # A string of code that calls `fetch` gives no Hash another one.
        if each.label == Redefined::WRITTEN_LOAD && each.names
          made ||= WrittenCode.names(texts.each_value.map { Trees.of(_1).value }, calls: false)
          next true if made.nil?

          each = each.with(names: made)
        end
        next true if names?(each, UNBOUND)
        # A missing key can supply nil to send, which asks it for a
        # string. An overridden query can invoke the unbound method.
        unless each.singleton
          owners = each.owners
          if names?(each, [:to_str]) || names?(each, ASKS)
            next true if owners.nil? || owners.any? do |owner|
              last = owner.split("::").last
              reach.include?(last) || %w[NilClass UnboundMethod].include?(last) || owner.match?(/[^\w:]/)
            end
          end
        end
        next false if each.singleton || !names?(each, LOOKUPS + HANDS + KEEPS)

        each.owners.nil? || each.owners.any? { |owner| reach.include?(owner.split("::").last) || owner.match?(/[^\w:]/) }
      end
    end
    private_class_method :replaced?

    # @rbs definition: Redefined::Definition
    # @rbs asked: Array[Symbol]
    #: (Redefined::Definition, Array[Symbol]) -> bool
    def self.names?(definition, asked)
      names = definition.names or return true
      names.any? { |name| asked.any? { |one| name.is_a?(Regexp) ? name.match?(one.name) : name == one.name } }
    end
    private_class_method :names?

    # What changes in a text.
    # @rbs tree: Prism::Node
    # @rbs texts: Hash[String, String]
    #: (Prism::Node, Hash[String, String]) -> Array[WrittenOut::Edit]
    def self.edits(tree, texts)
      found = [] #: Array[WrittenOut::Edit]
      pending = [[tree, Place.new(method: nil, bodies: [], block: nil, table: nil)]] #: Array[[Prism::Node, Place]]
      while (entry = pending.pop)
        node, place = entry
        edit = node.is_a?(Prism::CallNode) ? written(node, place, texts) || asked(node) : nil
        # A send inside this one is in each copy of it, and stays.
        if edit
          found << edit
          next
        end

        inner = around(node, place)
        node.compact_child_nodes.each { |child| pending << [child, inner] }
      end
      found
    end
    private_class_method :edits

    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> Place
    def self.around(node, place)
      case node
      when Prism::ClassNode, Prism::ModuleNode then place.with(method: nil, bodies: place.bodies + [node.body].compact, block: nil, table: nil)
      # The constants of a singleton class are its own ones first.
      when Prism::SingletonClassNode then place.with(method: nil, bodies: place.bodies + [node.body].compact, block: nil, table: nil)
      when Prism::DefNode then place.with(method: node, block: nil, table: nil)
      when Prism::CallNode
        block = node.block
        table = node.receiver
        return place unless HANDS.include?(node.name) && node.arguments.nil? && block.is_a?(Prism::BlockNode) && table.is_a?(Prism::HashNode)

        place.with(block:, table:)
      else place
      end
    end
    private_class_method :around

    # The sends that a send by a name of a table stands for.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    # @rbs texts: Hash[String, String]
    #: (Prism::CallNode, Place, Hash[String, String]) -> WrittenOut::Edit?
    def self.written(node, place, texts)
      first, *rest = node.arguments&.arguments || []
      return unless ClosedWorld::SENDS.include?(node.name) && first && node.block.nil? && !node.safe_navigation?
      return unless node.location.start_line == node.location.end_line && [first, *rest].all? { copied?(_1) } && still?(node.receiver)

      names = names_of(first, place, texts) or return
      head = "#{"#{node.receiver&.slice}." if node.receiver}#{node.name}"
      sends = names.map { |name| "#{head}(#{[name.inspect, *rest.map(&:slice)].join(", ")})" }
      cases = names.zip(sends).map { |name, send| "when #{name.inspect} then #{send}" }
      code = names.one? ? "(#{first.slice}; #{sends.first})" : "(case (#{first.slice}) #{cases.take(names.size - 1).join(" ")} else #{sends.last} end)"
      WrittenOut::Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: code)
    end
    private_class_method :written

    # Whether an argument may stand in the text more than once. Only one of
    # the copies runs, so what it calls does not matter. A write could change
    # what another argument reads.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.copied?(node)
      Trees.nodes(node).none? { |inner| WHOLE.any? { inner.is_a?(_1) } || inner.class.name.to_s.match?(/(?:Write|Target)Node\z/) || (inner.respond_to?(:opening) && inner.public_send(:opening).to_s.start_with?("<<")) }
    end
    private_class_method :copied?

    # Whether a receiver is the same before the name is read and after.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.still?(node)
      case node
      when nil, Prism::SelfNode, Prism::LocalVariableReadNode, Prism::ConstantReadNode then true
      else false
      end
    end
    private_class_method :still?

    # The names that the first argument of a send can hold, nil for any.
    # @rbs node: Prism::Node
    # @rbs place: Place
    # @rbs texts: Hash[String, String]
    #: (Prism::Node, Place, Hash[String, String]) -> Array[Symbol]?
    def self.names_of(node, place, texts)
      node = held(node, place.method) if node.is_a?(Prism::LocalVariableReadNode)
      return unless node.is_a?(Prism::CallNode) && LOOKUPS.include?(node.name) && node.block.nil? && !node.safe_navigation?

      given = node.arguments&.arguments || []
      return unless given.one? && !given.first.is_a?(Prism::SplatNode) && !given.first.is_a?(Prism::KeywordHashNode)

      table = node.receiver
      table = handed(table, place) || constant(table, place, texts) unless table.is_a?(Prism::HashNode)
      return unless table.is_a?(Prism::HashNode) && !table.elements.empty?

      table.elements.map do |pair|
        value = pair.is_a?(Prism::AssocNode) ? pair.value : nil
        # A string can be changed in place.
        return nil unless value.is_a?(Prism::SymbolNode)

        value.unescaped.to_sym
      end.uniq
    end
    private_class_method :names_of

    # What a local of a def holds that one statement writes. A block may run
    # with a binding that writes it, so a def with one says nothing.
    # @rbs node: Prism::LocalVariableReadNode
    # @rbs method: Prism::DefNode?
    #: (Prism::LocalVariableReadNode, Prism::DefNode?) -> Prism::Node?
    def self.held(node, method)
      return unless method
      return unless GivenNames.bindings(method, node.name) == 1

      nodes = Trees.nodes(method).drop(1)
      return if nodes.any? { |inner| BLOCKS.any? { inner.is_a?(_1) } || exposes_locals?(inner, node) }

      nodes.each { |inner| return inner.value if inner.is_a?(Prism::LocalVariableWriteNode) && inner.name == node.name }
      nil
    end
    private_class_method :held

    # A binding obtained through reflection can rewrite the selected name
    # without a second local assignment. Exclude the send being resolved.
    #: (Prism::Node, Prism::Node) -> bool
    def self.exposes_locals?(inner, read)
      return false unless inner.is_a?(Prism::CallNode)
      return true if %i[binding local_variable_set].include?(inner.name) || ClosedWorld::STRING_EVALS.include?(inner.name) || ClosedWorld::METHOD_OBJECTS.include?(inner.name)
      return false unless ClosedWorld::SENDS.include?(inner.name)

      first = inner.arguments&.arguments&.first
      !first.equal?(read) && !(first.is_a?(Prism::CallNode) && first.receiver.equal?(read))
    end
    private_class_method :exposes_locals?

    BLOCKS = [Prism::BlockNode, Prism::BlockArgumentNode, Prism::LambdaNode, Prism::DefNode].freeze #: Array[Class]

    # The table that `then` hands its block, where the block reads it once:
    # nothing before that read can change it.
    # @rbs node: Prism::Node?
    # @rbs place: Place
    #: (Prism::Node?, Place) -> Prism::HashNode?
    def self.handed(node, place)
      return unless node
      block = place.block or return
      parameters = block.parameters
      name = case parameters
             when Prism::NumberedParametersNode then :_1 if parameters.maximum == 1
             when Prism::ItParametersNode then :it
             when Prism::BlockParametersNode
               given = parameters.parameters
               only = given&.requireds&.first
               only.name if given && given.compact_child_nodes.one? && only.is_a?(Prism::RequiredParameterNode)
             end
      return unless name

      inside = Trees.nodes(block)
      reads = inside.select { |inner| (name == :it && inner.is_a?(Prism::ItLocalVariableReadNode)) || (inner.is_a?(Prism::LocalVariableReadNode) && inner.name == name) }
      return unless reads.one? && reads.first.equal?(node)
      return if GivenNames.bindings(block, name) > (parameters.is_a?(Prism::BlockParametersNode) ? 1 : 0)
      return if inside.any? { |inner| exposes_locals?(inner, node) }

      place.table
    end
    private_class_method :handed

    # The table that a constant holds, where the body of a class or a module
    # around the read writes it, and no other place of any text can.
    # @rbs node: Prism::Node?
    # @rbs place: Place
    # @rbs texts: Hash[String, String]
    #: (Prism::Node?, Place, Hash[String, String]) -> Prism::HashNode?
    def self.constant(node, place, texts)
      return unless node.is_a?(Prism::ConstantReadNode)

      # Ruby looks in the nearest body first, so the one that writes it is
      # the one it finds.
      writes = place.bodies.flat_map { |body| body.is_a?(Prism::StatementsNode) ? body.body : [] }.select { _1.is_a?(Prism::ConstantWriteNode) && _1.name == node.name }
      write = writes.first
      return unless writes.one? && write.is_a?(Prism::ConstantWriteNode)

      # The enclosing body can call an earlier method before it installs
      # this constant. That lookup can still find an outer binding.
      return unless write.location.end_offset < node.location.start_offset

      value = write.value
      table = value.receiver if value.is_a?(Prism::CallNode) && value.name == :freeze && value.arguments.nil? && value.block.nil?
      return unless table.is_a?(Prism::HashNode)

      word = /\b#{Regexp.escape(node.name.name)}\b/
      return if texts.each_value.any?(SETS)
      return unless texts.each_value.sum { |text| text.match?(word) ? writes(text, node.name, word) : 0 } == 1

      table
    end
    private_class_method :constant

    # How often a text writes a constant of the name, counting each string
    # and symbol that spells it.
    # @rbs text: String
    # @rbs name: Symbol
    # @rbs word: Regexp
    #: (String, Symbol, Regexp) -> Integer
    def self.writes(text, name, word)
      result = Trees.of(text)
      # What is not read as Ruby may write it.
      return 2 unless result.success?

      Trees.nodes(result.value).count do |node|
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then node.name == name
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then node.target.name == name
        # A class or a module of the name is another constant.
        when Prism::ClassNode, Prism::ModuleNode then node.name == name
        when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode then node.unescaped.b.match?(word)
        else false
        end
      end
    end
    private_class_method :writes

    # A question to an unbound method, with a method of Ruby's own in place
    # of the one that the text does not give. The name is still read.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> WrittenOut::Edit?
    def self.asked(node)
      return unless ASKS.include?(node.name) && node.arguments.nil? && node.block.nil?

      object = node.receiver
      return unless object.is_a?(Prism::CallNode) && UNBOUND.include?(object.name) && object.block.nil?

      given = object.arguments&.arguments || []
      name = given.first
      return unless given.one? && name && !name.is_a?(Prism::SymbolNode) && !name.is_a?(Prism::StringNode) && !name.is_a?(Prism::SplatNode) && !name.is_a?(Prism::KeywordHashNode) && !name.is_a?(Prism::ForwardingArgumentsNode)

      start = object.location.start_offset
      code = object.slice.b
      code[(name.location.start_offset - start)...(name.location.end_offset - start)] = ":itself".b
      WrittenOut::Edit.new(start:, stop: object.location.end_offset, text: "(#{name.slice}; #{code.force_encoding(object.slice.encoding)})")
    end
    private_class_method :asked
  end
end
