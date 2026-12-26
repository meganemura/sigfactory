# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "bodies"
require_relative "trees"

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
  # method of the controller by itself counts for every key. A name stands
  # for the values that the texts give it only where no reader, Struct, or
  # module of the app may answer it in that test.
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
    HINT = /param|action_dispatch|\\|["']\s*["']|\benv\b|request|Controller|described_class|\baction\b|dispatch|process|rout|Rout|\bdraw\b|HashWithIndifferentAccess|ActionView|inline|eval|initialize|ERB|Erubi/ #: Regexp

    # What gives a controller another request, or a request another env.
    REQUESTS = %w[request= set_request! @_request initialize].to_set.freeze #: Set[String]
    # The calls on an env that change no more than the key they name.
    ENV_READS = %i[[] []= fetch key? has_key? include? dig store delete slice].to_set.freeze #: Set[Symbol]
    ENV_WRITES = %i[replace clear merge! update].to_set.freeze #: Set[Symbol]
    # The constant of Rails that names the header of the path's parameters.
    HEADER_NAME = :PARAMETERS_KEY #: Symbol
    # The calls that draw routes, on the routes of the app or on a set.
    # What a text may ask of the routes and leave them as they are. The draws
    # are asked for themselves.
    ROUTE_READS = %i[url_helpers recognize_path named_routes routes default_url_options default_url_options= mounted_helpers url_for path_for generate empty? call
                     draw append prepend].to_set.freeze #: Set[Symbol]
    # `Rails.application.routes.routes` is the list of what was drawn.
    ROUTE_LOOPS = %i[each map flat_map filter_map select filter reject find detect any? all? none? to_a size count first group_by].to_set.freeze #: Set[Symbol]
    # The classes of Rails that a controller with no parent of the app has.
    FRAMEWORK = %w[ActionController::Base ::ActionController::Base ActionController::API ::ActionController::API].to_set.freeze #: Set[String]
    # The calls by which a compiled template writes the text of its page.
    WRITES_TEXT = %i[safe_append= safe_concat].to_set.freeze #: Set[Symbol]
    RELOADS = %i[execute execute_if_updated reload! updated?].to_set.freeze #: Set[Symbol]
    DRAWS = %i[draw append prepend define eval_block].to_set.freeze #: Set[Symbol]
    # The classes whose readers give the value of a key, and what a text may
    # do with one of them and leave the readers as they are.
    # The methods that run an action, by the names that a send, a method
    # object, or a list of names takes.
    ACTIONS = %w[action dispatch process process_action].to_set.freeze #: Set[String]
    # The calls that take such a word for a column, a key, or a title, and
    # run no method of that name.
    WORD_READS = %i[[] []= fetch dig key? == != === eql? include? enum validates validates_presence_of pluck pick select where order reorder group
                    find_by find_by! exists? column string text integer references index add_column change_column remove_column rename_column add_index remove_index
                    change_column_null change_column_default permit expect require only except slice slice! without
                    test it specify describe context scenario feature t translate have_attributes get_header].to_set.freeze #: Set[Symbol]
    # The calls that hand a block one value, which `&:name` asks for the name
    # with no argument, and an action needs one. `select` and `any?` of a
    # Hash hand it the key and the value.
    ONE = %i[map flat_map filter_map each count tap then].to_set.freeze #: Set[Symbol]
    HOLDERS = %i[Parameters HashWithIndifferentAccess].to_set.freeze #: Set[Symbol]
    HOLDER_CALLS = %i[new wrap === name action_on_unpermitted_parameters= always_permitted_parameters= permit_all_parameters=].to_set.freeze #: Set[Symbol]
    ASKS = %i[is_a? kind_of? instance_of? === ==].to_set.freeze #: Set[Symbol]
    # What draws routes on a set that it is handed, or holds one.
    ROUTERS = /(?:\A|::)(?:Routing::(?:Mapper|RouteSet)|RouteSet)\z/ #: Regexp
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
    # The calls that give a String on any receiver. `true.to_param` is true.
    TEXTS = %i[to_s join parameterize].to_set.freeze #: Set[Symbol]
    # The calls that make an object which answers each key they are handed.
    BUILDERS = %i[new double spy instance_double class_double object_double instance_spy stub stubs stub_everything mock receive_messages stub_const
                  with].to_set.freeze #: Set[Symbol]
    LETS = %i[let let! subject].to_set.freeze #: Set[Symbol]

    # A value that the texts give a name: where it is written, the class body
    # or the block around it as a range of its file, and the value, nil for
    # one that the text does not show.
    Given = Data.define(
      :path, #: String
      :scope, #: Range[Integer]?
      :value #: Prism::Node?
    )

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
    # @rbs strings: Hash[String, Set[String]] -- the columns that hold a String in each model that has them, with those models
    # @rbs makers: Hash[[String, String], String] -- the calls of a test that give a record, as `create(:message)` does, by their name and what they ask for, with its model
    # @rbs listed: bool -- whether the id of a model is a list of columns
    #: (Hash[String, String], Set[String], ?Hash[String, Set[String]], ?makers: Hash[[String, String], String], ?listed: bool) -> Hash[String, String]
    def self.places(texts, keys, strings = {}, makers: {}, listed: false) = new(texts, keys, strings, makers:, listed:).places

    # The key that stands for every key, in what a library may write.
    ANY = "*" #: String
    # A key that no text reads.
    NONE = "\0" #: String

    # The keys that a text may write another value under, each with the place.
    # The block, which asks for the places, gets one for all of its keys at
    # once, so it is asked about ever fewer, unless it closes a key that none
    # reads.
    # @rbs keys: Set[String]
    # @rbs &places: (Set[String]) -> Hash[String, String]
    #: (Set[String]) { (Set[String]) -> Hash[String, String] } -> Hash[String, String]
    def self.closed(keys, &places)
      found = places.call(keys)
      return found if keys.size < 2 || found.size < keys.size
      return found unless places.call(Set[NONE]).empty?

      left = [keys] #: Array[Set[String]]
      closed = {} #: Hash[String, String]
      while (some = left.pop)
        found = places.call(some)
        if some.size == 1 || found.size < some.size
          closed.merge!(found)
        else
          left.concat(some.each_slice((some.size + 1) / 2).map(&:to_set))
        end
      end
      closed
    end

    # The methods of libraries that hand the parameters on, each read by hand
    # with what it hands them to, by the digest of the body. Another body
    # counts as any place does.
    REVIEWED = {
      # Its filter fills a new hash (Sentry::DataCollection::KeyValueCollection#filter), in 7.0.0 and in 7.3.0, whose bodies differ in `rescue nil` alone.
      "Sentry::Rails::ControllerTransaction#sentry_around_action@0" => %w[56ecffb9dcaeb6aa37cd1adf3f9a41367eded4e3cd73beb4ca762a0dd547f0ad c583991ecfa7c3d232598f105083262b44bc5d87c14365a13da2474b5854dadb]
    }.freeze #: Hash[String, Array[String]]

    # Each key that a file of a library may write, with the place, or ANY
    # alone where it may write one that it does not spell. The block gives the
    # files of that library that may define a class of the name. A class that
    # the file makes from the parameters, and that only reads them, stands as
    # ANY with its name after it: a text of the app that names it may open it.
    # Only a place that names the parameters is asked about. A library that
    # hands on the whole env, as one that reports errors does, or that runs an
    # action by its name is the premise that the values of a library rest on
    # (docs/open-questions/requests-that-a-gem-hands-on.md).
    # @rbs text: String
    # @rbs path: String
    # @rbs &library: (String) -> Array[String]
    #: (String, String) ?{ (String) -> Array[String] } -> Hash[String, String]
    def self.every(text, path, &library)
      REVIEWED.each do |key, digests|
        next unless text.include?(key[/[#.](\w+)/, 1].to_s)

        read = Bodies.of(text).find { |each| each.key == key && digests.include?(each.digest) } or next
        # Every line stays where it was.
        text = text.lines.each_with_index.map { |line, at| (read.first..read.last).cover?(at + 1) ? "\n" : line }.join
      end
      one = new({ path => text }, Set[NONE], library:)
      place = one.written
      return { ANY => place } if place

      words = Set.new #: Set[String]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        words << node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
      end
      found = closed(words) { |some| new({ path => text }, some, library:).written.then { |at| at ? some.to_h { [_1, at] } : {} } }
      one.makes.to_h { ["#{ANY}#{_1}", path] }.merge(found)
    end

    # What the files of the libraries may write in an app with these texts.
    # @rbs found: Hash[String, String]
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String], Hash[String, String]) -> Hash[String, String]
    def self.beside(found, texts)
      made, keys = found.partition { |key, _| key.start_with?(ANY) && key != ANY }.map(&:to_h) #: [Hash[String, String], Hash[String, String]]
      made.each { |key, place| keys[ANY] ||= place if texts.each_value.any? { _1.include?(key.delete_prefix(ANY)) } }
      keys
    end

    # Whether a text that no parser reads, such as a template of another
    # language, names the parameters other than to read a key.
    # @rbs text: String
    #: (String) -> bool
    def self.spelled?(text) = text.match?(/@_params\b|action_dispatch\.request|\bparam(?:s|eters)\b(?!\[[^\[\]]+\](?!\)*\s*(?:(?:\|\||&&|<<|[-+*\/])?=(?![=~])|,[^\n]*[^=!<>:]=(?![=~>])))|:|\.permit\b(?!!)|\.key\?)|path_parameters/)

    # @rbs @texts: Hash[String, String]
    # @rbs @keys: Set[String]
    # @rbs @strings: Hash[String, Set[String]]
    # @rbs @remade: Hash[Symbol, bool]
    # @rbs @makers: Hash[[String, String], String]
    # @rbs @listed: bool
    # @rbs @given: Hash[[String?, Symbol], Array[Given]]?
    # @rbs @members: Hash[Symbol, bool]
    # @rbs @opaque: bool?
    # @rbs @classes: Set[String]?
    # @rbs @controller_tests: bool?
    # @rbs @spelled: Hash[Symbol, bool]
    # @rbs @parents: Hash[Prism::Node, Prism::Node]
    # @rbs @defs: Hash[Symbol, Array[Method]]?
    # @rbs @asked: Set[[Prism::DefNode, Symbol]]
    # @rbs @library: ^(String) -> Array[String] | nil
    # @rbs @makes: Set[String]

    # The classes of the library that take the parameters and only read them.
    attr_reader :makes #: Set[String]

    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    # @rbs strings: Hash[String, Set[String]]
    # @rbs makers: Hash[[String, String], String]
    # @rbs listed: bool
    # @rbs library: ^(String) -> Array[String] | nil
    #: (Hash[String, String], Set[String], ?Hash[String, Set[String]], ?makers: Hash[[String, String], String], ?listed: bool, ?library: (^(String) -> Array[String])?) -> void
    def initialize(texts, keys, strings = {}, makers: {}, listed: false, library: nil)
      @library = library
      @makes = Set.new #: Set[String]
      @texts = texts
      @keys = keys
      @strings = strings
      @makers = makers
      @listed = listed
      @members = {} #: Hash[Symbol, bool]
      @remade = {} #: Hash[Symbol, bool]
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

    # The first place that may write the parameters.
    #: () -> String?
    def written
      @texts.sort.each do |path, text|
        next unless text.match?(HINT)

        # A template of another language that the facts hold no Ruby of.
        return path if path.end_with?(".haml", ".slim") && RequestWrites.spelled?(text)
        next if path.end_with?(".haml", ".slim")

        found = nodes(text).find { counts?(_1) || (@library.nil? && elsewhere?(_1, path)) }
        return "#{path}:#{found.location.start_line}" if found
      end
      nil
    end

    private

    # Whether the node names a request, an action, a route, a class, or a
    # template by which a read may find a value that no route gave.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def elsewhere?(node, path)
      case node
      when Prism::CallNode then request?(node, path) || action?(node) || draws?(node, path) || routes?(node) || runs_text?(node)
      when Prism::CallTargetNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::CallOperatorWriteNode
        REQUESTS.include?((node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name).to_s) && !constant?(node.receiver)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        node.name == :@_request || (node.name == :@env && of_request?(node))
      when Prism::SymbolNode, Prism::StringNode then names_request?(node) || names_action?(node) || (node.unescaped == "inline" && !literal_inline?(node))
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        node.name == HEADER_NAME || (HOLDERS.include?(node.name || :"") && !asks_class?(node)) || node.slice.match?(ROUTERS) ||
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
      return true if REQUESTS.include?(node.unescaped) || node.unescaped == "@env"
      return reads_request?(node) if node.unescaped == "request"
      return false unless node.unescaped == "env"

      around.is_a?(Prism::BlockArgumentNode) || (around.is_a?(Prism::ArgumentsNode) && @parents[around].then { _1.is_a?(Prism::CallNode) && SENDS.include?(_1.name) })
    end

    # Whether the variable may be the env of a request: it stands in a module,
    # which a request may hold, or in a class that is one by its name or by
    # the class above it. A middleware keeps an env of its own.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def of_request?(node)
      around = @parents[node]
      around = @parents[around] until around.nil? || around.is_a?(Prism::ClassNode) || around.is_a?(Prism::ModuleNode) || around.is_a?(Prism::BlockNode)
      return !around.nil? unless around.is_a?(Prism::ClassNode)

      [around.constant_path, around.superclass].compact.any? { _1.slice.include?("Request") }
    end

    # Whether the word may be the name of a method that runs an action, in a
    # send, a method object, or a list of names.
    # @rbs node: Prism::SymbolNode | Prism::StringNode
    #: (Prism::SymbolNode | Prism::StringNode) -> bool
    def names_action?(node)
      return false unless ACTIONS.include?(node.unescaped)

      top, around = outermost(node)
      case around
      when Prism::BlockArgumentNode then !@parents[around].then { _1.is_a?(Prism::CallNode) && ONE.include?(_1.name) }
      when Prism::ArgumentsNode then !word_read?(@parents[around])
      when Prism::AssocNode then around.value.equal?(top)
      when Prism::WhenNode, Prism::InNode, Prism::AlternationPatternNode, Prism::EmbeddedStatementsNode then false
      when Prism::CallNode then !WORD_READS.include?(around.name)
      else true
      end
    end

    # A word with the lists around it, and what holds them.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> [Prism::Node, Prism::Node?]
    def outermost(node)
      around = @parents[node]
      until around.nil? || [Prism::ArrayNode, Prism::SplatNode, Prism::ParenthesesNode].none? { around.instance_of?(_1) }
        node = around
        around = @parents[node]
      end
      [node, around]
    end

    # Whether a call only reads the word, as a setting of Rails does.
    # @rbs call: Prism::Node?
    #: (Prism::Node?) -> bool
    def word_read?(call)
      return false unless call.is_a?(Prism::CallNode)

      WORD_READS.include?(call.name) || (call.name.end_with?("=") && call.receiver&.slice.to_s.match?(/\Aconfig\b|\bapplication\.config\b/))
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
      found.any? && found.all? { constant?(_1.value) }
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
        constant?(receiver) && receiver&.slice.to_s.end_with?("Controller") && !apart?(receiver) &&
          !(around.is_a?(Prism::CallNode) && around.receiver.equal?(call) && CONTROLLER_READS.include?(around.name))
      else false
      end
    end

    # Whether a controller is a script's own: the file defines it below
    # Rails's class with nothing mixed in, no text of app/, config/, or lib/
    # holds it, no other text names it, and the file mixes nothing in later. It runs no method of a controller
    # that has a route, so it finds no parameters for one.
    # @rbs constant: Prism::Node?
    #: (Prism::Node?) -> bool
    def apart?(constant)
      return false unless constant.is_a?(Prism::ConstantReadNode)

      naming = @texts.select { |_, text| text.include?(constant.name.to_s) }
      path, text = naming.first
      return false unless naming.one? && path && text && !path.start_with?("app/", "config/", "lib/")
      return false if text.match?(/\b(?:include|extend|prepend|helper)\b|_eval\b|_exec\b/)

      found = nodes(text).filter_map { _1 if _1.is_a?(Prism::ClassNode) } #: Array[Prism::ClassNode]
      found = found.select { _1.constant_path.slice.end_with?(constant.name.to_s) }
      found.any? && found.all? do |node|
        node.constant_path.is_a?(Prism::ConstantReadNode) && FRAMEWORK.include?(node.superclass&.slice.to_s) && node.body.nil?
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

    # Whether the routes are handed on, or asked for what may change them:
    # `set = Rails.application.routes` is drawn on under another name.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def routes?(call)
      around = @parents[call]
      read = around.is_a?(Prism::CallNode) && around.receiver.equal?(call) ? around.name : nil
      return read.nil? || !RELOADS.include?(read) if call.name == :routes_reloader
      return false unless %i[routes route_set].include?(call.name) && call.arguments.nil? && call.block.nil?
      # The app answers what no route does: `config.exceptions_app = routes`.
      return false if around.is_a?(Prism::ArgumentsNode) && @parents[around].then { _1.is_a?(Prism::CallNode) && _1.name == :exceptions_app= }

      listed = call.receiver.is_a?(Prism::CallNode) && call.receiver.name == :routes
      read.nil? || !(ROUTE_READS.include?(read) || (listed && ROUTE_LOOPS.include?(read))) || (DRAWS.include?(read) && around.is_a?(Prism::CallNode) && around.block.nil?)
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
          keys = if node.is_a?(Prism::CallNode) then asks_controller?(node, path) || hands_controller?(node) ? @keys.to_a : handed_keys(node, path)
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

    # Whether a test hands the controller on under another name.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def hands_controller?(call) = call.name == :controller && call.receiver.nil? && call.arguments.nil? && call.block.nil? && !received?(call)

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
      # `"#{:show}"` is an action.
      when Prism::InterpolatedStringNode then action.parts.first.then { !_1.nil? && path?(_1) }
      when Prism::EmbeddedStatementsNode then last(action.statements).then { !_1.nil? && path?(_1) }
      when Prism::StringNode then action.unescaped.start_with?("/", "http")
      when Prism::CallNode
        # A name that a text gives a body of its own may give an action.
        action.name.end_with?("_path", "_url") && (action.receiver.nil? || action.receiver&.slice.to_s.match?(/\A(?:self|main_app)\z|\burl_helpers\z/)) &&
          defs.fetch(action.name) { [] }.empty? && held(action.name, "").empty? && !spelled_name?(action.name)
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
        return called_one?(value, path, asked) if value.receiver.nil? && value.arguments.nil?
        return false if value.receiver.nil? || value.safe_navigation? || member?(value.name)

        own = defs.fetch(value.name) { [] }
        return own.all? { text?(last(_1.node.body)) && !returns?(_1.node) } if own.any?
        return one?(value.receiver, path, asked) if value.name == :to_param

        TEXTS.include?(value.name) || (!opaque? && ((value.name == :id && !@listed) || column?(value, path)))
      when Prism::LocalVariableReadNode then named_one?(value.name, path, asked)
      when Prism::InstanceVariableReadNode
        reader = value.name.to_s.delete_prefix("@").to_sym
        !spelled_name?(value.name) && !member?(reader) && named_one?(value.name, path, asked)
      # Another file's constant of the name may be another one.
      when Prism::ConstantReadNode then held(value.name, path).any? { _1.path == path } && !member?(value.name) && named_one?(value.name, path, asked)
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
      found.any? && found.all? { one?(_1.value, _1.path, [*asked, name]) }
    end

    # Whether a call reads a column that holds a String, of what is surely a
    # record. Another object may answer the name with a list, as a mail does
    # `to`.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def column?(call, path)
      models = @strings[call.name.to_s]
      return false if models.nil? || !call.arguments.nil? || !call.block.nil? || computes_name?(call.name.to_s)

      model = record(call.receiver, path, [])
      !model.nil? && models.include?(model)
    end

    # The model of the record that a value surely is: what a call of a test
    # makes or finds by a name it spells, or a name whose every value in the
    # texts is a record of that model.
    # @rbs value: Prism::Node?
    # @rbs path: String
    # @rbs asked: Array[Symbol]
    #: (Prism::Node?, String, Array[Symbol]) -> String?
    def record(value, path, asked)
      case value
      when Prism::ParenthesesNode, Prism::StatementsNode then record(last(value), path, asked)
      when Prism::LocalVariableReadNode then named_record(value.name, path, asked)
      when Prism::InstanceVariableReadNode
        reader = value.name.to_s.delete_prefix("@").to_sym
        named_record(value.name, path, asked) unless spelled_name?(value.name) || member?(reader)
      when Prism::CallNode
        return unless value.receiver.nil? && value.block.nil?

        given = value.arguments&.arguments
        return (named_record(value.name, path, asked) if answers?(value, path)) if given.nil?

        model = @makers[[value.name.to_s, word(given.first).to_s]]
        model if model && given.drop(1).all? { literal?(_1) || hash_elements(_1) } && !remade?(value.name)
      end
    end

    # @rbs name: Symbol
    # @rbs path: String
    # @rbs asked: Array[Symbol]
    #: (Symbol, String, Array[Symbol]) -> String?
    def named_record(name, path, asked)
      return if asked.include?(name)

      models = held(name, path).map { record(_1.value, _1.path, [*asked, name]) }.uniq
      models.first if models.size == 1
    end

    # Whether the texts may give a test another method in place of the
    # library's that makes or finds a record. An action of a controller has
    # such a name too, and no test runs it on itself.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def remade?(name)
      @remade.fetch(name) do
        @remade[name] = given.key?([nil, :let]) || given.key?([nil, name]) || defs.fetch(name, []).any? { !_1.path.start_with?("app/controllers/") || mixed_in?(_1.node) } || computes_name?(name.to_s) || defined_by_name?(name.to_s)
      end
    end

    # Whether a definer or an alias of the texts spells the name.
    # @rbs name: String
    #: (String) -> bool
    def defined_by_name?(name)
      @texts.any? do |path, text|
        text.match?(/\b(?:define_\w*method|attr\w*|alias\w*|delegate)\b/) && !path.end_with?(".haml", ".slim") && nodes(text).any? do |node|
          case node
          when Prism::AliasMethodNode then word(node.new_name) == name
          when Prism::CallNode then DEFINERS.include?(node.name) && (node.arguments&.arguments || []).any? { word(_1) == name }
          else false
          end
        end
      end
    end

    # Whether a call with no receiver gives one String: a def or a `let` of
    # the class body or the block around it answers it, and so may each other
    # of the name, but no method that a module of the app, a reader, or a
    # definer gives it, and no `let` of a name that the text does not show.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    # @rbs asked: Array[Symbol]
    #: (Prism::CallNode, String, Array[Symbol]) -> bool
    def called_one?(call, path, asked) = answers?(call, path) && named_one?(call.name, path, asked)

    # Whether a def or a `let` that the texts show around a call with no
    # receiver answers it.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def answers?(call, path)
      at = call.location.start_offset
      return false unless held(call.name, path).any? { _1.path == path && _1.scope&.cover?(at) }

      !member?(call.name) && !given.key?([nil, :let]) && defs.fetch(call.name) { [] }.none? { _1.path.start_with?("app/", "config/") }
    end

    # The calls that take the name of a method or a column and make no reader
    # of it, or one that gives a record, whose to_param is a String.
    NAME_READS = (WORD_READS + %i[has_key? delete delete_if update_all update_columns update_column in_order_of find_or_create_by distinct sum maximum minimum average
                                  count values_at ids to_json as_json render json merge reverse_merge upsert_all insert_all bigint primary_key foreign_key
                                  let let! subject send public_send __send__ respond_to? responds_to is_expected eq match_array contain_exactly match
                                  dom_id cache tag content_tag data attr css at_css xpath hidden_field text_field label
                                  validates_uniqueness_of attribute_changed? saved_change_to_attribute? will_save_change_to_attribute? read_attribute
                                  assert_equal assert_includes assert_not_equal refute_includes assert_not_includes
                                  belongs_to has_one association joins left_joins left_outer_joins includes preload eager_load
                                  factory sequence create create! build build_stubbed create_list build_list attributes_for as rule
                                  options_from_collection_for_select collection_select primary_key= try try!]).freeze #: Set[Symbol]

    # Whether an object may answer the name with what a text gives it, as a
    # Struct, a reader, and a double do: a place spells the name otherwise
    # than for a call that is known to make none, or hands it as a key to a
    # call that builds an object, with a value that may be no String.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def member?(name)
      @members.fetch(name) do
        # A value that asks for the name again is no answer to itself.
        @members[name] = true
        @members[name] = @texts.any? do |path, text|
          text.include?(name.to_s) && !path.end_with?(".haml", ".slim") && nodes(text).any? { word(_1) == name.to_s && makes_member?(_1, path) }
        end
      end
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def makes_member?(node, path)
      top, around = outermost(node)
      case around
      when Prism::ArgumentsNode
        call = @parents[around]
        !word_read?(call) && !(call.is_a?(Prism::CallNode) && (NAME_READS.include?(call.name) || asks_library?(call)))
      when Prism::AssocNode
        return false unless around.key.equal?(top)

        call = @parents[@parents[@parents[around]]]
        return false unless call.is_a?(Prism::CallNode) && BUILDERS.include?(call.name)
        # A class of the app has its reader in its own text.
        return false if call.name == :new && constant?(call.receiver) && classes.include?(call.receiver&.slice.to_s.split("::").last)

        !around.value.is_a?(Prism::NilNode) && !one?(around.value, path, [])
      when Prism::AliasMethodNode then true
      when Prism::BlockArgumentNode, Prism::WhenNode, Prism::InNode, Prism::AlternationPatternNode, Prism::StatementsNode, Prism::EmbeddedStatementsNode then false
      when Prism::CallNode then !NAME_READS.include?(around.name)
      # A list of names, which only a definer of a name it computes makes
      # readers of.
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ConstantWriteNode then computes_name?(word(node).to_s)
      else true
      end
    end

    # Whether a definer takes a name that the text does not show and that may
    # be this one.
    # @rbs name: String
    #: (String) -> bool
    def computes_name?(name)
      @texts.any? do |path, text|
        text.match?(/\b(?:define_\w*method|attr\w*|alias_method|delegate)\b/) && !path.end_with?(".haml", ".slim") && nodes(text).any? do |node|
          next false unless node.is_a?(Prism::CallNode) && DEFINERS.include?(node.name)

          (node.arguments&.arguments || []).any? do |given|
            next false if literal?(given) || hash_elements(given)
            next true unless given.is_a?(Prism::InterpolatedStringNode) || given.is_a?(Prism::InterpolatedSymbolNode)

            given.parts.all? { !_1.is_a?(Prism::StringNode) || name.include?(_1.unescaped) }
          end
        end
      end
    end

    # Whether a method runs a call of a library on its own object, as
    # `goods(:one)` asks for a fixture. In the body of a class it may be a
    # macro that writes a reader.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def asks_library?(call)
      return false if call.receiver || DEFINERS.include?(call.name) || BUILDERS.include?(call.name) || STUBBED.include?(call.name) || defs.key?(call.name)

      around = @parents[call]
      around = @parents[around] until around.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::BlockNode) || around.is_a?(Prism::ClassNode)
      return true if around.is_a?(Prism::DefNode)

      made = @parents[around] if around.is_a?(Prism::BlockNode)
      made.is_a?(Prism::CallNode) && made.receiver.nil? && (TITLED.include?(made.name) || LETS.include?(made.name) || %i[setup teardown before after].include?(made.name))
    end

    # Whether a text makes objects that answer names it does not show, or a
    # model whose id is a list.
    #: () -> bool
    def opaque?
      found = @opaque
      return found unless found.nil?

      @opaque = @texts.any? do |path, text|
        text.match?(/OpenStruct|Struct|Data\b|method_missing|primary_key|query_constraints/) && !path.end_with?(".haml", ".slim") && nodes(text).any? { hides_names?(_1) }
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def hides_names?(node)
      case node
      when Prism::DefNode then node.name == :method_missing
      when Prism::CallNode
        given = node.arguments&.arguments || []
        return given.any? if node.name == :query_constraints
        return !given.all? { literal?(_1) } if node.name == :primary_key= && given.any?

        made = node.receiver&.slice.to_s.delete_prefix("::")
        (made == "Struct" && node.name == :new || made == "Data" && node.name == :define) && !given.all? { literal?(_1) || hash_elements(_1) }
      when Prism::AssocNode then word(node.key) == "primary_key" && (node.value.is_a?(Prism::ArrayNode) || constant?(node.value))
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        return false unless node.name == :OpenStruct

        around = @parents[node]
        !(around.is_a?(Prism::CallNode) && around.receiver.equal?(node) && around.name == :new && (around.arguments&.arguments || []).all? do |given|
          hash_elements(given)&.all? { |pair| pair.is_a?(Prism::AssocNode) && literal?(pair.key) }
        end)
      else false
      end
    end

    # Every value that the texts outside app/ give a name: a local or a
    # parameter of the same file, a variable, a def, or a `let` of any. A
    # constant or a variable of a module of app/ counts too, since a test may
    # include it.
    # @rbs name: Symbol
    # @rbs path: String
    #: (Symbol, String) -> Array[Given]
    def held(name, path) = given.fetch([nil, name]) { [] } + given.fetch([path, name]) { [] }

    #: () -> Hash[[String?, Symbol], Array[Given]]
    def given
      @given ||= begin
        rows = Hash.new { |all, key| all[key] = [] } #: Hash[[String?, Symbol], Array[Given]]
        @texts.each do |path, text|
          next if path.end_with?(".haml", ".slim")

          apart = path.start_with?("app/", "config/")
          nodes(text).each do |node|
            gives(node, path).each do |key, value|
              next if apart && !(key.first.nil? && !node.is_a?(Prism::DefNode) && !node.is_a?(Prism::CallNode) && mixed_in?(node))

              rows[key] << Given.new(path:, scope: scope(node), value:)
            end
          end
        end
        rows.to_a.to_h
      end
    end

    # Whether a constant or a variable is of a module, or of none.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def mixed_in?(node)
      around = @parents[node]
      around = @parents[around] until around.nil? || around.is_a?(Prism::ClassNode) || around.is_a?(Prism::ModuleNode)
      !around.is_a?(Prism::ClassNode)
    end

    # The class body or the block that a def or a `let` stands in, nil at the
    # top of a file, where it is a method of every object.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Range[Integer]?
    def scope(node)
      return unless node.is_a?(Prism::DefNode) || node.is_a?(Prism::CallNode)

      around = @parents[node]
      around = @parents[around] until around.nil? || around.is_a?(Prism::ClassNode) || around.is_a?(Prism::BlockNode) || around.is_a?(Prism::ModuleNode)
      return if around.nil? || around.is_a?(Prism::ModuleNode)

      around.location.start_offset...around.location.end_offset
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
      when Prism::DefNode then [[[nil, node.name], returns?(node) || node.receiver ? nil : last(node.body)]]
      when Prism::CallNode
        return [] unless LETS.include?(node.name) && node.receiver.nil?

        block = node.block
        name = node.arguments&.arguments&.first
        # `let` itself is kept as the name of one that no text shows.
        return [[[nil, :let], nil]] if name && !literal?(name)
        return [] unless name && block

        [[[nil, word(name).to_s.to_sym], block.is_a?(Prism::BlockNode) ? last(block.body) : nil]]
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
        TEXTS.include?(value.name) || ((value.receiver.nil? || value.receiver.is_a?(Prism::SelfNode)) && of_model?(value))
      when Prism::SuperNode, Prism::ForwardingSuperNode then true
      else false
      end
    end

    # Whether a call on self in an instance method of a model reads a column
    # of it that holds a String. The model, or a module in front of it, may
    # answer the name with a method of its own, which `super` calls the column
    # from. A class of the last name in another module counts as another one.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def of_model?(call)
      models = @strings[call.name.to_s] or return false
      return false if opaque? || defs.key?(call.name) || member?(call.name) || computes_name?(call.name.to_s)

      around = @parents[call]
      around = @parents[around] until around.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::BlockNode)
      return false unless around.is_a?(Prism::DefNode) && around.receiver.nil?

      around = @parents[around]
      around = @parents[around] until around.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::ClassNode) || around.is_a?(Prism::ModuleNode) || around.is_a?(Prism::SingletonClassNode) || around.is_a?(Prism::BlockNode)
      return false unless around.is_a?(Prism::ClassNode)

      names = [around.constant_path.slice.delete_prefix("::")] #: Array[String]
      while (around = @parents[around])
        names.unshift(around.constant_path.slice) if around.is_a?(Prism::ClassNode) || around.is_a?(Prism::ModuleNode)
      end
      models.include?(names.join("::"))
    end

    # @rbs text: String
    #: (String) -> Array[Prism::Node]
    def nodes(text) = under(Trees.parse(text).value)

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

      return false if page_text?(node)

      call = @parents[around] if around.is_a?(Prism::ArgumentsNode)
      return text.match?(SIGNS) unless call.is_a?(Prism::CallNode)

      RUN.include?(call.name) || (text.match?(SIGNS) && !(TITLED.include?(call.name) && call.receiver.nil? && call.block.is_a?(Prism::BlockNode)))
    end

    # Whether a string is the text of a page, which a compiled template puts
    # out as it is: `@output_buffer.safe_append='<p>'.freeze`. Nothing runs
    # what the buffer holds.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def page_text?(node)
      around = @parents[node]
      around = @parents[around] if around.is_a?(Prism::CallNode) && around.name == :freeze && around.receiver.equal?(node)
      call = around.is_a?(Prism::ArgumentsNode) ? @parents[around] : nil
      return false unless call.is_a?(Prism::CallNode) && WRITES_TEXT.include?(call.name)

      buffer = call.receiver
      buffer.is_a?(Prism::InstanceVariableReadNode) && buffer.name == :@output_buffer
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

      return makes?(call.receiver, at) if call.name == :new && @library && constant?(call.receiver)

      own = defs.fetch(call.name) { [] }
      return COPIES.include?(call.name) if own.empty?
      # A name that a text spells may be given a body that is no def here.
      return false if spelled_name?(call.name)

      # A receiver may be an object of a library, whose method is not here.
      (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && own.all? { kept?(_1.node, at) }
    end

    # The calls by which a class may hand on a variable that its text does not
    # name, or take a method from elsewhere.
    HANDS = %i[include extend prepend attr attr_reader attr_accessor instance_variable_get instance_variables instance_variable_set binding send public_send __send__
               eval instance_eval class_eval module_eval instance_exec class_exec define_method method].to_set.freeze #: Set[Symbol]

    # Whether a class of the library keeps what `new` takes at the place in a
    # variable that it only reads. Its one text has to show all of it.
    # @rbs receiver: Prism::Node?
    # @rbs at: Integer
    #: (Prism::Node?, Integer) -> bool
    def makes?(receiver, at)
      name = receiver&.slice.to_s.split("::").last.to_s
      opened = (@library&.call(name) || []).flat_map { |text| nodes(text).filter_map { _1 if _1.is_a?(Prism::ClassNode) && _1.constant_path.slice.split("::").last == name } } #: Array[Prism::ClassNode]
      body = opened.first
      return false if body.nil? || !opened.one? || body.superclass

      inside = under(body)
      starts = inside.filter_map { _1 if _1.is_a?(Prism::DefNode) && _1.name == :initialize } #: Array[Prism::DefNode]
      return false if inside.any? { _1.is_a?(Prism::CallNode) && HANDS.include?(_1.name) } || inside.any?(Prism::SingletonClassNode) || !starts.one?

      taken = starts.first&.parameters&.requireds&.at(at)
      return false unless taken.is_a?(Prism::RequiredParameterNode) && under(starts.first || body).none? { super?(_1) || binds?(_1) }

      held = Set.new #: Set[Symbol]
      kept = under(starts.first || body).all? do |node|
        next true unless node.is_a?(Prism::LocalVariableReadNode) && node.name == taken.name

        around = @parents[node]
        next read?(node) unless around.is_a?(Prism::InstanceVariableWriteNode) && dropped_write?(around)

        held << around.name
      end
      return false unless kept && inside.all? { reads_held?(_1, held) }

      @makes << name
      true
    end

    # @rbs write: Prism::InstanceVariableWriteNode
    #: (Prism::InstanceVariableWriteNode) -> bool
    def dropped_write?(write) = @parents[write].is_a?(Prism::StatementsNode)

    # Whether a node of such a class leaves the variables that hold the
    # parameters as they are, and names no other way to a request.
    # @rbs node: Prism::Node
    # @rbs held: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> bool
    def reads_held?(node, held)
      case node
      # No key of the class's own text is asked about, so it writes none.
      when Prism::InstanceVariableReadNode then !held.include?(node.name) || (read?(node) && !writes_key?(node))
      when Prism::InstanceVariableWriteNode then !held.include?(node.name) || node.value.is_a?(Prism::LocalVariableReadNode)
      when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then !held.include?(node.name)
      # A message of an exception may name them.
      when Prism::StringNode, Prism::InterpolatedStringNode then !NAMES.include?(word(node).to_s) && !word(node).to_s.match?(HEADER)
      else !counts?(node) && !elsewhere?(node, "")
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def writes_key?(node)
      around = @parents[node]
      around.is_a?(Prism::CallNode) ? KEYED.include?(around.name) || (SELVES.include?(around.name) && writes_key?(around)) : !around.is_a?(Prism::ArgumentsNode)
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

    # The last names of the classes that the texts define.
    #: () -> Set[String]
    def classes
      @classes ||= @texts.values.flat_map { |text| text.scan(/^\s*class\s+(?:\w+::)*(\w+)/).flatten }.to_set
    end

    #: () -> Hash[Symbol, Array[Method]]
    def defs
      @defs ||= @texts.flat_map { |path, text| text.include?("def ") ? nodes(text).filter_map { Method.new(path, _1) if _1.is_a?(Prism::DefNode) } : [] }.group_by { _1.node.name }
    end
  end
end
