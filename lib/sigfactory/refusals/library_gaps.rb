# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "test_nils"
require_relative "../trees"

module Sigfactory
  # What Ruby's own library does and its signatures in RBS leave out, where
  # the text of the call shows it. Each entry is a fact of the library's
  # code, not of an app.
  #
  # `Open3.capture2e(env, "git", "clone")`: the first argument may be a hash of
  # environment variables. Even signatures that accept this hash can
  # omit spawn options such as chdir.
  #
  # `uri.host.present? && uri.path.length`: `URI::Generic#path` is a String or
  # nil, since `mailto:` has no path. The parser gives a path to each URI that
  # has a host, an empty one at least, and a scheme to each `URI::HTTP`. So
  # behind a test of the host the path is no nil, and behind a test of the
  # class or of the scheme the scheme is none.
  #
  # `%w[red blue].sample.upcase`: Ruby gives nil for an empty list alone, and
  # this one shows its elements, none of them nil. A constant of the same file
  # that holds such a list frozen shows them too.
  #
  # `assert_in_delta 60, seconds, 2`: Minitest only compares the delta, so any
  # number will do, and its signature names Float.
  #
  # `(1..).each { |number| number * 2 }`: the signatures take the missing end
  # for a nil that the elements may be. They start at the number.
  #
  # `TCPServer.new("127.0.0.1", 0)`: the host may be left out in front of the
  # port, a form the checker cannot read, and the signatures give the `open`
  # of a socket as the one of a file.
  #
  # `def label(size = 1, name)`: the checker reads no such parameter in a
  # signature either, so it finds that none fits the def.
  #
  # `Hash.new { |names, id| names[id] = id.to_s }`: the signature gives the
  # block's key the interface of what a hash asks of a key, `hash` and `eql?`,
  # and says nothing of its class.
  #
  # `caller_locations(1, 1).first.path`: a place has no path only where no
  # Ruby code runs below it, and a def is called from some.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class LibraryGaps
    OPEN3 = /\ACannot find compatible overloading of method `(?:capture2e?|capture3|popen2e?|popen3)` of type `singleton\(::Open3\)`/ #: Regexp
    PART = /\AType `\((?:::String \| nil|nil \| ::String)\)` does not have method/ #: Regexp
    MAYBE = /\AType `(?=[^`]*(?:\| nil\b|\(nil \|))\([^`]*\)` does not have method/ #: Regexp

    PARAMETERS = /\AThe method parameter is incompatible with the declaration `\(\*untyped|\AMethod parameters are incompatible with declaration `\(\*untyped/ #: Regexp

    REFUSED = /\A(?:Unexpected positional argument\z|Cannot pass a value of type `|Cannot find compatible overloading of method `(?:open|(?:tc|ud)p_server_(?:sockets|loop))` )/ #: Regexp

    # How many arguments the class takes to make a socket.
    SOCKETS = { "TCPServer" => 1..2, "TCPSocket" => 2..4, "UNIXServer" => 1..1, "UNIXSocket" => 1..1, "UDPSocket" => 0..1 }.freeze #: Hash[String, Range[Integer]]
    SERVERS = %i[tcp_server_sockets tcp_server_loop udp_server_sockets udp_server_loop].freeze #: Array[Symbol]

    # What no socket takes.
    ODD = [Prism::ArrayNode, Prism::HashNode, Prism::SymbolNode, Prism::FloatNode, Prism::SplatNode, Prism::KeywordHashNode, Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

    KEY = /\A(?:Type `::Hash::_Key` does not have method|Cannot pass a value of type `::Hash::_Key` as an argument)/ #: Regexp

    # Array's methods that give an element, and nil only where there is none.
    PICKS = %i[first last sample min max].freeze #: Array[Symbol]

    NUMBER = /\ACannot pass a value of type `::(?:Integer|Rational|BigDecimal|ActiveSupport::Duration)` as an argument of type `::Float`/ #: Regexp

    # Minitest's assertions whose third argument is how far apart two numbers
    # may be, by the name as Rails also gives it.
    NEAR = %i[assert_in_delta refute_in_delta assert_not_in_delta assert_in_epsilon refute_in_epsilon assert_not_in_epsilon].freeze #: Array[Symbol]

    # The methods of a range that hand a block its numbers, first of all.
    COUNTS = %i[all? any? collect detect each each_with_index each_with_object filter filter_map find find_all find_index flat_map lazy map none? reject select step sum take_while].freeze #: Array[Symbol]

    # The options of these methods and of Process.spawn that take no value of
    # a class the text cannot show wrong.
    OPTIONS = %w[chdir stdin_data binmode unsetenv_others pgroup umask close_others].freeze #: Array[String]

    # The tests of a URI's host that hold only where it has one.
    HOSTS = %i[present?].freeze #: Array[Symbol]
    WEB = %w[URI::HTTP URI::HTTPS ::URI::HTTP ::URI::HTTPS].freeze #: Array[String]

    # What an element is written as that is no nil.
    VALUES = [Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::ArrayNode, Prism::HashNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::ProgramNode]

    # @rbs @defines: ^(String, String?) -> bool

    # defines says whether some code of the app may define a method of a name.
    # @rbs defines: ^(String, String?) -> bool
    # @rbs &text: (String) -> String?
    #: (^(String, String?) -> bool) { (String) -> String? } -> void
    def initialize(defines, &text)
      @defines = defines
      @text = text
      @trees = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def known?(diagnostic)
      return true if KEY.match?(diagnostic.message)
      return false unless [OPEN3, MAYBE, NUMBER, PARAMETERS, REFUSED].any? { _1.match?(diagnostic.message) }

      program = @trees[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      return last_required?(program, diagnostic) if PARAMETERS.match?(diagnostic.message)
      return true if REFUSED.match?(diagnostic.message) && socket?(program, diagnostic)

      if OPEN3.match?(diagnostic.message)
        way = down(program) { |node| node.is_a?(Prism::CallNode) && node.receiver&.slice&.delete_prefix("::") == "Open3" && at?(node.location, diagnostic) }
        !way.nil? && environment?(way)
      elsif NUMBER.match?(diagnostic.message)
        way = down(program) { |node| node.is_a?(Prism::CallNode) && NEAR.include?(node.name) && at?((node.arguments&.arguments || [])[2]&.location, diagnostic) }
        call = way&.last
        call.is_a?(Prism::CallNode) && call.receiver.nil? && !@defines.call(call.name.to_s, nil)
      else
        way = down(program) { |node| node.is_a?(Prism::CallNode) && at?(TestNils.place(node), diagnostic) }
        !way.nil? && (picked?(way, program) || counted?(way) || (PART.match?(diagnostic.message) && (part?(way) || caller?(way))))
      end
    end

    private

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> bool
    #: (Prism::Node) { (Prism::Node) -> bool } -> Array[Prism::Node]?
    def down(node, &block)
      return [node] if yield node

      node.compact_child_nodes.each do |child|
        found = down(child, &block)
        return [node, *found] if found
      end
      nil
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic)
      !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # Whether the call is refused for its environment alone: a hash with
    # strings for keys and values comes first, and the rest is what the
    # signature takes.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def environment?(way)
      call = way.last
      return false unless call.is_a?(Prism::CallNode)

      env, *rest = call.arguments&.arguments || [] #: Array[Prism::Node]
      options = rest.pop if rest.last.is_a?(Prism::KeywordHashNode)
      return false unless variables?(env, way) && rest.any? && rest.all? { _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::InterpolatedStringNode) || _1.is_a?(Prism::SplatNode) }

      return true unless options.is_a?(Prism::KeywordHashNode)

      # Ruby evaluates all the values but passes only the last one for
      # each keyword. A splat or an unknown option still ends the match.
      directory = nil #: Prism::Node?
      options.elements.each do |pair|
        return false unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && OPTIONS.include?(key.unescaped)

        directory = pair.value if key.unescaped == "chdir"
      end
      return true if !directory || possible_path?(directory)

      # A wrapper can translate the keyword anywhere on its way to spawn.
      name = call.name.to_s
      [name, name.sub(/\Acapture/, "popen"), "popen_run", "spawn"].uniq.any? { @defines.call(_1, "Open3") }
    end

    # The classes of these literals are disjoint. A conversion defined
    # on a module may still reach any of them.
    DIRECTORY_CLASSES = {
      Prism::NilNode => "NilClass", Prism::TrueNode => "TrueClass", Prism::FalseNode => "FalseClass",
      Prism::SymbolNode => "Symbol", Prism::IntegerNode => "Integer", Prism::FloatNode => "Float",
      Prism::HashNode => "Hash", Prism::ArrayNode => "Array", Prism::RegularExpressionNode => "Regexp"
    }.freeze #: Hash[Class, String]

    # A computed definition can supply a conversion without spelling
    # its name. Keep unknown owners and modules in play. A conversion
    # on another literal class or on a model cannot reach this literal.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    # @rbs owner: String
    # @rbs facts: Facts
    #: (Redefined::Definition, String, String, Facts) -> bool
    def self.conversion?(definition, name, owner, facts)
      return false unless ClosedWorld.hits?(definition, name)
      # A load site supplies no definition itself. Check definitions
      # in the application files that the workspace read.
      return false if definition.label == Redefined::COMPUTED_LOAD

      owners = definition.owners
      return true unless owners && owners.any?

      owners.any? do |target|
        next true if [owner, "Object", "BasicObject", "Numeric"].include?(target)
        next false if DIRECTORY_CLASSES.value?(target) || facts.model(target)

        space = facts.namespace(target) || (facts.outside || []).find { _1.namespace.name == target }&.namespace
        !space || space.kind != "class"
      end
    end

    # A missing chdir keyword in RBS can mask an invalid directory.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def possible_path?(node)
      owner = DIRECTORY_CLASSES[node.class]
      !owner || %w[to_path to_str method_missing].any? { @defines.call(_1, owner) }
    end

    # Whether the node is such a hash, written out or in a local that the
    # block or def around it writes once.
    # @rbs node: Prism::Node?
    # @rbs way: Array[Prism::Node]
    #: (Prism::Node?, Array[Prism::Node]) -> bool
    def variables?(node, way)
      if node.is_a?(Prism::LocalVariableReadNode)
        value = written(node.name, way)
        return !value.nil? && variables?(value, [])
      end
      node.is_a?(Prism::HashNode) && node.elements.all? do |pair|
        pair.is_a?(Prism::AssocNode) && string?(pair.key) && (string?(pair.value) || pair.value.is_a?(Prism::NilNode))
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def string?(node) = node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)

    # The value of a local that its def, or the file, writes in one place.
    # @rbs name: Symbol
    # @rbs way: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Prism::Node?
    def written(name, way)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return
      writes = [] #: Array[Prism::Node]
      each(around) { writes << _1 if names?(_1, name) }
      only = writes.first
      only.value if writes.one? && only.is_a?(Prism::LocalVariableWriteNode)
    end

    # Whether the node gives a local of that name a value: a write, a
    # parameter, or a target of either.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def names?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
        node.name == name
      else false
      end
    end

    # Whether the call is on an element of a list that shows it has one.
    # @rbs way: Array[Prism::Node]
    # @rbs program: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> bool
    def picked?(way, program)
      call = way.last
      pick = call.receiver if call.is_a?(Prism::CallNode)
      return false unless pick.is_a?(Prism::CallNode) && PICKS.include?(pick.name) && pick.arguments.nil? && pick.block.nil?
      return false if @defines.call(pick.name.to_s, "Array")

      list = pick.receiver
      list = frozen_list(list.name, program) if list.is_a?(Prism::ConstantReadNode)
      list.is_a?(Prism::ArrayNode) && list.elements.any? && list.elements.all? { VALUES.include?(_1.class) }
    end

    # Whether the def has a required parameter behind one that it does not
    # require.
    # @rbs program: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> bool
    def last_required?(program, diagnostic)
      way = down(program) { |node| node.is_a?(Prism::DefNode) && node.location.start_line <= diagnostic.line && (node.rparen_loc || node.name_loc).end_line >= diagnostic.line }
      made = way&.last
      made.is_a?(Prism::DefNode) && !(made.parameters&.posts || []).empty?
    end

    # Whether the call makes a socket of as many values as Ruby takes for one.
    # @rbs program: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> bool
    def socket?(program, diagnostic)
      way = down(program) do |node|
        next false unless node.is_a?(Prism::CallNode) && (owner = node.receiver&.slice&.delete_prefix("::"))

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        takes = owner == "Socket" ? (1..2 if SERVERS.include?(node.name)) : (SOCKETS[owner] if %i[new open].include?(node.name))
        !takes.nil? && takes.cover?(given.size) && given.none? { ODD.include?(_1.class) } && [node, *given].any? { at?(_1.location, diagnostic) }
      end
      !way.nil?
    end

    # Whether the call is on a number that an endless range hands a block.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def counted?(way)
      call = way.last
      number = call.receiver if call.is_a?(Prism::CallNode)
      return false unless number.is_a?(Prism::LocalVariableReadNode)

      # The block whose own parameter it is, by how far out the local is.
      blocks = way.each_cons(2).select { |_, child| child.is_a?(Prism::BlockNode) || child.is_a?(Prism::LambdaNode) }
      counts, block = blocks[-1 - number.depth]
      return false unless counts.is_a?(Prism::CallNode) && block.is_a?(Prism::BlockNode) && COUNTS.include?(counts.name)

      parameters = block.parameters
      first = parameters.parameters&.requireds&.first if parameters.is_a?(Prism::BlockParametersNode)
      written = 0
      each(block) { written += 1 if names?(_1, number.name) }
      first.is_a?(Prism::RequiredParameterNode) && first.name == number.name && written == 1 && endless?(counts.receiver) && !@defines.call(counts.name.to_s, "Range")
    end

    # Whether the node is a range from a number with no end, its lazy form,
    # or its steps by a number.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def endless?(node)
      case node
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? && endless?(body.body.first)
      when Prism::RangeNode then node.right.nil? && node.left.is_a?(Prism::IntegerNode)
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        node.block.nil? && ((node.name == :lazy && given.empty?) || (node.name == :step && given.one? && given.first.is_a?(Prism::IntegerNode))) && endless?(node.receiver)
      else false
      end
    end

    # The list that the file's one write of a constant of that name freezes.
    # @rbs name: Symbol
    # @rbs program: Prism::Node
    #: (Symbol, Prism::Node) -> Prism::Node?
    def frozen_list(name, program)
      writes = [] #: Array[Prism::Node]
      each(program) { writes << _1 if (_1.is_a?(Prism::ConstantWriteNode) || _1.is_a?(Prism::ConstantOrWriteNode) || _1.is_a?(Prism::ConstantTargetNode)) && _1.name == name }
      only = writes.first
      value = only.value if writes.one? && only.is_a?(Prism::ConstantWriteNode)
      value.receiver if value.is_a?(Prism::CallNode) && value.name == :freeze && value.arguments.nil?
    end

    # Whether the call is on the path of the place that called the method.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def caller?(way)
      call = way.last
      path = call.receiver if call.is_a?(Prism::CallNode)
      place = path.receiver if path.is_a?(Prism::CallNode) && path.name == :path && path.arguments.nil?
      list = place.receiver if place.is_a?(Prism::CallNode) && place.name == :first && place.arguments.nil?
      list.is_a?(Prism::CallNode) && list.name == :caller_locations && list.receiver.nil? && !@defines.call("caller_locations", nil) && !@defines.call("path", "Thread::Backtrace::Location")
    end

    # Whether the call is on a part of a URI that a test in front of it rules
    # the nil out of.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def part?(way)
      call = way.last
      part = call.receiver if call.is_a?(Prism::CallNode)
      return false unless part.is_a?(Prism::CallNode) && %i[path host scheme].include?(part.name) && part.arguments.nil?

      uri = part.receiver
      return false unless uri.is_a?(Prism::LocalVariableReadNode) && parsed?(uri.name, way) && !changed?(uri.name, way)

      tests(way).any? { |test| tells?(test, uri.name, part.name) }
    end

    # Whether the local holds what `URI.parse` gave, as its one write or as
    # the one parameter of a `tap` on it.
    # @rbs name: Symbol
    # @rbs way: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> bool
    def parsed?(name, way)
      return true if parse?(written(name, way))

      tap = way.reverse.find { |node| node.is_a?(Prism::CallNode) && node.name == :tap && node.block.is_a?(Prism::BlockNode) }
      return false unless tap.is_a?(Prism::CallNode) && parse?(tap.receiver)

      block = tap.block
      parameters = block.parameters if block.is_a?(Prism::BlockNode)
      only = parameters.parameters&.requireds if parameters.is_a?(Prism::BlockParametersNode)
      first = only&.first
      written = 0
      each(tap) { written += 1 if names?(_1, name) }
      first.is_a?(Prism::RequiredParameterNode) && first.name == name && written == 1
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def parse?(node) = node.is_a?(Prism::CallNode) && node.name == :parse && node.receiver&.slice&.delete_prefix("::") == "URI"

    # Whether the code writes a part of the URI, but with a value made from
    # the same part, as `uri.host = uri.host.downcase` is.
    # @rbs name: Symbol
    # @rbs way: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> bool
    def changed?(name, way)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return true
      changes = false
      each(around) do |node|
        next unless node.is_a?(Prism::CallNode) && node.attribute_write? && (uri = node.receiver).is_a?(Prism::LocalVariableReadNode) && uri.name == name

        value = node.arguments&.arguments&.first
        same = value.receiver if value.is_a?(Prism::CallNode) && !value.safe_navigation?
        changes = true unless same.is_a?(Prism::CallNode) && same.name.to_s == node.name.to_s.delete_suffix("=") && same.receiver&.slice == name.to_s
      end
      changes
    end

    # The conditions that hold where the call runs: what stands in front of an
    # `&&` around it, and what an `if` around it asks.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::Node]
    def tests(way)
      way.each_cons(2).flat_map do |around, child|
        case around
        when Prism::AndNode then child.equal?(around.right) ? joined(around.left) : []
        when Prism::IfNode then child.equal?(around.statements) ? joined(around.predicate) : []
        else [] #: Array[Prism::Node]
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def joined(node) = node.is_a?(Prism::AndNode) ? joined(node.left) + joined(node.right) : [node]

    # Whether the condition says that the part of the URI is there.
    # @rbs test: Prism::Node
    # @rbs uri: Symbol
    # @rbs part: Symbol
    #: (Prism::Node, Symbol, Symbol) -> bool
    def tells?(test, uri, part)
      return false unless test.is_a?(Prism::CallNode) && !test.safe_navigation?

      asked = test.receiver
      given = test.arguments&.arguments || [] #: Array[Prism::Node]
      if asked.is_a?(Prism::LocalVariableReadNode) && asked.name == uri
        return part == :scheme && test.name == :is_a? && WEB.include?(given.first&.slice) unless test.name == :host

        return part != :scheme
      end
      return false unless asked.is_a?(Prism::CallNode) && (local = asked.receiver).is_a?(Prism::LocalVariableReadNode) && local.name == uri

      case asked.name
      when :host then part != :scheme && HOSTS.include?(test.name)
      when :scheme then part == :scheme && test.name == :== && given.first.is_a?(Prism::StringNode)
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
