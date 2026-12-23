# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "literal"
require_relative "closed_world"

module Sigfactory
  # Pure: a library's Ruby text and the names of class methods of the app
  # in, the calls in it that may reach one of them out, each with what it
  # passes. GivenNames reads every caller of such a method from the app's
  # texts. A library that holds an object of the class reaches the class
  # through it, as `object.class.load(rows, :last)` does, and no text of the
  # app shows that. Reflect asks this of each Ruby file of the bundle,
  # loaded or not, since a library may load one of its files at any time.
  #
  # A common name such as `load` is called everywhere, and the number of
  # arguments tells most of those calls apart: Ruby raises on a call that
  # passes more or fewer than the method takes. So a call is its arguments
  # by place, each the symbol that is written there or nil. A call by a name
  # that the library computes in whole shows nothing here.
  #
  # It knows Prism and nothing of gems, files, or the booted app.
  module LibraryCalls
    # What a call passes, by place: the symbol written there, or nil for any
    # other value. The whole is nil where it may pass any number.
    # @rbs!
    #   type passed = Array[String?]?

    # Ruby's calls by a name, and Active Support's.
    SENDS = [*ClosedWorld::SENDS, *ClosedWorld::TRIES].freeze #: Array[Symbol]

    # A call by a name written in part.
    PARTLY = /\b(?:#{Regexp.union((SENDS + ClosedWorld::METHOD_OBJECTS).map(&:to_s)).source})[ (]*:?"[^"\n]*#\{/n #: Regexp

    # The calls that run or name a file.
    REQUIRES = %i[require require_relative load autoload].freeze #: Array[Symbol]

    # Where a call stands: the def that runs it, with no block between, and
    # whether self may be a class of the app there.
    Place = Data.define(
      :method, #: Prism::DefNode?
      :host, #: String?
      :open #: bool
    )

    # What the calls of a text pass, by the name they may call. names gives
    # for each name the last names of the classes that define it, since a
    # constant in a library is the library's own unless it is called like
    # one of them. selves are the last names of the classes and modules
    # whose methods a class answers for itself, as Object's and Class's: in
    # the methods of any other, self is no class of the app.
    # @rbs text: String
    # @rbs names: Hash[String, Array[String]]
    # @rbs selves: Set[String]
    #: (String, Hash[String, Array[String]], Set[String]) -> Hash[String, Array[passed]]
    def self.in(text, names, selves)
      found = {} #: Hash[String, Array[passed]]
      return found if names.empty? || !(text.b.match?(mentions(names.keys)) || text.b.match?(PARTLY))

      result = Prism.parse(text)
      # A template of a generator, which no process runs as it is.
      return found unless result.success?

      queue = [[result.value, Place.new(method: nil, host: nil, open: true)]] #: Array[[Prism::Node, Place]]
      while (node, place = queue.shift)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          host = node.name.to_s
          place = Place.new(method: nil, host: host, open: selves.include?(host))
        # The class of an object that only the run knows.
        when Prism::SingletonClassNode then place = Place.new(method: nil, host: nil, open: true) unless node.expression.is_a?(Prism::SelfNode)
        when Prism::DefNode then place = place.with(method: node, open: place.open || !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)))
        # A block may run with any object as self.
        when Prism::BlockNode, Prism::LambdaNode then place = Place.new(method: nil, host: nil, open: true)
        when Prism::CallNode
          called(node, names, place).each { |name, passed| (found[name] ||= []).concat(passed) }
        end
        node.compact_child_nodes.each { queue << [_1, place] }
      end
      found.transform_values(&:uniq)
    end

    # The files that a text runs by a path it writes, each with the call.
    # @rbs text: String
    #: (String) -> Array[[Symbol, String]]
    def self.requires(text)
      found = [] #: Array[[Symbol, String]]
      return found unless text.b.match?(/\b(?:require|load|autoload)/n)

      queue = [Prism.parse(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && REQUIRES.include?(node.name)

        path = node.arguments&.arguments&.[](node.name == :autoload ? 1 : 0)
        found << [node.name, path.unescaped] if path.is_a?(Prism::StringNode)
      end
      found
    end

    # Whether a name written in part can be the name.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def self.partly?(node, name)
      return false unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

      head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : "" }
      !"#{head}#{tail}".empty? && name.match?(/\A#{head}.*#{tail}\z/m)
    end
    private_class_method :partly?

    # @rbs names: Array[String]
    #: (Array[String]) -> Regexp
    def self.mentions(names) = Regexp.new("(?<![a-zA-Z0-9_])(?:#{names.map { Regexp.escape(_1) }.join("|")})(?![a-zA-Z0-9_])".b, Regexp::NOENCODING)
    private_class_method :mentions

    # What one call passes to each of the names that it may call.
    # @rbs node: Prism::CallNode
    # @rbs names: Hash[String, Array[String]]
    # @rbs place: Place
    #: (Prism::CallNode, Hash[String, Array[String]], Place) -> Hash[String, Array[passed]]
    def self.called(node, names, place)
      arguments = node.arguments&.arguments || []
      found = {} #: Hash[String, Array[passed]]
      # Each element of what the call yields, with the rest as arguments.
      block = node.block
      if block.is_a?(Prism::BlockArgumentNode) && (name = literal(block.expression)) && names.key?(name)
        found[name] = [nil]
      end
      name = node.name.to_s
      if ClosedWorld::STRING_EVALS.include?(node.name)
        code = arguments.map(&:slice).join("\n").b
        names.each_key { found[_1] = [nil] if code.match?(mentions([_1])) }
      elsif SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
        first = arguments.first
        name = literal(first)
        (name ? names.keys & [name] : names.keys.select { partly?(first, _1) }).each do |each|
          next unless reaches?(node.receiver, names.fetch(each), place)

          found[each] = ClosedWorld::METHOD_OBJECTS.include?(node.name) ? [nil] : passed(arguments.drop(1), nil)
        end
      elsif names.key?(name) && reaches?(node.receiver, names.fetch(name), place)
        method = place.method
        found[name] = passed(arguments, (method if method&.name == node.name))
      end
      found
    end
    private_class_method :called

    # Whether a receiver may be a class of the app.
    # @rbs receiver: Prism::Node?
    # @rbs owners: Array[String]
    # @rbs place: Place
    #: (Prism::Node?, Array[String], Place) -> bool
    def self.reaches?(receiver, owners, place)
      case receiver
      when nil, Prism::SelfNode then place.open
      when Prism::ConstantReadNode, Prism::ConstantPathNode then owners.include?(receiver.name.to_s)
      else true
      end
    end
    private_class_method :reaches?

    # What these arguments pass. Keywords are one more where the method
    # takes none. A def that hands on what it got under its own name passes
    # what its caller did, and that call is read where it stands.
    # @rbs arguments: Array[Prism::Node]
    # @rbs relay: Prism::DefNode?
    #: (Array[Prism::Node], Prism::DefNode?) -> Array[passed]
    def self.passed(arguments, relay)
      if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        return relay && hands_on?(relay, arguments) ? [] : [nil]
      end

      # Only a symbol stays the name that is written, as in GivenNames.
      single = arguments.reject { _1.is_a?(Prism::KeywordHashNode) }.map { _1.is_a?(Prism::SymbolNode) ? Literal.symbol(_1.unescaped)&.to_s : nil }
      single.size == arguments.size ? [single] : [single, [*single, nil]]
    end
    private_class_method :passed

    # Whether a def passes on what it takes: each of its required ones, the
    # rest as it got it, and its keywords.
    # @rbs method: Prism::DefNode
    # @rbs arguments: Array[Prism::Node]
    #: (Prism::DefNode, Array[Prism::Node]) -> bool
    def self.hands_on?(method, arguments)
      taken = method.parameters or return false
      return false unless taken.optionals.empty? && taken.posts.empty? && taken.keywords.empty?

      keywords, others = arguments.partition { _1.is_a?(Prism::KeywordHashNode) }
      return false unless keywords.all? { |node| (_ = node).elements.all? { _1.is_a?(Prism::AssocSplatNode) } }

      rest, single = others.partition { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      return false unless rest.size == 1 && single.size == taken.requireds.size && single.zip(taken.requireds).all? { |value, own| value.is_a?(Prism::LocalVariableReadNode) && own.is_a?(Prism::RequiredParameterNode) && value.name == own.name }
      return taken.keyword_rest.is_a?(Prism::ForwardingParameterNode) if rest.first.is_a?(Prism::ForwardingArgumentsNode)
      return false unless (kept = taken.rest).is_a?(Prism::RestParameterNode)

      value = (_ = rest.first).expression #: Prism::Node?
      return kept.name.nil? if value.nil?

      # A rest that is read elsewhere too may be changed before it goes on.
      value.is_a?(Prism::LocalVariableReadNode) && value.name == kept.name && reads(method.body, value.name) == 1
    end
    private_class_method :hands_on?

    # How often a body reads or writes a local.
    # @rbs body: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> Integer
    def self.reads(body, name)
      queue = [body].compact #: Array[Prism::Node]
      count = 0
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        count += 1 if node.class.name.to_s.include?("LocalVariable") && (_ = node).name == name
      end
      count
    end
    private_class_method :reads

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil
    private_class_method :literal
  end
end
