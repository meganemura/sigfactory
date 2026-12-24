# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: the texts of the libraries in, the reads of an element by a written
  # key (`DEFAULT[:search]`) of a hash that a constant holds, out, each with
  # whether every text that may write that element gives it what stands there.
  # A library sends such an element, as `model.send(DEFAULT[:search], term)`
  # does where `DEFAULT[:search] ||= :search` stands above it, and
  # LibraryValues reads the names that stand in the texts.
  #
  # LibraryCalls.tables asks the same of a whole constant by its last name.
  # A name such as DEFAULT is a constant of many libraries, and one of them
  # that computes any element would answer for all. Here a read goes to the
  # constant of the class that the text around it opens, as Ruby looks it up,
  # and the elements of other keys do not count. A send of what a method
  # answers, as `actual.send(handler.should_method, matcher)`, is settled in
  # the same way by the defs of the name (answers).
  #
  # It knows Prism and nothing of gems, files, or the booted app.
  module LibraryElements
    # The calls that take or give a constant by a name.
    BY_NAME = %i[const_set const_get remove_const].freeze #: Array[Symbol]

    # One use of a constant: the classes and modules around it, innermost
    # first, the constant as written, and the key it reads or writes there,
    # nil for any key.
    Use = Data.define(
      :around, #: Array[String]
      :written, #: String?
      :key, #: String?
      :kept #: bool
    )

    # The reads of the texts whose element is one that stands in a text, each
    # by its word (word).
    # @rbs texts: Enumerable[String]
    # @rbs asked: Set[String] -- the last names of the constants
    #: (Enumerable[String], Set[String]) -> Hash[Symbol, bool]
    def self.settled(texts, asked)
      none = {} #: Hash[Symbol, bool]
      return none if asked.empty?

      about = Regexp.new("\\b(?:#{asked.map { Regexp.escape(_1) }.join("|")})\\b", Regexp::NOENCODING)
      hashes = Hash.new { |all, path| all[path] = [] } #: Hash[String, Array[Prism::Node?]]
      fills = Hash.new { |all, name| all[name] = [] } #: Hash[String, Array[Use]]
      reads = [] #: Array[Use]
      lost = Set.new #: Set[String]
      texts.each do |text|
        next unless text.b.match?(about)

        within(Prism.parse(text).value) do |node, around|
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
            hashes[path(around, node.name.to_s)] << node.value if asked.include?(node.name.to_s)
          when Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ClassNode, Prism::ModuleNode
            lost << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
            lost << node.target.name.to_s
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
            fill = use(node.receiver, around, node.arguments&.arguments&.first, node.is_a?(Prism::IndexOperatorWriteNode) ? nil : node.value) or next
            fills[last(node.receiver)] << fill
          when Prism::IndexTargetNode
            fill = use(node.receiver, around, node.arguments&.arguments&.first, nil) or next
            fills[last(node.receiver)] << fill
          when Prism::CallNode
            given = node.arguments&.arguments || [] #: Array[Prism::Node]
            lost << LibraryCalls.literal(given.first).to_s.split("::").last.to_s if BY_NAME.include?(node.name) && given.first && LibraryCalls.literal(given.first)
            read = use(node.receiver, around, given.first, nil) or next
            if LibraryCalls::ELEMENTS.include?(node.name) && node.block.nil? && given.size == 1 then reads << read
            elsif LibraryCalls::READS.include?(node.name) then next
            elsif %i[[]= store].include?(node.name) && given.size == 2 then fills[last(node.receiver)] << read.with(kept: LibraryCalls.stands?(given.fetch(1)))
            else fills[last(node.receiver)] << read.with(key: nil)
            end
          end
        end
      end
      paths = hashes.keys.to_set
      reads.uniq.select { stands?(_1, paths, hashes, fills, lost) }.to_h { [word(_1), true] }
    end

    # The nodes of a tree that read an element which `settled` says stands in
    # a text: the constant that each is read of.
    # @rbs tree: Prism::Node
    # @rbs settled: Hash[Symbol, bool]
    #: (Prism::Node, Hash[Symbol, bool]) -> Array[Prism::Node]
    def self.reads(tree, settled)
      found = [] #: Array[Prism::Node]
      return found if settled.empty?

      within(tree) do |node, around|
        next unless node.is_a?(Prism::CallNode) && LibraryCalls::ELEMENTS.include?(node.name) && (from = node.receiver)

        read = use(from, around, node.arguments&.arguments&.first, nil)
        found << from if read && settled[word(read)]
      end
      found
    end

    # The methods whose every def in the texts gives a name that stands there,
    # as `def self.should_method = :should` does, and that no text makes in
    # another way that shows its name, each by its word (answer).
    # @rbs texts: Enumerable[String]
    # @rbs asked: Set[String]
    #: (Enumerable[String], Set[String]) -> Hash[Symbol, bool]
    def self.answers(texts, asked)
      about = asked.to_h { [_1, /(?<![A-Za-z0-9_])#{Regexp.escape(_1)}(?![A-Za-z0-9_?!])/n] }
      given = asked.to_h { [_1, []] } #: Hash[String, Array[bool]]
      texts.each do |text|
        raw = text.b
        names = about.filter_map { |name, pattern| name if raw.include?(name) && raw.match?(pattern) }
        next if names.empty?

        within(Prism.parse(text).value) do |node, _|
          case node
          when Prism::DefNode
            given.fetch(node.name.to_s) << names?(node.body) if names.include?(node.name.to_s)
          # The name as a value may make the method: `attr_accessor :sender`.
          when Prism::SymbolNode, Prism::StringNode
            name = node.unescaped.b.delete_prefix("@").delete_suffix("=")
            given.fetch(name) << false if names.include?(name)
          end
        end
      end
      given.select { |_, kinds| kinds.any? && kinds.all? }.to_h { |name, _| [answer(name), true] }
    end

    # What names a method in the answers.
    # @rbs name: String | Symbol
    #: (String | Symbol) -> Symbol
    def self.answer(name) = :"def #{name}"

    # Whether a def gives one name that stands in its body.
    #: (Prism::Node?) -> bool
    def self.names?(body) = body.is_a?(Prism::StatementsNode) && body.body.size == 1 && (body.body.first.is_a?(Prism::SymbolNode) || body.body.first.is_a?(Prism::StringNode))
    private_class_method :names?

    # What names a read in the answers.
    # @rbs read: Use
    #: (Use) -> Symbol
    def self.word(read) = :"#{read.around.join(" ")} #{read.written}[#{read.key}]"
    private_class_method :word

    # @rbs read: Use
    # @rbs paths: Set[String]
    # @rbs hashes: Hash[String, Array[Prism::Node?]]
    # @rbs fills: Hash[String, Array[Use]]
    # @rbs lost: Set[String]
    #: (Use, Set[String], Hash[String, Array[Prism::Node?]], Hash[String, Array[Use]], Set[String]) -> bool
    def self.stands?(read, paths, hashes, fills, lost)
      name = read.written.to_s.split("::").last.to_s
      path = held(read, paths)
      return false if path.nil? || lost.include?(name)
      return false unless hashes.fetch(path).all? { gives?(_1, read.key) }

      fills.fetch(name, []).all? do |fill|
        next true if fill.kept || (fill.key && read.key && fill.key != read.key)

        # One whose constant is not known may write this one.
        other = held(fill, paths)
        !other.nil? && other != path
      end
    end
    private_class_method :stands?

    # Whether a value is a hash with written keys whose element of the key
    # stands in the text, or that has none.
    # @rbs value: Prism::Node?
    # @rbs key: String? -- nil for any
    #: (Prism::Node?, String?) -> bool
    def self.gives?(value, key)
      value = value.receiver if value.is_a?(Prism::CallNode) && value.name == :freeze
      return false unless value.is_a?(Prism::HashNode)

      value.elements.all? do |each|
        next false unless each.is_a?(Prism::AssocNode) && (written = LibraryCalls.literal(each.key))

        (key && written != key) || LibraryCalls.stands?(each.value)
      end
    end
    private_class_method :gives?

    # The path of the constant that a use names: the first class around it
    # under which one of the path stands, as Ruby asks them, or the one of
    # that very path. nil where a class above may give it.
    # @rbs use: Use
    # @rbs paths: Set[String]
    #: (Use, Set[String]) -> String?
    def self.held(use, paths)
      written = use.written or return
      return written.delete_prefix("::").then { _1 if paths.include?(_1) } if written.start_with?("::")

      inside = use.around.map { "#{_1}::#{written}" }.find { paths.include?(_1) }
      inside || (written if (use.around.empty? || written.include?("::")) && paths.include?(written))
    end
    private_class_method :held

    # @rbs of: Prism::Node?
    # @rbs around: Array[String]
    # @rbs key: Prism::Node?
    # @rbs value: Prism::Node?
    #: (Prism::Node?, Array[String], Prism::Node?, Prism::Node?) -> Use?
    def self.use(of, around, key, value)
      return unless of.is_a?(Prism::ConstantReadNode) || of.is_a?(Prism::ConstantPathNode)

      Use.new(around:, written: written(of), key: LibraryCalls.literal(key), kept: !value.nil? && LibraryCalls.stands?(value))
    end
    private_class_method :use

    # A constant as the text writes it, nil where a part of it is computed.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.written(node)
      node.slice.gsub(/\s/, "").then { _1 if _1.match?(/\A(?:::)?\w+(?:::\w+)*\z/) }
    end
    private_class_method :written

    # The last name of a constant, also where the rest of it is computed.
    #: (Prism::Node?) -> String
    def self.last(node) = (_ = node).name.to_s
    private_class_method :last

    # @rbs around: Array[String]
    # @rbs name: String
    #: (Array[String], String) -> String
    def self.path(around, name) = around.empty? ? name : "#{around.first}::#{name}"
    private_class_method :path

    # Each node of a tree with the paths of the classes and modules around it,
    # innermost first.
    # @rbs tree: Prism::Node
    #: (Prism::Node) { (Prism::Node, Array[String]) -> void } -> void
    def self.within(tree)
      queue = [[tree, []]] #: Array[[Prism::Node, Array[String]]]
      queue.each do |node, around|
        yield node, around
        body = nil #: Prism::Node?
        inside = around
        case node
        when Prism::ClassNode, Prism::ModuleNode
          body = node.body
          written = written(node.constant_path)
          # A class whose path only the run knows has a name of no other.
          own = written.nil? ? "?#{node.location.start_offset}" : written
          inside = [own.start_with?("::") ? own.delete_prefix("::") : path(around, own), *around]
        when Prism::SingletonClassNode
          body = node.body
          inside = [path(around, "<<"), *around]
        end
        node.compact_child_nodes.each { queue << [_1, _1.equal?(body) ? inside : around] }
      end
    end
    private_class_method :within
  end
end
