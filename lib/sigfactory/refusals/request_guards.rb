# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../request_values"
require_relative "../trees"

module Sigfactory
  # Whether something in the app may keep an Array of a request away from a
  # call on a value of it, or take the error that the call raises. RequestCalls
  # asks it about each finding.
  #
  # It lists what is known to do neither, and everything else counts as a
  # guard: a use of the parameters or the request, a block that gets the call,
  # a method around the action. So a new way to write a guard needs no line
  # here, and a form that costs a right finding is added to the lists once it
  # is shown to be harmless.
  #
  # Pure: the texts of the app in, an answer out. What a library does around
  # an action is not read. It knows Prism and nothing of files, Rails, or the
  # checker.
  class RequestGuards
    CONTROLLERS = "app/controllers/" #: String

    # What takes an error of a missing method.
    BROAD = %w[NoMethodError NameError StandardError Exception].freeze #: Array[String]

    # A class of jobs or of mails, whose own errors reach no action.
    APART = /(?:Job|Mailer)\z|\A(?:::)?(?:ActiveJob|ActionMailer)::Base\z/ #: Regexp

    # What an Array answers as a text does, so none keeps it away.
    OPEN = %i[present? blank? nil? presence ! !~].to_set.freeze #: Set[Symbol]

    # The calls on the parameters that reach the keys written there alone,
    # and the ones of them that only ask whether a key is there.
    KEYED = %i[[] []= fetch dig key? has_key? include? member? require permit permit! expect expect! delete slice except values_at].to_set.freeze #: Set[Symbol]
    ASKS = %i[key? has_key? include? member? permit!].to_set.freeze #: Set[Symbol]

    # What a request says that is no value of its parameters. Anyone can send
    # the list in the query, so what holds the body alone tells nothing.
    SAID = %i[
      get? post? put? patch? delete? head? xhr? xml_http_request? local? ssl? form_data? request_method request_method_symbol method method_symbol
      format formats variant variant= format= media_type content_type content_mime_type content_length content_security_policy
      content_security_policy_nonce accepts authorization authorization? user_agent referer referrer origin host host_with_port raw_host_with_port
      port port_string optional_port standard_port? server_port server_software subdomain subdomains domain protocol scheme base_url script_name path remote_ip remote_addr ip
      request_id uuid cookies cookie_jar session session_options reset_session flash body raw_post request_parameters POST
      controller_class controller_instance path_parameters commit_flash headers bearer_token
    ].to_set.freeze #: Set[Symbol]

    # The environment of a request by a key that holds no parameters.
    ENV_KEY = /\AHTTP_|\A(?:REMOTE_ADDR|REQUEST_METHOD|SERVER_NAME|SERVER_PORT|CONTENT_TYPE|warden)\z|\A(?!rack\.|action_dispatch\.|action_controller\.)[a-z_]+\./ #: Regexp

    # The methods that run their block as it stands, and let an error out.
    RUNS = %i[
      respond_to html json js rss atom xml csv text pdf turbo_stream any tap then yield_self each each_with_index each_with_object each_pair
      map flat_map collect filter_map select filter reject find detect any? all? none? sum sort_by min_by max_by group_by index_by to_h times
      transaction with_lock uncached synchronize use_zone with_locale with_options set
      before_action prepend_before_action append_before_action around_action prepend_around_action append_around_action after_action
      prepend_after_action append_after_action skip_before_action included class_eval class_methods
    ].to_set.freeze #: Set[Symbol]

    # A file outside app/ that may stand around the controllers.
    AROUND = /\bRack\b|\bdef\s+call\b|\bmiddleware\b|\bconstraints?\b|\bmatches\?|\bAction(?:Controller|Dispatch)\b|\bAbstractController\b|\b\w+Controller\b/ #: Regexp

    # What such a file may read the parameters by.
    READS = /\bparams\b|\b(?:query|request|path|filtered)_parameters\b|\bquery_string\b|\bQUERY_STRING\b|\bREQUEST_URI\b|\b(?:original_)?(?:fullpath|url)\b|\.GET\b|\brack\.(?:input|request)/ #: Regexp

    # Settings that decide the answer of an error of a missing method, or how
    # the parameters are read.
    ANSWERS = /\brescue_responses\b|\bexceptions_app\s*=\s*+(?!(?:self\.)?routes\b)|\bquery_parser\b|\bparam(?:eter)?_parsers\b/ #: Regexp

    # A class of the app that stands around every request.
    MIDDLEWARE = /\bdef\s+_?call!?\s*\(?\s*_?env\b|\bRack\b|\bmiddleware\b/ #: Regexp

    # The macros that hand an object or a class the steps around an action.
    STEPS = /\A(?:(?:prepend|append)_)?(?:before|after|around)_action\z/ #: Regexp

    # The ways to run a method by a name or code on another self.
    SENDS = %i[call === yield send public_send __send__ instance_exec instance_eval class_exec].to_set.freeze #: Set[Symbol]

    # A node with what stands around it: the nodes above, the nearest first,
    # the name of its def, and whether something around it may take an error.
    Seen = Data.define(
      :node, #: Prism::Node
      :above, #: Array[Prism::Node]
      :method_name, #: Symbol?
      :taken #: bool
    )

    # @rbs @texts: Hash[String, String]
    # @rbs @code: Hash[String, String]
    # @rbs @every: String
    # @rbs @takers: Set[Symbol]
    # @rbs @seen: Hash[String, Array[Seen]]
    # @rbs @shut: bool
    # @rbs @reads: Hash[String, Set[String]?]
    # @rbs @scopes: Hash[String, Array[String]]
    # @rbs @named: Hash[String, Array[String]]
    # @rbs @defined_names: Set[Symbol]
    # @rbs @own_calls: Array[[Symbol, Symbol?, bool]]
    # @rbs @defining: Hash[String, Array[[String, String]]]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts.select { |path, _| path.end_with?(".rb") && !path.match?(%r{\A(?:test|spec|features|db|bin|script)/}) }
      @code = @texts.transform_values { bare(_1) }
      @every = @code.values.join("\n")
      @takers = Set.new
      @seen = {}
      @reads = {}
      @scopes = {}
      @named = {}
      settle_takers
      @shut = shut_for_all?
    end

    # Whether nothing that the texts hold keeps an Array under a key from a
    # call at a place, or takes its error. A call outside the controllers is
    # not followed.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs column: Integer
    # @rbs key: String
    #: (String, Integer, Integer, String) -> bool
    def open?(path, line, column, key)
      return false if @shut || !path.start_with?(CONTROLLERS)

      call = seen(path).find do |one|
        at = one.node.is_a?(Prism::CallNode) && one.node.message_loc
        at && at.start_line == line && at.start_character_column == column
      end
      return false if call.nil? || call.taken || called_where_taken?(call.method_name) || idle?(path, call)

      scope(path).all? { |file| (kept = reads(file)) && !kept.include?(key) }
    end

    # The keys among some that a path may hold, and nil where a route takes
    # its name from a value: the ones that `resources` makes, the ones Rails
    # adds to every path, and the ones that a file of routes spells, as
    # `param: :number` does for `shelf_number`.
    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    #: (Hash[String, String], Set[String]) -> Set[String]?
    def self.routed(texts, keys)
      drawn = texts.select { |path, text| path.start_with?("config/routes") || text.match?(/\broutes\s*\.\s*(?:draw|append|prepend)\b/) }.values
      return if drawn.any? { _1.match?(/\bparam(?::|\s*=>)\s*(?![:"'\s])/) }

      words = drawn.flat_map { _1.scan(/[a-zA-Z_]\w*/) }.to_set
      keys.select { |key| %w[id controller action format].include?(key) || key.end_with?("_id") || words.include?(key) || ends(key).any? { words.include?(_1) } }.to_set
    end

    # The ends of a key behind each `_` in it.
    # @rbs key: String
    #: (String) -> Array[String]
    def self.ends(key)
      parts = key.split("_")
      (1...parts.size).map { parts.drop(_1).join("_") }
    end

    private

    # A text without its comments, so a word in one counts for nothing.
    # @rbs text: String
    #: (String) -> String
    def bare(text)
      bytes = text.b
      Prism.parse_comments(text).each do |comment|
        at = comment.location
        bytes[at.start_offset, at.length] = " " * at.length
      end
      bytes.force_encoding(Encoding::UTF_8).scrub
    end

    # @rbs path: String
    #: (String) -> Array[Seen]
    def seen(path) = @seen[path] ||= walk(@texts[path] || "")

    # Every node of a text with what stands around it.
    # @rbs text: String
    #: (String) -> Array[Seen]
    def walk(text)
      found = [] #: Array[Seen]
      waiting = [Seen.new(Trees.parse(text).value, [], nil, false)]
      while (one = waiting.pop)
        found << one
        node = one.node
        node.compact_child_nodes.each do |child|
          name = node.is_a?(Prism::DefNode) ? node.name : one.method_name
          # The body of a def runs where it is called, not where it stands.
          waiting << Seen.new(child, [node, *one.above], name, (one.taken && !node.is_a?(Prism::DefNode)) || takes?(node, child))
        end
      end
      found
    end

    # Whether a node may take an error that a child of it raises.
    # @rbs node: Prism::Node
    # @rbs child: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def takes?(node, child)
      case node
      when Prism::RescueModifierNode then child.equal?(node.expression)
      when Prism::BeginNode
        return false unless child.equal?(node.statements)
        return true if node.ensure_clause && Trees.nodes(node.ensure_clause).any? { leaves?(_1) }

        rescued?(node.rescue_clause)
      when Prism::CallNode then child.equal?(node.block) && child.is_a?(Prism::BlockNode) && !runs?(node)
      when Prism::SuperNode, Prism::ForwardingSuperNode then child.equal?(node.block)
      when Prism::LambdaNode then true
      else false
      end
    end

    # Whether a rescue, or one behind it, takes an error of a missing method.
    # @rbs clause: Prism::RescueNode?
    #: (Prism::RescueNode?) -> bool
    def rescued?(clause)
      return false if clause.nil?

      clause.exceptions.empty? || clause.exceptions.any? { broad?(_1) } || rescued?(clause.subsequent)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node) = node.is_a?(Prism::ReturnNode) || node.is_a?(Prism::BreakNode) || node.is_a?(Prism::NextNode) || (node.is_a?(Prism::CallNode) && node.name == :throw)

    # Whether a class that a rescue names may be one of BROAD: by its name,
    # by a constant that the app writes, or by a value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def broad?(node)
      return true unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      last = Regexp.escape(node.slice[/\w+\z/].to_s)
      BROAD.include?(node.slice.delete_prefix("::")) || @every.match?(/\bmodule\s+(?:\w+::)*#{last}\b|\b#{last}\s*=(?![=~>])/)
    end

    # Whether a call runs its block as it stands: one of RUNS, or a method of
    # the app that lets an error out, on self or on something of the app.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def runs?(node)
      return false if @takers.include?(node.name)
      return true if RUNS.include?(node.name)
      return false unless defined_names.include?(node.name)

      on = first_of(node.receiver)
      on.nil? || on.is_a?(Prism::SelfNode) || (on.is_a?(Prism::ConstantReadNode) && defining.key?(on.name.to_s))
    end

    # What a chain of calls starts at.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def first_of(node) = node.is_a?(Prism::CallNode) && node.receiver ? first_of(node.receiver) : node

    #: () -> Set[Symbol]
    def defined_names = @defined_names ||= @every.scan(/(?<=\bdef )\s*(?:\w+\.)?\w+[?!=]?/).to_set { |one| one.to_s[/\w+[?!=]?\z/].to_s.to_sym }

    # The names of the app's methods that hand their block on where something
    # may take its error, until no name is added.
    #: () -> void
    def settle_takers
      files = @code.select { |_, text| text.match?(/\byield\b|&\w+|\.call\b|\.\(/) }.keys
      loop do
        size = @takers.size
        files.each { |path| walk(@texts.fetch(path, "")).each { |one| @takers << one.method_name if one.method_name && hands_on?(one) } }
        break if @takers.size == size
      end
    end

    # Whether a node runs code that somebody else gave, where something may
    # take its error: a yield, a super, a call of a callable or of a method by
    # a name, or a block handed on.
    # @rbs one: Seen
    #: (Seen) -> bool
    def hands_on?(one)
      case (node = one.node)
      when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then one.taken
      when Prism::CallNode
        given = node.block.is_a?(Prism::BlockArgumentNode) && !node.block.expression.is_a?(Prism::SymbolNode)
        one.taken ? given || SENDS.include?(node.name) : given && !runs?(node)
      else false
      end
    end

    # Whether some text may stand around every action, or answer every error.
    #: () -> bool
    def shut_for_all?
      held = above(@code.keys.select { _1.start_with?(CONTROLLERS) }).to_set
      @code.any? do |path, text|
        next true if text.match?(ANSWERS)
        next true if text.match?(/\brescue_from\b/) && rescues?(path)

        beside = path.start_with?("app/") ? text.match?(MIDDLEWARE) && !held.include?(path) : text.match?(AROUND)
        next true if beside && text.match?(READS) && stops?(path, text)
        next false unless beside || held.include?(path)

        seen(path).any? { |one| hands_on?(one) && !apart?(one) && around?(held.include?(path), one) }
      end
    end

    # Whether a file outside the controllers that reads the parameters may
    # stop a request: a middleware, a constraint of a route, a rule of
    # Rack::Attack, or a controller that it opens.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def stops?(path, text)
      return text.match?(/->|\blambda\b|\bproc\b|\bconstraints?\s*(?:=>|:)?\s*\(?\s*(?:::)?[A-Z]|\bdo\s*\|\s*\w*req|\b(?:\w*fullpath|\w*url|query_string)(?::|\s*=>)/) if path.start_with?("config/routes")

      text.match?(/\bdef\s+(?:\w+\.)?(?:_?call!?|matches\?|process\w*|dispatch)(?!\w)|\bconstraints?\b|\bRack::Attack\b|\b(?:class|module)\s+\w*Controller\b|\bClass\.new\b/)
    end

    # Whether what hands code on may hand on an action: anything in a file
    # that a controller holds, and a method of such a name elsewhere.
    # @rbs held: bool
    # @rbs one: Seen
    #: (bool, Seen) -> bool
    def around?(held, one)
      return true if held || one.method_name.nil?

      %i[call _call call! process process_action dispatch].include?(one.method_name) || one.node.is_a?(Prism::SuperNode) || one.node.is_a?(Prism::ForwardingSuperNode)
    end

    # Whether a node stands in a class of jobs or mails.
    # @rbs one: Seen
    #: (Seen) -> bool
    def apart?(one) = one.above.any? { _1.is_a?(Prism::ClassNode) && _1.superclass&.slice&.match?(APART) }

    # Whether a text has a `rescue_from` of an error of a missing method for
    # a controller.
    # @rbs path: String
    #: (String) -> bool
    def rescues?(path)
      seen(path).any? do |one|
        node = one.node
        next false unless node.is_a?(Prism::CallNode) && node.name == :rescue_from
        next false if node.receiver ? node.receiver&.slice&.match?(APART) : apart?(one)

        given = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::KeywordHashNode) }
        given.any? { |error| error.is_a?(Prism::StringNode) ? BROAD.include?(error.unescaped.delete_prefix("::")) : broad?(error) }
      end
    end

    # Whether a method of a controller may be called where something takes its
    # error, by itself or through the methods that call it. A name counts on
    # self and as a symbol.
    # @rbs name: Symbol?
    #: (Symbol?) -> bool
    def called_where_taken?(name)
      return false if name.nil?

      names = Set[name]
      loop do
        added = own_calls.select { |called, _, _| names.include?(called) }
        return true if added.any? { |_, _, taken| taken }

        size = names.size
        names.merge(added.filter_map { |_, by, _| by })
        return false if names.size == size
      end
    end

    # Each name that a file of app/ may call on a controller, with the def
    # around the call and whether something there may take an error. A page
    # may run what `helper_method` gives it in any way.
    #: () -> Array[[Symbol, Symbol?, bool]]
    def own_calls
      @own_calls ||= begin
        found = Set.new #: Set[[Symbol, Symbol?, bool]]
        above(@code.keys.select { _1.start_with?(CONTROLLERS, "app/helpers/") }).each do |path|
          seen(path).each do |one|
            name = own_name(one.node) or next
            shown = one.above.any? { _1.is_a?(Prism::CallNode) && _1.name == :helper_method }
            found << [name, one.method_name, one.taken || shown]
          end
        end
        found.to_a
      end
    end

    # The name that a node may call on a controller.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def own_name(node)
      case node
      when Prism::CallNode
        on = node.receiver
        node.name if on.nil? || on.is_a?(Prism::SelfNode) || (on.is_a?(Prism::CallNode) && on.name == :controller)
      when Prism::SymbolNode, Prism::StringNode then node.unescaped[/\A\w+[?!]?\z/]&.to_sym
      end
    end

    # Whether nothing calls a method that stands behind a `private`.
    # @rbs path: String
    # @rbs call: Seen
    #: (String, Seen) -> bool
    def idle?(path, call)
      written = call.above.find { _1.is_a?(Prism::DefNode) } or return false
      return false if own_calls.any? { |name, _, _| name == call.method_name }

      @code.fetch(path, "").lines.first(written.location.start_line).any? { _1.match?(/\b(?:private|protected)\b/) }
    end

    # The files whose code may run before a call of a file in one request:
    # the file with the classes above it and the modules it names, and the
    # same of every controller that takes the file in.
    # @rbs path: String
    #: (String) -> Array[String]
    def scope(path)
      @scopes[path] ||= begin
        beside = @code.keys.select { |file| !file.start_with?("app/") && @code.fetch(file, "").match?(/\b(?:class|module)\s+\w*Controller\b|\bActionController\b/) }
        below = @code.keys.select { |file| file.start_with?(CONTROLLERS) && above([file]).include?(path) }
        above([path, *below, *beside])
      end
    end

    # Some files and every file that defines a class or module which one of
    # them inherits from, hands to a mixin, or names as a step of its actions.
    # @rbs files: Array[String]
    #: (Array[String]) -> Array[String]
    def above(files)
      found = files.dup
      found.each { |file| found.concat(named(file) - found) }
      found
    end

    # @rbs file: String
    #: (String) -> Array[String]
    def named(file)
      @named[file] ||= seen(file).flat_map do |one|
        case (node = one.node)
        when Prism::ClassNode then [node.superclass].compact
        when Prism::CallNode then %i[include prepend extend helper].include?(node.name) || node.name.match?(STEPS) ? (node.arguments&.arguments || []).to_a : []
        else []
        end
      end.flat_map { |node| Trees.nodes(node).grep(Prism::ConstantPathNode) + Trees.nodes(node).grep(Prism::ConstantReadNode) }.flat_map { |node| files_of(node.slice.delete_prefix("::"), file) }.uniq
    end

    # The files that define a constant as a file writes it: by its whole name,
    # or below a class or module that the file names anywhere.
    # @rbs written: String
    # @rbs file: String
    #: (String, String) -> Array[String]
    def files_of(written, file)
      defining.fetch(written[/\w+\z/].to_s, []).filter_map do |name, path|
        next path if name == written
        next unless name.end_with?("::#{written}")

        around = name.delete_suffix("::#{written}")[/\w+\z/].to_s
        path if @code.fetch(file, "").match?(/\b#{around}\b/)
      end
    end

    # Each class and module of the texts by its last name, as its whole name
    # and its file.
    #: () -> Hash[String, Array[[String, String]]]
    def defining
      @defining ||= begin
        held = {} #: Hash[String, Array[[String, String]]]
        @texts.each do |path, text|
          waiting = [[Trees.parse(text).value, ""]] #: Array[[Prism::Node, String]]
          while (node, around = waiting.pop)
            if (name = opened(node))
              around = around.empty? ? name : "#{around}::#{name}"
              (held[around[/\w+\z/].to_s] ||= []) << [around, path]
            end
            node.compact_child_nodes.each { waiting << [_1, around] }
          end
        end
        held
      end
    end

    # The name of the class or module that a node opens, as written.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def opened(node) = node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) ? node.constant_path.slice.delete_prefix("::") : nil

    # The keys whose value a file does more with than ask whether it is there
    # and call a method on it that an Array lacks, and nil where a use of the
    # parameters or the request may be of any key.
    # @rbs path: String
    #: (String) -> Set[String]?
    def reads(path)
      @reads[path] = read_in(path) unless @reads.key?(path)
      @reads[path]
    end

    # @rbs path: String
    #: (String) -> Set[String]?
    def read_in(path)
      keys = Set.new #: Set[String]
      seen(path).each do |one|
        node = one.node
        return if handle?(one)
        next unless node.is_a?(Prism::CallNode)

        around = one.above.first
        if node.name == :params && node.arguments.nil?
          return unless around.is_a?(Prism::CallNode) && around.receiver.equal?(node) && KEYED.include?(around.name)

          named = (around.arguments&.arguments || []).flat_map { named_in(_1) }
          return if named.include?(nil)
          keys.merge(named.compact) unless (around.name == :[] && node.receiver.nil?) || ASKS.include?(around.name)
        elsif (value = RequestValues.value_of(node))
          keys << value.key if one.taken || !lets_on?(around, node)
        elsif %i[request req].include?(node.name) && node.arguments.nil?
          asked = asked_in(one) or return
          keys.merge(asked)
        elsif node.receiver.nil? && %i[env query_string query_parameters].include?(node.name)
          return
        end
      end
      keys
    end

    # Whether a node hands the controller itself on, or names a way to the
    # parameters as a symbol or a string.
    # @rbs one: Seen
    #: (Seen) -> bool
    def handle?(one)
      around = one.above.first
      case (node = one.node)
      when Prism::SelfNode then !(around.is_a?(Prism::CallNode) && around.receiver.equal?(node)) && !around.is_a?(Prism::DefNode) && !around.is_a?(Prism::SingletonClassNode)
      when Prism::SymbolNode, Prism::StringNode then %w[params request query_parameters query_string].include?(node.unescaped) && around.is_a?(Prism::ArgumentsNode) && !kept?(node, one.above)
      else false
      end
    end

    # The keys that an argument names, with nil for one that a value gives.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String?]
    def named_in(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then [node.unescaped]
      when Prism::KeywordHashNode, Prism::HashNode then node.elements.flat_map { _1.is_a?(Prism::AssocNode) ? named_in(_1.key) : [nil] }
      when Prism::ArrayNode then node.elements.flat_map { named_in(_1) }
      when Prism::NilNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode then []
      else [nil]
      end
    end

    # Whether the node around a value lets an Array on: a method on it that
    # an Array lacks or answers as a text does, or a condition that asks only
    # whether it is there.
    # @rbs around: Prism::Node?
    # @rbs value: Prism::Node
    #: (Prism::Node?, Prism::Node) -> bool
    def lets_on?(around, value)
      case around
      when Prism::CallNode then around.receiver.equal?(value) && (RequestCalls::NAMES.include?(around.name) || OPEN.include?(around.name))
      when Prism::IfNode, Prism::UnlessNode then around.predicate.equal?(value)
      when Prism::AndNode then around.left.equal?(value)
      else false
      end
    end

    # The keys that a use of the request asks for, none where it tells nothing
    # of the parameters or only keeps what it tells, and nil for any key.
    # @rbs one: Seen
    #: (Seen) -> Array[String]?
    def asked_in(one)
      around, next_one = one.above
      return [] if around.is_a?(Prism::ArgumentsNode) && next_one.is_a?(Prism::CallNode) && next_one.name == :request=
      return unless around.is_a?(Prism::CallNode) && around.receiver.equal?(one.node)
      return [] if SAID.include?(around.name) || kept?(around, one.above.drop(1))
      return unless next_one.is_a?(Prism::CallNode) && next_one.receiver.equal?(around)
      return (env_key?(next_one) ? [] : nil) if around.name == :env
      return unless around.name == :query_parameters && (%i[[] fetch dig].include?(next_one.name) || ASKS.include?(next_one.name))

      named = (next_one.arguments&.arguments || []).flat_map { named_in(_1) }
      return if named.include?(nil)

      ASKS.include?(next_one.name) ? [] : named.compact
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def env_key?(call)
      key = call.arguments&.arguments&.first
      %i[[] []= fetch].include?(call.name) && key.is_a?(Prism::StringNode) && key.unescaped.match?(ENV_KEY)
    end

    # Whether a value only goes into a place that keeps it: the session, an
    # instance variable, a list among others, or what a statement hands to a
    # constant, as a tracker of errors, where no text that opens it raises an
    # error of its own.
    # @rbs value: Prism::Node
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> bool
    def kept?(value, above)
      around = above.first
      return true if around.is_a?(Prism::InstanceVariableWriteNode) || (around.is_a?(Prism::ArrayNode) && around.elements.size > 1)
      if around.is_a?(Prism::ArgumentsNode) && (call = above[1]).is_a?(Prism::CallNode) && call.name == :[]= && call.receiver.is_a?(Prism::CallNode) && call.receiver.name == :session
        return true
      end

      rest = above.drop_while { _1.is_a?(Prism::AssocNode) || _1.is_a?(Prism::HashNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ArgumentsNode) }
      call, statements = rest
      return false unless call.is_a?(Prism::CallNode) && !call.receiver.equal?(value) && statements.is_a?(Prism::StatementsNode) && !statements.body.last.equal?(call)

      on = call.receiver
      on.is_a?(Prism::ConstantReadNode) && !@every.match?(/\b#{on.name}\s*=(?!=)/) &&
        defining.fetch(on.name.to_s, []).none? { |_, path| @code.fetch(path, "").match?(/\b(?:fail|throw|abort|exit)\b|\braise\b(?! *$)/) }
    end
  end
end
