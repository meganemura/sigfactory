# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Which text of the app may put another value into the parameters of a
  # request under a key that the route gives. It is pure: the app's texts and
  # the keys in, the first place out. It knows Prism and nothing of files,
  # Rails, or Steep.
  #
  # The router writes a segment of the path as a String, and it wins over the
  # body and the query. Code that writes another value has to name the
  # parameters: `params`, `parameters`, `path_parameters`, the variable behind
  # them, or the header under which the request holds them. So this asks each
  # place that names them, in any file and on any receiver, and lists what
  # only reads. Every other place counts, so a constraint of a route, a
  # subscriber, or a service that is handed the controller needs no rule of
  # its own.
  #
  # `query_parameters` and `request_parameters` do not count, since a key of
  # the path wins over both when the request joins them. Code of the app that
  # writes the header under a name that no text spells is the premise that the
  # values a library holds rest on.
  #
  # A controller test hands its action the keys of the path itself, with no
  # router. Rails calls to_param on each value and keeps a list as a list, so
  # a value there that is a list, true, or false counts, and so does a
  # to_param of the app that the text does not show to give a String.
  class RequestWrites
    OBJECTS = %i[params parameters path_parameters].to_set.freeze #: Set[Symbol]
    # What a text can spell to reach them another way.
    NAMES = %w[params parameters path_parameters params= parameters= path_parameters= @_params _params update_param delete_param
               assign_parameters].to_set.freeze #: Set[String]
    # The names of the headers in the request's env, with the method that
    # Rack reads them by.
    HEADER = /action_dispatch\.request\.(?:path_|param|\x00|\z)|\bpath_parameters\b|@_params\b/ #: Regexp
    # A string may be code that is run, or a template that code writes out,
    # so the word counts in any string that holds a sign of code. A message,
    # and the name of a test, hold none.
    WORD = /(?<![\w:-])(?:params|parameters)(?![\w-]|:\w)/ #: Regexp
    SIGNS = /[=<>\[\]{}()|;&@\n]|\w\.\w/ #: Regexp
    # The calls of a test framework whose string is the name of a test.
    TITLED = %i[test it specify describe context scenario].to_set.freeze #: Set[Symbol]
    # The calls that run a string.
    RUN = %i[eval instance_eval class_eval module_eval instance_exec].to_set.freeze #: Set[Symbol]
    HINT = /param|action_dispatch|\\|["']\s*["']/ #: Regexp

    # The calls on the parameters that change none of them. What a call
    # gives is a copy or a value of one key: a String that is changed in
    # place is a String.
    READS = %i[[] fetch dig require permit expect expect! key? has_key? include? member? value? has_value? present? blank? empty? any? none?
               keys values values_at slice except without to_unsafe_h to_unsafe_hash permitted? each_with_object
               map flat_map filter_map select filter reject transform_values transform_keys merge reverse_merge with_defaults deep_dup dup clone
               deep_transform_keys inspect to_s to_query to_param count size length == != eql? hash as_json to_json sum find detect all? sort_by nil? is_a? kind_of? class].to_set.freeze #: Set[Symbol]
    # What gives the parameters themselves, or may.
    SELVES = %i[permit! presence to_h to_hash to_a each each_pair each_key each_value itself].to_set.freeze #: Set[Symbol]
    # What writes one key, which the first argument gives.
    KEYED = %i[[]= store delete].to_set.freeze #: Set[Symbol]
    # The calls of Rails and of Ruby that copy what they are handed.
    COPIES = %i[merge reverse_merge url_for redirect_to].to_set.freeze #: Set[Symbol]

    # The texts that hold a controller test, and the calls that run one.
    TESTED = /ActionController::TestCase|\btype(?::|\s*=>)\s*:controller|infer_spec_type_from_file_location!/ #: Regexp
    VERBS = %i[get post put patch delete head process].to_set.freeze #: Set[Symbol]
    # The calls that give a list.
    LISTS = %i[map flat_map filter_map collect to_a pluck ids select filter reject sort sort_by split keys values uniq compact flatten zip
               take drop chars lines grep partition group_by each_slice shuffle sample reverse + - * & |].to_set.freeze #: Set[Symbol]
    # The calls that give a String on any receiver.
    TEXTS = %i[to_s to_param join parameterize].to_set.freeze #: Set[Symbol]

    # A def of the app with its parameters.
    Method = Data.define(
      :path, #: String
      :node #: Prism::DefNode
    )

    # Each of the keys that a text may give another value than a String, with
    # the place. A write of the parameters counts for all of them, and a
    # controller test for the keys it gives.
    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    # @rbs strings: Set[String] -- the columns that hold a String in each model that has them
    #: (Hash[String, String], Set[String], ?Set[String]) -> Hash[String, String]
    def self.places(texts, keys, strings = Set.new) = new(texts, keys, strings).places

    # Whether a text that no parser reads, such as a template of another
    # language, names the parameters other than to read a key.
    # @rbs text: String
    #: (String) -> bool
    def self.spelled?(text) = text.match?(/@_params\b|action_dispatch\.request|\bparam(?:s|eters)\b(?!\[[^\[\]]+\](?!\s*(?:\|\||&&|<<|[-+*\/])?=(?![=~]))|:|\.permit\b|\.key\?)|path_parameters/)

    # @rbs @texts: Hash[String, String]
    # @rbs @keys: Set[String]
    # @rbs @strings: Set[String]
    # @rbs @made: bool?
    # @rbs @given: Hash[Symbol, Array[Prism::Node]]?
    # @rbs @parents: Hash[Prism::Node, Prism::Node]
    # @rbs @defs: Hash[Symbol, Array[Method]]?
    # @rbs @asked: Set[[Prism::DefNode, Symbol]]

    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    # @rbs strings: Set[String]
    #: (Hash[String, String], Set[String], ?Set[String]) -> void
    def initialize(texts, keys, strings = Set.new)
      @texts = texts
      @keys = keys
      @strings = strings
      parents = {} #: Hash[Prism::Node, Prism::Node]
      @parents = parents.compare_by_identity
      @asked = Set.new #: Set[[Prism::DefNode, Symbol]]
    end

    #: () -> Hash[String, String]
    def places
      place = written
      place ? @keys.to_h { [_1, place] } : tested
    end

    private

    # The first place that may write the parameters.
    #: () -> String?
    def written
      @texts.sort.each do |path, text|
        next unless text.match?(HINT)

        # A template of another language that the facts hold no Ruby of.
        return path if path.end_with?(".haml", ".slim") && RequestWrites.spelled?(text)
        next if path.end_with?(".haml", ".slim")

        found = nodes(text).find { counts?(_1) }
        return "#{path}:#{found.location.start_line}" if found
      end
      nil
    end

    # The keys that a controller test may hand another value.
    #: () -> Hash[String, String]
    def tested
      found = {} #: Hash[String, String]
      return found unless @texts.any? { |path, text| text.match?(TESTED) || path.start_with?("spec/controllers/") }

      @texts.sort.each do |path, text|
        next unless text.match?(/\bparams\b/)

        nodes(text).each do |node|
          next unless node.is_a?(Prism::CallNode) && VERBS.include?(node.name)

          handed_keys(node).each { found[_1] ||= "#{path}:#{node.location.start_line}" }
        end
      end
      found
    end

    # The keys that a call which runs an action gives a value that may be no
    # String. A test of a whole request gives a path in the action's place.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def handed_keys(call)
      action, *rest = call.arguments&.arguments || []
      return [] if action.nil? || action.is_a?(Prism::InterpolatedStringNode) || (action.is_a?(Prism::StringNode) && action.unescaped.start_with?("/", "http"))
      return [] if action.is_a?(Prism::CallNode) && action.name.end_with?("_path", "_url")

      options = rest.last
      return [] unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)

      options.elements.flat_map do |pair|
        next @keys.to_a unless pair.is_a?(Prism::AssocNode)
        next [] unless (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == "params"

        listed(pair.value)
      end
    end

    # @rbs value: Prism::Node
    #: (Prism::Node) -> Array[String]
    def listed(value)
      return @keys.to_a unless value.is_a?(Prism::HashNode)

      value.elements.flat_map do |pair|
        key = pair.key if pair.is_a?(Prism::AssocNode)
        next @keys.to_a unless pair.is_a?(Prism::AssocNode) && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))

        name = key.unescaped
        @keys.include?(name) && (list?(pair.value, []) || (made? && !plain?(pair.value, []))) ? [name] : []
      end
    end

    # Whether a value may be a list, true, or false, as far as the texts say:
    # a name is asked for each value that a text gives it.
    # @rbs value: Prism::Node?
    # @rbs asked: Array[Symbol]
    #: (Prism::Node?, Array[Symbol]) -> bool
    def list?(value, asked)
      case value
      when Prism::ArrayNode, Prism::TrueNode, Prism::FalseNode, Prism::SplatNode then true
      when Prism::ParenthesesNode, Prism::StatementsNode, Prism::BeginNode then list?(last(value), asked)
      when Prism::ImplicitNode then list?(value.value, asked)
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::AndNode, Prism::OrNode, Prism::RescueModifierNode then true
      when Prism::CallNode
        LISTS.include?(value.name) || named_list?(value.name, asked)
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode then named_list?(value.name, asked)
      else false
      end
    end

    # Whether a to_param of the app may give another value than a String.
    #: () -> bool
    def made?
      made = @made
      return made unless made.nil?

      @made = defs.fetch(:to_param) { [] }.any? { |method| !text?(last(method.node.body)) }
    end

    # Whether the value is no object with a to_param of the app.
    # @rbs value: Prism::Node?
    # @rbs asked: Array[Symbol]
    #: (Prism::Node?, Array[Symbol]) -> bool
    def plain?(value, asked)
      # A Hash gives its query.
      return true if text?(value) || value.is_a?(Prism::IntegerNode) || value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::HashNode)

      case value
      when Prism::CallNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
        return true if value.is_a?(Prism::CallNode) && value.receiver && (value.name == :id || @strings.include?(value.name.to_s))
        return false if (value.is_a?(Prism::CallNode) && value.receiver) || asked.include?(value.name)

        found = given.fetch(value.name) { [] }
        found.any? && found.all? { plain?(_1, [*asked, value.name]) }
      else false
      end
    end

    # @rbs name: Symbol
    # @rbs asked: Array[Symbol]
    #: (Symbol, Array[Symbol]) -> bool
    def named_list?(name, asked)
      return false if asked.include?(name)

      given.fetch(name) { [] }.any? { list?(_1, [*asked, name]) }
    end

    # What the texts of the tests give each name: a write, or a `let`.
    #: () -> Hash[Symbol, Array[Prism::Node]]
    def given
      @given ||= begin
        rows = {} #: Hash[Symbol, Array[Prism::Node]]
        @texts.each do |path, text|
          next unless path.start_with?("test/", "spec/")

          nodes(text).each do |node|
            case node
            when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ConstantWriteNode then (rows[node.name] ||= []) << node.value
            when Prism::DefNode then last(node.body)&.then { |value| (rows[node.name] ||= []) << value }
            when Prism::CallNode
              name = node.arguments&.arguments&.first
              block = node.block
              next unless %i[let let! subject].include?(node.name) && name.is_a?(Prism::SymbolNode) && block.is_a?(Prism::BlockNode)

              last(block.body)&.then { |value| (rows[name.unescaped.to_sym] ||= []) << value }
            end
          end
        end
        rows
      end
    end

    # The value that a body ends with.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def last(body)
      case body
      when Prism::StatementsNode then last(body.body.last)
      when Prism::ParenthesesNode then last(body.body)
      when Prism::BeginNode then body.rescue_clause ? body : last(body.statements)
      else body
      end
    end

    # Whether the value is surely a String or nil, which gives no route.
    # @rbs value: Prism::Node?
    #: (Prism::Node?) -> bool
    def text?(value)
      case value
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::NilNode then true
      when Prism::CallNode
        TEXTS.include?(value.name) || ((value.receiver.nil? || value.receiver.is_a?(Prism::SelfNode)) && @strings.include?(value.name.to_s))
      when Prism::SuperNode, Prism::ForwardingSuperNode then true
      else false
      end
    end

    # @rbs text: String
    #: (String) -> Array[Prism::Node]
    def nodes(text) = under(Prism.parse(text).value)

    # @rbs top: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def under(top)
      found = [top] #: Array[Prism::Node]
      found.each do |node|
        node.compact_child_nodes.each do |child|
          @parents[child] = node
          found << child
        end
      end
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def counts?(node)
      case node
      when Prism::CallNode
        return true if node.name.end_with?("=") && NAMES.include?(node.name.to_s)
        return !read?(node) if OBJECTS.include?(node.name) && node.arguments.nil?

        NAMES.include?(node.name.to_s)
      when Prism::CallTargetNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::CallOperatorWriteNode
        NAMES.include?((node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name).to_s)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        node.name == :@_params
      when Prism::DefNode, Prism::AliasMethodNode then node.is_a?(Prism::DefNode) && NAMES.include?(node.name.to_s)
      when Prism::SymbolNode, Prism::StringNode then named?(node, node.unescaped.scrub)
      # Ruby joins literals that stand side by side.
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode
        named?(node, node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub : "\0" }.join)
      else false
      end
    end

    # Whether a symbol or a string may reach the parameters: a name that code
    # sends, a header, or code of its own. The key of a pair names a value
    # that is handed on.
    # @rbs node: Prism::Node
    # @rbs text: String
    #: (Prism::Node, String) -> bool
    def named?(node, text)
      return true if text.match?(HEADER)

      around = @parents[node]
      return !(around.is_a?(Prism::AssocNode) && around.key.equal?(node)) if NAMES.include?(text)
      return false unless text.match?(WORD)

      call = @parents[around] if around.is_a?(Prism::ArgumentsNode)
      return text.match?(SIGNS) unless call.is_a?(Prism::CallNode)

      RUN.include?(call.name) || (text.match?(SIGNS) && !(TITLED.include?(call.name) && call.receiver.nil? && call.block.is_a?(Prism::BlockNode)))
    end

    # Whether the place only reads the parameters that the node gives.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def read?(node)
      around = @parents[node]
      case around
      when Prism::CallNode then around.receiver.equal?(node) ? asks?(around) : false
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        around.receiver.equal?(node) && other_key?(around.arguments)
      when Prism::ArgumentsNode then handed?(around, node)
      when Prism::AssocSplatNode, Prism::DefinedNode, Prism::EmbeddedStatementsNode then true
      when Prism::StatementsNode then dropped?(around, node) || (@parents[around].is_a?(Prism::EmbeddedStatementsNode) && around.body.one?)
      when Prism::IfNode, Prism::UnlessNode then around.predicate.equal?(node)
      when Prism::AndNode then around.left.equal?(node)
      else false
      end
    end

    # A statement with another after it.
    # @rbs body: Prism::StatementsNode
    # @rbs node: Prism::Node
    #: (Prism::StatementsNode, Prism::Node) -> bool
    def dropped?(body, node) = !body.body.last.equal?(node)

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def asks?(call)
      return other_key?(call.arguments) if KEYED.include?(call.name)

      SELVES.include?(call.name) ? read?(call) : READS.include?(call.name)
    end

    # Whether the text gives a key that no typed read asks for.
    # @rbs arguments: Prism::ArgumentsNode?
    #: (Prism::ArgumentsNode?) -> bool
    def other_key?(arguments)
      key = arguments&.arguments&.first
      (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && !@keys.include?(key.unescaped)
    end

    # Whether a call that is handed the parameters only reads them: each def
    # of the app with its name does, by the parameter that takes them.
    # @rbs arguments: Prism::ArgumentsNode
    # @rbs node: Prism::Node
    #: (Prism::ArgumentsNode, Prism::Node) -> bool
    def handed?(arguments, node)
      call = @parents[arguments]
      return false unless call.is_a?(Prism::CallNode) && !call.block.is_a?(Prism::BlockArgumentNode)

      at = arguments.arguments.index { _1.equal?(node) } or return false
      return false if arguments.arguments.take(at).any?(Prism::SplatNode)

      own = defs.fetch(call.name) { [] }
      return COPIES.include?(call.name) if own.empty?
      # A name that a text spells may be given a body that is no def here.
      return false if spelled_name?(call.name)

      # A receiver may be an object of a library, whose method is not here.
      (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && own.all? { kept?(_1.node, at) }
    end

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def spelled_name?(name)
      word = Regexp.escape(name.to_s)
      @texts.each_value.any? { _1.match?(/(?<!:):#{word}(?![\w?!])|["']#{word}["']/) }
    end

    # Whether a def only reads the value of its parameter at the place.
    # @rbs body: Prism::DefNode
    # @rbs at: Integer
    #: (Prism::DefNode, Integer) -> bool
    def kept?(body, at)
      parameters = body.parameters or return false
      taken = (parameters.requireds + parameters.optionals)[at]
      return false unless parameters.posts.empty? && (taken.is_a?(Prism::RequiredParameterNode) || taken.is_a?(Prism::OptionalParameterNode))
      return true unless @asked.add?([body, taken.name])

      inside = under(body)
      inside.none? { super?(_1) || binds?(_1) } && inside.all? do |node|
        next true unless node.is_a?(Prism::LocalVariableReadNode) && node.name == taken.name

        read?(node)
      end
    end

    # A bare super hands every parameter on.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def super?(node) = node.is_a?(Prism::ForwardingSuperNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def binds?(node) = node.is_a?(Prism::CallNode) && %i[binding eval instance_eval class_eval local_variable_get].include?(node.name)

    #: () -> Hash[Symbol, Array[Method]]
    def defs
      @defs ||= @texts.flat_map { |path, text| text.include?("def ") ? nodes(text).filter_map { Method.new(path, _1) if _1.is_a?(Prism::DefNode) } : [] }.group_by { _1.node.name }
    end
  end
end
