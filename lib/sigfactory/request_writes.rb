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
  # Another request or another env gives other parameters with no name of
  # them written, and so does an action, a view, or a route that runs outside
  # the routes the booted app drew. A text that names a way to one counts for
  # every key. So does one that opens the class of the parameters or of the
  # Hash behind them, or gives Action View a template of its own.
  #
  # A controller test hands its action the keys of the path itself, with no
  # router, and Rails keeps a list, true, and nil there as they are. So each
  # value has to be shown to end as one String, and a test that calls a
  # method of the controller by itself counts for every key.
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
    HINT = /param|action_dispatch|\\|["']\s*["']|\benv\b|request|Controller|described_class|\baction\b|dispatch|process|routes|routing|\bdraw\b|HashWithIndifferentAccess|ActionView|inline|eval|initialize|ERB|Erubi/ #: Regexp

    # What gives a controller another request, or a request another env.
    REQUESTS = %w[request= set_request! @_request initialize].to_set.freeze #: Set[String]
    # The calls on an env that change no more than the key they name.
    ENV_READS = %i[[] []= fetch key? has_key? include? dig store delete slice].to_set.freeze #: Set[Symbol]
    ENV_WRITES = %i[replace clear merge! update].to_set.freeze #: Set[Symbol]
    # The constant of Rails that names the header of the path's parameters.
    HEADER_NAME = :PARAMETERS_KEY #: Symbol
    # The calls that draw routes, on the routes of the app or on a set.
    DRAWS = %i[draw append prepend define eval_block].to_set.freeze #: Set[Symbol]
    # The classes whose readers give the value of a key, and what a text may
    # do with one of them and leave the readers as they are.
    HOLDERS = %i[Parameters HashWithIndifferentAccess].to_set.freeze #: Set[Symbol]
    HOLDER_CALLS = %i[new wrap === name action_on_unpermitted_parameters= always_permitted_parameters= permit_all_parameters=].to_set.freeze #: Set[Symbol]
    ASKS = %i[is_a? kind_of? instance_of? === ==].to_set.freeze #: Set[Symbol]
    TEMPLATES = /\A(?:::)?ActionView::(?:Template(?!::Error\z)|\w*Resolver\b)/ #: Regexp
    # The calls that run a text, and the classes that make code of one.
    EVALS = %i[eval instance_eval class_eval module_eval].to_set.freeze #: Set[Symbol]
    ENGINES = /\A(?:::)?(?:ERB|Erubi::Engine|Erubi|ActionView::\S+)\z/ #: Regexp
    # The calls that give a class a method of the name they are handed.
    DEFINERS = %i[define_method define_singleton_method alias_method attr attr_reader attr_accessor attr_writer delegate].to_set.freeze #: Set[Symbol]
    SENDS = %i[send public_send __send__ method public_method].to_set.freeze #: Set[Symbol]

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

    # The calls that run an action in a controller test, and what a test may
    # ask of the controller itself with no reader of the app run.
    VERBS = %i[get post put patch delete head process].to_set.freeze #: Set[Symbol]
    CONTROLLER_READS = %i[view_assigns instance_variable_get response class action_name controller_name controller_path flash headers
                          cache_store perform_caching].to_set.freeze #: Set[Symbol]
    # Where a class of controller tests comes from. With none in the app, a
    # value in the place of an action is a path.
    TESTED = /ActionController::TestCase|module ActionController\b|[=:>]\s*:controller\b|infer_spec_type_from_file_location!/ #: Regexp
    STUBS = %i[allow expect allow_any_instance_of].to_set.freeze #: Set[Symbol]
    # The calls of a test library that take a method's name as the key of what it gives.
    STUBBED = %i[receive receive_messages stubs expects stub].to_set.freeze #: Set[Symbol]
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
    def self.spelled?(text) = text.match?(/@_params\b|action_dispatch\.request|\bparam(?:s|eters)\b(?!\[[^\[\]]+\](?!\)*\s*(?:(?:\|\||&&|<<|[-+*\/])?=(?![=~])|,[^\n]*[^=!<>:]=(?![=~>])))|:|\.permit\b(?!!)|\.key\?)|path_parameters/)

    # @rbs @texts: Hash[String, String]
    # @rbs @keys: Set[String]
    # @rbs @strings: Set[String]
    # @rbs @given: Hash[[String?, Symbol], Array[Prism::Node?]]?
    # @rbs @controller_tests: bool?
    # @rbs @spelled: Hash[Symbol, bool]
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
      @spelled = {} #: Hash[Symbol, bool]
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

        found = nodes(text).find { counts?(_1) || elsewhere?(_1, path) }
        return "#{path}:#{found.location.start_line}" if found
      end
      nil
    end

    # Whether the node names a request, an action, a route, a class, or a
    # template by which a read may find a value that no route gave.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def elsewhere?(node, path)
      case node
      when Prism::CallNode then request?(node, path) || action?(node) || draws?(node, path) || runs_text?(node)
      when Prism::CallTargetNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::CallOperatorWriteNode
        REQUESTS.include?((node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name).to_s) && !constant?(node.receiver)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        node.name == :@_request
      when Prism::SymbolNode, Prism::StringNode then names_request?(node) || (node.unescaped == "inline" && !literal_inline?(node))
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        node.name == HEADER_NAME || (HOLDERS.include?(node.name || :"") && !asks_class?(node)) ||
          (node.slice.match?(TEMPLATES) && !@parents[node].is_a?(Prism::ConstantPathNode))
      # A controller's own reader of its request takes nothing.
      when Prism::DefNode then node.name == :request && node.receiver.nil? && node.parameters.nil?
      when Prism::AliasMethodNode then word(node.new_name) == "request"
      when Prism::ModuleNode then node.constant_path.slice.delete_prefix("::") == "ActionView"
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The key of a pair names a value that is handed on.
    # @rbs node: Prism::SymbolNode | Prism::StringNode
    #: (Prism::SymbolNode | Prism::StringNode) -> bool
    def names_request?(node)
      around = @parents[node]
      return false if around.is_a?(Prism::AssocNode) && around.key.equal?(node) && !stubbed?(around)
      return true if REQUESTS.include?(node.unescaped)
      return reads_request?(node) if node.unescaped == "request"
      return false unless node.unescaped == "env"

      around.is_a?(Prism::BlockArgumentNode) || (around.is_a?(Prism::ArgumentsNode) && @parents[around].then { _1.is_a?(Prism::CallNode) && SENDS.include?(_1.name) })
    end

    # Whether the name gives a class another reader of the request, or a
    # controller another request while a test runs.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def reads_request?(node)
      around = @parents[node]
      call = @parents[around] if around.is_a?(Prism::ArgumentsNode)
      return DEFINERS.include?(call.name) if call.is_a?(Prism::CallNode) && !STUBBED.include?(call.name)
      return false unless stubbed?(around)

      top = around #: Prism::Node?
      top = @parents[top] until top.nil? || @parents[top].is_a?(Prism::StatementsNode)
      !top.nil? && top.slice.match?(/controller/i)
    end

    # Whether a call gives a controller another request, or hands on or
    # changes the whole env of one.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def request?(call, path)
      # A constant holds no controller: `Current.request = request`.
      return !constant?(call.receiver) if REQUESTS.include?(call.name.to_s)

      receiver = call.receiver
      if call.name == :env && receiver && call.arguments.nil? && !fixed?(receiver, path)
        around = @parents[call]
        return !(around.is_a?(Prism::CallNode) && around.receiver.equal?(call) && ENV_READS.include?(around.name) && literal?(around.arguments&.arguments&.first))
      end
      receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == :env && ENV_WRITES.include?(call.name) &&
        !(call.arguments&.arguments || []).all? { |given| hash_elements(given)&.all? { |pair| pair.is_a?(Prism::AssocNode) && literal?(pair.key) } }
    end

    # Whether a value is a class or a module: a constant, or a variable that
    # holds nothing but one.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def fixed?(node, path)
      return true if constant?(node)
      return false unless node.is_a?(Prism::InstanceVariableReadNode) || node.is_a?(Prism::LocalVariableReadNode)

      found = held(node.name, path)
      found.any? && found.all? { constant?(_1) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def literal?(node) = !word(node).nil?

    # What a String or a Symbol spells.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def word(node) = node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode) ? node.unescaped : nil

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]?
    def hash_elements(node) = node.is_a?(Prism::HashNode) || node.is_a?(Prism::KeywordHashNode) ? node.elements : nil

    # Whether a call runs an action, or makes a controller, with no route.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def action?(call)
      given = call.arguments&.arguments || []
      receiver = call.receiver
      case call.name
      # turbo_stream.action(:replace, ...) writes a tag.
      when :action then !receiver.nil? && given.any? && !(receiver.is_a?(Prism::CallNode) && receiver.name == :turbo_stream)
      when :dispatch then given.size >= 3 || given.any?(Prism::SplatNode)
      when :process then !receiver.nil? && !receiver.is_a?(Prism::SelfNode) && !constant?(receiver) && given.any?
      when :process_action then !receiver.nil?
      when :new, :allocate
        around = @parents[call]
        constant?(receiver) && receiver&.slice.to_s.end_with?("Controller") &&
          !(around.is_a?(Prism::CallNode) && around.receiver.equal?(call) && CONTROLLER_READS.include?(around.name))
      else false
      end
    end

    # Whether a call draws routes that the booted app did not: anywhere but
    # in the files of config/ as they load.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def draws?(call, path)
      return true if call.name == :with_routing
      return false unless DRAWS.include?(call.name) && call.block

      receiver = call.receiver
      return false unless call.name == :draw || (receiver.is_a?(Prism::CallNode) && receiver.name.end_with?("routes", "route_set"))
      return true unless path.start_with?("config/")

      around = @parents[call]
      around = @parents[around] until around.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::LambdaNode)
      !around.nil?
    end

    # Whether a call runs a text that no text of the app shows.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def runs_text?(call)
      first = call.arguments&.arguments&.first or return false
      return false if first.is_a?(Prism::StringNode) || first.is_a?(Prism::InterpolatedStringNode)

      EVALS.include?(call.name) || (call.name == :new && call.receiver&.slice.to_s.match?(ENGINES))
    end

    # Whether `inline` stands where it renders no template, or one whose
    # text is written there, which counts as any string does.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def literal_inline?(node)
      pair = @parents[node]
      # expect(header).to include("inline")
      return @parents[pair].then { _1.is_a?(Prism::CallNode) && _1.receiver.nil? && _1.name == :include } if pair.is_a?(Prism::ArgumentsNode)
      return false unless pair.is_a?(Prism::AssocNode)
      return pair.key.slice.match?(/\A:?["']?disposition["']?:?\z/) if pair.value.equal?(node)

      [Prism::StringNode, Prism::InterpolatedStringNode, Prism::TrueNode, Prism::FalseNode].any? { pair.value.is_a?(_1) }
    end

    # Whether a text only asks for the class, or makes an object of it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def asks_class?(node)
      around = @parents[node]
      case around
      when Prism::ConstantPathNode, Prism::WhenNode, Prism::RescueNode, Prism::InNode, Prism::AlternationPatternNode then true
      when Prism::ClassNode then around.superclass.equal?(node)
      when Prism::CallNode then HOLDER_CALLS.include?(around.name)
      when Prism::ArgumentsNode then @parents[around].then { _1.is_a?(Prism::CallNode) && ASKS.include?(_1.name) }
      # The classes that YAML may load.
      when Prism::ArrayNode then permitted?(@parents[around])
      else false
      end
    end

    # @rbs around: Prism::Node?
    #: (Prism::Node?) -> bool
    def permitted?(around)
      return around.key.slice == "permitted_classes:" if around.is_a?(Prism::AssocNode)

      call = around && @parents[around]
      around.is_a?(Prism::ArgumentsNode) && call.is_a?(Prism::CallNode) && call.name.end_with?("permitted_classes=")
    end

    # The keys that a controller test may hand another value.
    #: () -> Hash[String, String]
    def tested
      found = {} #: Hash[String, String]
      @texts.sort.each do |path, text|
        next if path.start_with?("app/", "config/") || !text.match?(/\b(?:#{VERBS.to_a.join("|")}|controller|described_class|subject|\w*send)\b/)

        nodes(text).each do |node|
          keys = if node.is_a?(Prism::CallNode) then asks_controller?(node, path) ? @keys.to_a : handed_keys(node, path)
                 elsif node.is_a?(Prism::InstanceVariableReadNode) && node.name == :@controller && !received?(node) then @keys.to_a
                 else next
                 end
          keys.each { found[_1] ||= "#{path}:#{node.location.start_line}" }
        end
      end
      found
    end

    # Whether the node is the receiver of a call, or what a test stubs.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def received?(node)
      around = @parents[node]
      return around.receiver.equal?(node) if around.is_a?(Prism::CallNode)

      around.is_a?(Prism::ArgumentsNode) && @parents[around].then { _1.is_a?(Prism::CallNode) && STUBS.include?(_1.name) }
    end

    # Whether a test calls the controller itself, or makes one: a reader
    # that it runs has the parameters of no route.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def asks_controller?(call, path)
      receiver = call.receiver
      return false if receiver.nil? || CONTROLLER_READS.include?(call.name)
      return receiver.name == :@controller if receiver.is_a?(Prism::InstanceVariableReadNode)
      return false unless receiver.is_a?(Prism::CallNode) && receiver.receiver.nil? && receiver.arguments.nil?
      return true if receiver.name == :controller

      path.include?("controller") && (receiver.name == :subject || (receiver.name == :described_class && %i[new allocate].include?(call.name)))
    end

    # The keys that a call which runs an action gives a value that may be no
    # String. A test of a whole request gives a path in the action's place.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[String]
    def handed_keys(call, path)
      given = call.arguments&.arguments || []
      if SENDS.include?(call.name)
        name = given.first
        return [] if name.nil? || word(name)&.then { !VERBS.include?(_1.to_sym) }
        # The method object of a verb takes its arguments elsewhere.
        return literal?(name) ? @keys.to_a : [] if call.name.end_with?("method")

        given = given.drop(1)
      elsif !VERBS.include?(call.name) || !(call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode) || given.first.is_a?(Prism::SymbolNode))
        return []
      end
      action, *rest = given
      return [] if action.nil? || path?(action) || !(action.is_a?(Prism::SymbolNode) || controller_tests?)
      return @keys.to_a if given.any?(Prism::SplatNode) || given.any?(Prism::ForwardingArgumentsNode)
      return [] if rest.empty?

      options = hash_elements(rest.last) or return @keys.to_a
      options.flat_map do |pair|
        next @keys.to_a unless pair.is_a?(Prism::AssocNode) && literal?(pair.key)
        next [] unless word(pair.key) == "params"

        listed(pair.value, path)
      end
    end

    #: () -> bool
    def controller_tests?
      found = @controller_tests
      return found unless found.nil?

      @controller_tests = @texts.any? { |path, text| !path.start_with?("app/", "config/") && (path.start_with?("spec/controllers/") || text.match?(TESTED)) }
    end

    # Whether what a test asks for is the path of a request.
    # @rbs action: Prism::Node
    #: (Prism::Node) -> bool
    def path?(action)
      case action
      when Prism::InterpolatedStringNode then true
      when Prism::StringNode then action.unescaped.start_with?("/", "http")
      when Prism::CallNode then action.name.end_with?("_path", "_url")
      else false
      end
    end

    # @rbs value: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Array[String]
    def listed(value, path)
      return @keys.to_a unless value.is_a?(Prism::HashNode)

      value.elements.flat_map do |pair|
        key = pair.key if pair.is_a?(Prism::AssocNode)
        next @keys.to_a unless pair.is_a?(Prism::AssocNode) && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))

        name = key.unescaped
        @keys.include?(name) && !one?(pair.value, path, []) ? [name] : []
      end
    end

    # Whether a value surely ends as one String when Rails calls to_param on
    # it: a literal, an id, a column that holds a String, a call that gives
    # a String, or a name whose every value in the texts is one of these.
    # @rbs value: Prism::Node?
    # @rbs path: String
    # @rbs asked: Array[Symbol]
    #: (Prism::Node?, String, Array[Symbol]) -> bool
    def one?(value, path, asked)
      case value
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode then true
      when Prism::ParenthesesNode, Prism::StatementsNode then one?(last(value), path, asked)
      when Prism::ImplicitNode then one?(value.value, path, asked)
      when Prism::CallNode
        return named_one?(value.name, path, asked) if value.receiver.nil? && value.arguments.nil?
        return false if value.receiver.nil? || value.safe_navigation?

        own = defs.fetch(value.name) { [] }
        own.empty? ? value.name == :id || TEXTS.include?(value.name) || @strings.include?(value.name.to_s) : own.all? { text?(last(_1.node.body)) && !returns?(_1.node) }
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode then named_one?(value.name, path, asked)
      else false
      end
    end

    # @rbs name: Symbol
    # @rbs path: String
    # @rbs asked: Array[Symbol]
    #: (Symbol, String, Array[Symbol]) -> bool
    def named_one?(name, path, asked)
      return false if asked.include?(name)

      found = held(name, path)
      found.any? && found.all? { one?(_1, path, [*asked, name]) }
    end

    # Every value that the texts outside app/ give a name, nil for one that
    # the text does not show: a local or a parameter of the same file, a
    # variable, a def, or a `let` of any.
    # @rbs name: Symbol
    # @rbs path: String
    #: (Symbol, String) -> Array[Prism::Node?]
    def held(name, path) = given.fetch([nil, name]) { [] } + given.fetch([path, name]) { [] }

    #: () -> Hash[[String?, Symbol], Array[Prism::Node?]]
    def given
      @given ||= begin
        rows = Hash.new { |all, key| all[key] = [] } #: Hash[[String?, Symbol], Array[Prism::Node?]]
        @texts.each do |path, text|
          next if path.start_with?("app/", "config/")

          nodes(text).each { |node| gives(node, path).each { |key, value| rows[key] << value } }
        end
        rows
      end
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Array[[[String?, Symbol], Prism::Node?]]
    def gives(node, path)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode then [[[path, node.name], node.value]]
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::ConstantWriteNode then [[[nil, node.name], node.value]]
      when Prism::LocalVariableTargetNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
        [[[path, node.name], nil]]
      when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        node.name ? [[[path, node.name], nil]] : []
      when Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
           Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
        [[[nil, node.name], nil]]
      when Prism::DefNode then [[[nil, node.name], returns?(node) ? nil : last(node.body)]]
      when Prism::CallNode
        name = word(node.arguments&.arguments&.first)
        block = node.block
        return [] unless %i[let let! subject].include?(node.name) && name && block.is_a?(Prism::BlockNode)

        [[[nil, name.to_sym], last(block.body)]]
      else []
      end
    end

    # @rbs body: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def returns?(body) = under(body).any?(Prism::ReturnNode)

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
      return !(around.is_a?(Prism::AssocNode) && around.key.equal?(node)) || stubbed?(around) if NAMES.include?(text)
      return false unless text.match?(WORD)

      call = @parents[around] if around.is_a?(Prism::ArgumentsNode)
      return text.match?(SIGNS) unless call.is_a?(Prism::CallNode)

      RUN.include?(call.name) || (text.match?(SIGNS) && !(TITLED.include?(call.name) && call.receiver.nil? && call.block.is_a?(Prism::BlockNode)))
    end

    # Whether a pair is one of a stub: `controller.stubs(params: { id: 1 })`.
    # @rbs pair: Prism::Node?
    #: (Prism::Node?) -> bool
    def stubbed?(pair)
      call = pair #: Prism::Node?
      call = @parents[call] while call && [Prism::AssocNode, Prism::KeywordHashNode, Prism::HashNode, Prism::ArgumentsNode].any? { call.is_a?(_1) }
      call.is_a?(Prism::CallNode) && STUBBED.include?(call.name)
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
      @spelled.fetch(name) do
        @spelled[name] = @texts.each_value.any? do |text|
          text.include?(name.to_s) && nodes(text).any? do |node|
            around = @parents[node]
            word(node) == name.to_s && !(around.is_a?(Prism::AssocNode) && around.key.equal?(node))
          end
        end
      end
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
