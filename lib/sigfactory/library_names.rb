# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "trees"

module Sigfactory
  # Pure: the text of a library's file and the public methods of the app's
  # own in, the methods that the text may run with what it passes out, each
  # with the line that does. Such a parameter takes what the library passes,
  # and no text of the app shows that (Signatures::Writer).
  #
  # A library's text holds most names with no call of the app's method: in a
  # comment, as the name of a local or of a method of its own, or in a call
  # that passes what the app's method does not take, on which Ruby raises
  # before the body runs. What counts is a call that the method takes, the
  # name as a symbol or a string, which any code may send, the same in code
  # that stands in a string, and a `super` in a method of the name, which may
  # stand in front of the app's. No receiver is asked: a call on self counts
  # too, since the app may inherit from the class or be mixed into it.
  #
  # LibraryCalls answers what such calls pass to a class method, for a rule
  # that types from it. This asks less, so a text that it cannot read counts
  # for each name that it holds as a word.
  #
  # It knows Prism and nothing of gems, files, or the booted app.
  module LibraryNames
    # @rbs!
    #   type parameters = Array[[String, String?]]

    # What a call passes: how many arguments by place, the keywords, and
    # whether a splat may add more of either.
    Passed = Data.define(
      :count, #: Integer
      :keywords, #: Array[String]
      :spread, #: bool
      :keyword_spread #: bool
    )

    # The kinds of Ruby text that Prism reads.
    RUBY = %w[.rb .rake .ru .ruby .builder .jbuilder].freeze #: Array[String]

    # The libraries that Ruby loads as machine code.
    COMPILED = %w[.so .bundle .dylib].freeze #: Array[String]

    # What says that a compiled file is not made from C or C++ alone. Those
    # end each name with a zero byte, which a call by a name needs; Rust and
    # Go write one name beside the next.
    UNENDED = ["RUST_".b, "/rustc/".b, "Go build".b].freeze #: Array[String]

    # What an ERB template prints as it stands.
    PRINTED = /(?:\A|%>).*?(?:<%(?!%)|\z)/mn #: Regexp

    # A word of a text that may be a method's name.
    WORD = /[A-Za-z_\x80-\xff][\w\x80-\xff]*[?!]?/n #: Regexp

    # How many names are looked for one at a time. More are looked up among
    # the words of the text, which are read once.
    FEW = 40 #: Integer

    # The bytes at the end of a name that say which names a piece of a
    # compiled file may end with.
    TAIL = 4 #: Integer

    # The methods whose block gets one value or two. So `&:name` runs the
    # name on the first with the other as its argument, and with no more.
    YIELDING = %i[
      all? any? collect collect_concat count detect drop_while each each_with_index each_with_object filter filter_map find
      find_all find_each find_index flat_map group_by index inject map max_by min_by none? one? partition reduce reject
      select sort sort_by sum take_while tally_by tap then times to_set uniq
    ].freeze #: Array[Symbol]

    # Which of the methods the text may run, by name and by what each takes,
    # with the line, 0 where the file has none.
    # @rbs text: String
    # @rbs kind: String -- the end of the file's name, as `.rb`
    # @rbs asked: Hash[String, Array[parameters]] -- what the methods of each name take
    # @rbs literals: Set[[String, parameters]]
    #: (String, String, Hash[String, Array[parameters]], ?Set[[String, parameters]]) -> Hash[[String, parameters], Integer]
    def self.in(text, kind, asked, literals = Set.new)
      raw = text.b
      return every(compiled(raw, asked)) { 0 } if COMPILED.include?(kind)

      # Most files hold none of the names, and Ruby finds a piece of a text
      # many times faster than any pattern does, but once for each name.
      asked = asked.select { |name, _| raw.include?(name.b) } if asked.size <= FEW
      return {} if asked.empty?

      raw = raw.gsub(PRINTED) { |printed| "#{"\n" * printed.count("\n")} " } if kind == ".erb"
      held = words(raw)
      asked = asked.select { |name, _| held.include?(name.b) }
      return {} if asked.empty?

      result = Trees.parse(text) if RUBY.include?(kind)
      return Reading.new(asked, literals).read(result.value) if result&.success?

      every(asked) { |name| raw.byteslice(0, (raw =~ word(name)).to_i).to_s.count("\n") + 1 }
    end

    # The words of a text (WORD), each once. Ruby cuts a text at spaces many
    # times faster than it runs a pattern over it, so the pattern reads only
    # the pieces that may hold more than one word or begin inside one.
    # @rbs raw: String
    #: (String) -> Set[String]
    def self.words(raw)
      found = Set.new #: Set[String]
      raw.tr("^A-Za-z0-9_?!\x80-\xff".b, " ").split(" ").to_set.each do |piece|
        piece.match?(/\A[A-Za-z_\x80-\xff][\w\x80-\xff]*[?!]?\z/n) ? found << piece : found.merge(piece.scan(WORD).map(&:to_s))
      end
      found
    end
    private_class_method :words

    # The methods whose name a compiled file may hold, of the ones that its
    # bytes do. In one made from C it may be the end of a longer name, since
    # a linker keeps such two once.
    # @rbs raw: String
    # @rbs asked: Hash[String, Array[parameters]]
    #: (String, Hash[String, Array[parameters]]) -> Hash[String, Array[parameters]]
    def self.compiled(raw, asked)
      return asked.select { |name, _| raw.include?(name.b) } if UNENDED.any? { raw.include?(_1) }

      asked = asked.select { |name, _| name.b.match?(/\A[\w\x80-\xff]+[?!]?\z/n) }
      # The app may define `String#bytesize` again, and this runs inside it.
      long = asked.keys.select { _1.b.size >= TAIL }
      return asked.select { |name, _| raw.include?("#{name}\0".b) } if long.size <= FEW

      tails = long.group_by { _1.b.byteslice(-TAIL, TAIL) } #: Hash[String?, Array[String]]
      ended = raw.squeeze("\0").split("\0", -1)[...-1].to_a.to_set #: Set[String]
      ends = Set.new #: Set[String]
      ended.each { |text| tails[text.byteslice(-TAIL, TAIL)]&.each { |name| ends << name if text.end_with?(name.b) } }
      asked.select { |name, _| name.b.size < TAIL ? raw.include?("#{name}\0".b) : ends.include?(name) }
    end
    private_class_method :compiled

    # @rbs asked: Hash[String, Array[parameters]]
    #: (Hash[String, Array[parameters]]) { (String) -> Integer } -> Hash[[String, parameters], Integer]
    def self.every(asked) = asked.flat_map { |name, all| all.map { [[name, _1], yield(name)] } }.to_h
    private_class_method :every

    # @rbs name: String
    #: (String) -> Regexp
    def self.word(name) = Regexp.new("(?<![a-zA-Z0-9_\x80-\xff])#{Regexp.escape(name)}(?![a-zA-Z0-9_?!\x80-\xff])".b, Regexp::NOENCODING)

    # Whether Ruby runs a method that takes these parameters where a call
    # passes this. It raises on any other call before the body starts.
    # @rbs parameters: parameters
    # @rbs passed: Passed
    #: (parameters, Passed) -> bool
    def self.takes?(parameters, passed)
      kinds = parameters.map(&:first)
      required = kinds.count("req")
      most = kinds.include?("rest") ? nil : required + kinds.count("opt")
      given = !passed.keywords.empty? || passed.keyword_spread
      # A method that takes no keyword gets them as one more argument.
      keyed = kinds.any? { %w[key keyreq keyrest].include?(_1) }
      counts = given && !keyed ? [passed.count + 1, (passed.count if passed.keywords.empty?)].compact : [passed.count]
      return false unless counts.any? { |count| (passed.spread || count >= required) && (most.nil? || count <= most) }
      return true unless keyed

      needed = parameters.filter_map { |kind, name| name if kind == "keyreq" }
      known = parameters.filter_map { |kind, name| name if %w[key keyreq].include?(kind) }
      (passed.keyword_spread || (needed - passed.keywords).empty?) && (kinds.include?("keyrest") || (passed.keywords - known).empty?)
    end

    # The reading of one Ruby text.
    class Reading
      # @rbs @asked: Hash[String, Array[parameters]]
      # @rbs @words: Hash[String, Regexp]
      # @rbs @any: Regexp
      # @rbs @found: Hash[[String, parameters], Integer]
      # @rbs @literals: Set[[String, parameters]]

      # @rbs asked: Hash[String, Array[parameters]]
      # @rbs literals: Set[[String, parameters]]
      #: (Hash[String, Array[parameters]], ?Set[[String, parameters]]) -> void
      def initialize(asked, literals = Set.new)
        @literals = literals
        @asked = asked
        @words = asked.keys.to_h { [_1, LibraryNames.word(_1)] }
        @any = Regexp.union(*@words.values)
        @found = {}
      end

      # @rbs tree: Prism::Node
      # @rbs line: Integer? -- where the text stands, for code in a string
      #: (Prism::Node, ?Integer?) -> Hash[[String, parameters], Integer]
      def read(tree, line = nil)
        settled = Set.new.compare_by_identity #: Set[Prism::Node?]
        # Each node, and beside it the name of the method whose body it is
        # in. The place is asked where a name counts alone: a library's text
        # holds many more nodes than that.
        nodes = [tree] #: Array[Prism::Node]
        methods = [nil] #: Array[String?]
        index = 0
        while (node = nodes[index])
          method = methods[index]
          index += 1
          case node
          when Prism::DefNode then method = node.name.to_s
          when Prism::SuperNode, Prism::ForwardingSuperNode then open(method, line || node.location.start_line) if method
          when Prism::CallNode then settled.merge(call(node, line))
          when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then open(node.read_name.to_s, line || node.location.start_line, NOTHING)
          when Prism::SymbolNode then literal(node.unescaped, line || node.location.start_line) if @asked.key?(node.unescaped) && !settled.include?(node)
          when Prism::StringNode, Prism::XStringNode then string(node.unescaped, node, line) unless settled.include?(node)
          end
          node.compact_child_nodes.each do |part|
            nodes << part
            methods << method
          end
        end
        @found
      end

      private

      NONE = Array.new(0).freeze #: Array[untyped]
      NOTHING = Passed.new(count: 0, keywords: [], spread: false, keyword_spread: false) #: Passed

      # @rbs name: String
      # @rbs line: Integer
      # @rbs passed: Passed? -- nil where it may be anything
      #: (String, Integer, ?Passed?) -> void
      def open(name, line, passed = nil)
        @asked[name]&.each { |parameters| @found[[name, parameters]] ||= line if passed.nil? || LibraryNames.takes?(parameters, passed) }
      end

      # Keep the same first match and arities. A literal is evidence of
      # a possible reflective call, not a call with known arguments.
      # @rbs name: String
      # @rbs line: Integer
      #: (String, Integer) -> void
      def literal(name, line)
        @asked.fetch(name).each do |parameters|
          next if @found.key?([name, parameters])

          @found[[name, parameters]] = line
          @literals << [name, parameters]
        end
      end

      # Reads what one call runs, and returns the names in it that run
      # nothing more.
      # @rbs node: Prism::CallNode
      # @rbs line: Integer?
      #: (Prism::CallNode, Integer?) -> Array[Prism::Node?]
      def call(node, line)
        arguments = node.arguments&.arguments || NONE
        first = arguments.first
        called = node.name.to_s
        open(called, line || node.location.start_line, passed(arguments)) if @asked.key?(called)
        settled = nil #: Array[Prism::Node?]?
        if (name = written(first))
          if ClosedWorld::SENDS.include?(node.name) || ClosedWorld::TRIES.include?(node.name)
            open(name, line || node.location.start_line, passed(arguments.drop(1)))
            settled = [first]
          elsif node.name == :respond_to? then settled = [first]
          end
        end
        block = node.block
        if block.is_a?(Prism::BlockArgumentNode) && (name = written(block.expression)) && YIELDING.include?(node.name)
          [0, 1].each { |count| open(name, line || node.location.start_line, NOTHING.with(count:)) }
          settled = [*settled, block.expression]
        end
        settled || NONE
      end

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def written(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

      # A string may be the name, or code that a library runs. A piece that
      # is no code alone counts where the name stands as a call does in it.
      # @rbs text: String
      # @rbs node: Prism::Node
      # @rbs line: Integer?
      #: (String, Prism::Node, Integer?) -> void
      def string(text, node, line)
        return literal(text, line || node.location.start_line) if @asked.key?(text)

        raw = text.b
        return unless raw.match?(@any)

        line ||= node.location.start_line
        held = @words.select { |_, word| raw.match?(word) }.keys
        code = Trees.parse(text)
        return Reading.new(@asked.slice(*held)).read(code.value, line).each { |key, at| @found[key] ||= at } if code.success?

        held.each { |name| open(name, line) if raw.match?(/\.#{Regexp.escape(name)}(?![\w?!])|(?<!\w)#{Regexp.escape(name)}\(/n) }
      end

      # @rbs arguments: Array[Prism::Node]
      #: (Array[Prism::Node]) -> Passed
      def passed(arguments)
        last = arguments.last
        pairs = last.is_a?(Prism::KeywordHashNode) ? last.elements : [] #: Array[Prism::Node]
        single = arguments.reject { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        keywords = pairs.filter_map { |pair| (key = pair.key).is_a?(Prism::SymbolNode) ? key.unescaped : nil if pair.is_a?(Prism::AssocNode) }
        # A splat may carry keywords too, in a Hash that ruby2_keywords marked.
        spread = arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        Passed.new(count: single.size, keywords:, spread:, keyword_spread: spread || keywords.size < pairs.size)
      end
    end
  end
end
