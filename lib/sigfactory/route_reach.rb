# frozen_string_literal: true
# rbs_inline: enabled

# Which reads of `params[:key]` in the application's controllers only run
# in a request whose route gives that key as a required path segment. A
# read stands for every route that reaches its method: as an action,
# through a filter, a helper method, a name in a class body, a hook that a
# library calls by name, a name that a view calls on its controller, or a
# call on self from a method that one of those reaches.
#
# Pure: the application's texts and what the booted application says of its
# routes in, the reads that hold out. It knows Prism and nothing of Steep,
# files, or Rails.

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  module RouteReach
    # The calls on params, or on the parameters of the request, that change
    # what a later read finds.
    WRITERS = %i[[]= merge! delete reverse_merge! deep_merge! update replace clear delete_if keep_if select! reject!
      transform_values! transform_keys! deep_transform_keys! extract! slice! except! compact! compact_blank! store
      params= path_parameters= parameters=].freeze #: Array[Symbol]
    REQUEST = %i[params parameters path_parameters request_parameters query_parameters].freeze #: Array[Symbol]
    # A call that runs a method whose name the text does not give.
    SENDS = %i[send public_send __send__].freeze #: Array[Symbol]
    # The others that take the name of a method that they run, or give.
    ASKS = %i[method public_method try try!].freeze #: Array[Symbol]
    DISPATCH = %i[process process_action dispatch instance_exec instance_eval class_exec class_eval].freeze #: Array[Symbol]
    FILTER = /\A(?:prepend_|append_|skip_)?(?:before|after|around)_action\z/ #: Regexp
    # Calls in a class body whose symbols name actions, not methods to run.
    ACTION_NAMES = %i[caches_page caches_action].freeze #: Array[Symbol]

    # What each class and module of the controllers' files holds, by its
    # full name: its methods and the names each calls, its reads and writes
    # of params, its filters, and the names its body hands to Rails.
    #: (Hash[String, String]) -> Hash[String, Hash[String, Hash[String, untyped]]]
    def self.summary(files)
      classes = {} #: Hash[String, Hash[String, untyped]]
      modules = {} #: Hash[String, Hash[String, untyped]]
      files.sort.each do |path, text|
        walk(Trees.parse(text).value, [], path, classes, modules)
      end
      { "classes" => classes, "modules" => modules }
    end

    # Whether any of the texts runs an action outside the router (`direct?`).
    #: (Hash[String, String]) -> bool
    def self.runs_actions?(files) = files.each_value.any? { direct?(Trees.parse(_1).value) }

    # Calls that run a controller's action with an env of the caller's own,
    # outside the router, whose path parameters may hold any value:
    # `Controller.action(:name)`, `Controller.dispatch(...)`, and `process`
    # or `dispatch` on a controller that the code makes with `new`. The
    # receiver is a constant as written; a call on another value names no
    # controller the text shows, and is read as some other class's method.
    DIRECT = %i[action dispatch].freeze #: Array[Symbol]
    DIRECT_ON_NEW = %i[process process_action dispatch].freeze #: Array[Symbol]

    #: (Prism::Node) -> bool
    def self.direct?(tree)
      constant = ->(node) { node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) }
      stack = [tree] #: Array[Prism::Node]
      while (current = stack.pop)
        if current.is_a?(Prism::CallNode)
          receiver = current.receiver
          return true if DIRECT.include?(current.name) && constant.(receiver)
          return true if DIRECT_ON_NEW.include?(current.name) && receiver.is_a?(Prism::CallNode) && receiver.name == :new &&
            constant.(receiver.receiver)
        end
        stack.concat(current.compact_child_nodes)
      end
      false
    end

    # Whether any of the texts changes the parameters of an object it was
    # handed, or may: a filter's object, a service, or a helper that holds
    # the controller or its request writes what the controller reads next,
    # from a file the reach does not follow. A name tells no class, so any
    # receiver that is not a constant counts.
    #: (Hash[String, String]) -> bool
    def self.changes_handed?(files)
      files.each_value.any? do |text|
        next false unless text.match?(/\bparams\b|\brequest\b|path_parameters|\\/)

        stack = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, Prism::Node?]]
        while (pair = stack.pop)
          current, parent = pair
          break true if handed_change?(current, parent)

          current.compact_child_nodes.each { stack << [_1, current] }
        end
      end
    end

    #: (Prism::Node, Prism::Node?) -> bool
    def self.handed_change?(node, parent)
      case node
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        handed?(node.receiver) && REBINDERS.include?(node.write_name.to_s)
      when Prism::CallTargetNode then handed?(node.receiver) && REBINDERS.include?(node.name.to_s)
      when Prism::CallNode
        return true if handed?(node.receiver) && (REBINDERS.include?(node.name.to_s) || (NAMERS.include?(node.name) && names_params?(node)))

        source = [node, node.receiver].find { params_of?(_1) || request_parameters?(_1) || request_call?(_1) }
        source = source.receiver if source.is_a?(Prism::CallNode) && request_parameters?(source)
        return false unless source.is_a?(Prism::CallNode) && handed?(source.receiver)

        !reached_as_read?(node, parent) || (WRITERS.include?(node.name) && !node.receiver.equal?(source.receiver))
      else false
      end
    end

    #: (Prism::Node, Array[String], String, Hash[String, Hash[String, untyped]], Hash[String, Hash[String, untyped]]) -> void
    def self.walk(node, nesting, path, classes, modules)
      case node
      when Prism::ClassNode
        name = [*nesting, node.constant_path.slice.delete_prefix("::")].join("::")
        entry = classes[name] ||= { "paths" => [], "methods" => {}, "reads" => [], "writes" => [], "filters" => [],
          "names" => [], "layouts" => [], "dynamic" => false } #: Hash[String, untyped]
        entry["paths"] |= [path]
        entry["layouts"] |= layouts_in(node.body)
        read_class(node, entry)
        inner(node.body, [*nesting, node.constant_path.slice.delete_prefix("::")], path, classes, modules)
      when Prism::ModuleNode
        name = [*nesting, node.constant_path.slice.delete_prefix("::")].join("::")
        entry = modules[name] ||= { "paths" => [], "methods" => {}, "reads" => [], "names" => [], "layouts" => [], "writes" => [], "dynamic" => false } #: Hash[String, untyped]
        entry["paths"] |= [path]
        entry["layouts"] |= layouts_in(node.body)
        statements(node.body).each do |statement|
          next if statement.is_a?(Prism::ClassNode) || statement.is_a?(Prism::ModuleNode)
          entry["names"] |= names_in(statement)
          entry["writes"] |= writes_in(statement)
          entry["dynamic"] ||= dynamic?(statement)
          read_module(statement, entry)
        end
        inner(node.body, [*nesting, node.constant_path.slice.delete_prefix("::")], path, classes, modules)
      else
        node.compact_child_nodes.each { walk(_1, nesting, path, classes, modules) }
      end
    end

    # The methods a statement of a module gives an object that includes it,
    # and the reads in it. A read outside such a method may run anywhere, so
    # it names no method and never holds.
    #: (Prism::Node, Hash[String, untyped]) -> void
    def self.read_module(statement, entry)
      name = statement.name.to_s if statement.is_a?(Prism::DefNode) && statement.receiver.nil?
      if name
        calls = [] #: Array[String]
        method = entry["methods"][name] ||= { "calls" => calls } #: Hash[String, untyped]
        method["calls"] |= names_in(statement)
      end
      [*reads(statement), *hand_ons(statement)].each { entry["reads"] << { "method" => name, "key" => _1, "line" => _2 } }
    end

    #: (Prism::Node?, Array[String], String, Hash[String, Hash[String, untyped]], Hash[String, Hash[String, untyped]]) -> void
    def self.inner(body, nesting, path, classes, modules)
      statements(body).each do |statement|
        walk(statement, nesting, path, classes, modules) if statement.is_a?(Prism::ClassNode) || statement.is_a?(Prism::ModuleNode)
      end
    end


    # The statements of a class or module body; a body with a rescue gives
    # none, so its class reads as one with no methods.
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.statements(body) = body.is_a?(Prism::StatementsNode) ? body.body : []

    # The names of the methods that a body has Rails call for the name of the
    # layout, which every render of a view asks, a render with no request
    # included.
    #: (Prism::Node?) -> Array[String]
    def self.layouts_in(body)
      nodes = [body].compact #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.flat_map { _1.is_a?(Prism::CallNode) && _1.name == :layout ? body_names(_1) : [] }.uniq
    end

    #: (Prism::ClassNode, Hash[String, untyped]) -> void
    def self.read_class(node, entry)
      private = false
      statements(node.body).each do |statement|
        # A block of the body runs on the controller for whatever its macro
        # says, and the reach follows defs alone, so a read there names no
        # method and never holds.
        unless statement.is_a?(Prism::DefNode) || statement.is_a?(Prism::ClassNode) || statement.is_a?(Prism::ModuleNode)
          [*reads(statement), *hand_ons(statement)].each { entry["reads"] << { "method" => nil, "key" => _1, "line" => _2 } }
        end
        case statement
        when Prism::DefNode
          # A method of the class's singleton runs outside a request's
          # instance, so its reads are of no controller's params.
          next if statement.receiver
          name = statement.name.to_s
          calls = [] #: Array[String]
          method = entry["methods"][name] ||= { "calls" => calls, "line" => statement.location.start_line, "private" => private } #: Hash[String, untyped]
          # A default value runs when the call leaves its argument out, as
          # a filter's call always does, so the parameters are read with
          # the body.
          [statement.parameters, statement.body].each do |part|
            method["calls"] |= names_in(part)
            entry["writes"] |= writes_in(part)
            entry["dynamic"] ||= dynamic?(part)
          end
          [*reads(statement), *hand_ons(statement)].each { entry["reads"] << { "method" => name, "key" => _1, "line" => _2 } }
        when Prism::CallNode
          if %i[private protected].include?(statement.name) && !statement.receiver && !statement.arguments
            private = true
          elsif statement.name == :public && !statement.receiver && !statement.arguments
            private = false
          elsif !statement.receiver && statement.name.match?(FILTER)
            filter(statement, entry)
          else
            entry["names"] |= body_names(statement)
          end
          entry["writes"] |= writes_in(statement)
          entry["dynamic"] ||= dynamic?(statement)
        else
          entry["names"] |= names_in(statement)
          entry["writes"] |= writes_in(statement)
          entry["dynamic"] ||= dynamic?(statement)
        end
      end
    end

    # A filter runs the methods it names, and the calls of its block, for
    # the actions its only: and except: leave; its other options, such as
    # if:, run for every action. A skip_ filter runs nothing, but what it
    # names may still run, so its names count as any filter's.
    #: (Prism::CallNode, Hash[String, untyped]) -> void
    def self.filter(call, entry)
      arguments = call.arguments&.arguments || []
      options = [] #: Array[Prism::AssocNode]
      arguments.each do |argument|
        next unless argument.is_a?(Prism::KeywordHashNode)

        argument.elements.each { options << _1 if _1.is_a?(Prism::AssocNode) }
      end
      by_key = {} #: Hash[String, Prism::Node]
      options.each do |pair|
        key = pair.key
        by_key[key.unescaped] = pair.value if key.is_a?(Prism::SymbolNode)
      end
      only = actions(by_key["only"])
      except = actions(by_key["except"])
      # An only: or except: that is no literal list of names leaves the
      # filter on every action.
      only = nil if by_key.key?("only") && only.nil?
      except = Array.new(0, "") if by_key.key?("except") && except.nil?
      run = arguments.reject { _1.is_a?(Prism::KeywordHashNode) }.flat_map { names_in(_1) }
      run |= names_in(call.block) if call.block.is_a?(Prism::BlockNode)
      run.each { entry["filters"] << [_1, only, except] }
      by_key.except("only", "except").each_value { entry["names"] |= names_in(_1) }
    end

    #: (Prism::Node?) -> Array[String]?
    def self.actions(node)
      items = node.is_a?(Prism::ArrayNode) ? node.elements : [node].compact
      names = items.map { literal(_1) }
      found = names.compact
      found.size == names.size && found.any? ? found : nil
    end

    # The names a call in a class body may run for any action.
    #: (Prism::CallNode) -> Array[String]
    def self.body_names(call)
      names = [] #: Array[String]
      stack = call.compact_child_nodes.dup
      action_names = ACTION_NAMES.include?(call.name)
      while (node = stack.pop)
        next if node.is_a?(Prism::AssocNode) && node.key.is_a?(Prism::SymbolNode) && %w[only except].include?(node.key.unescaped)
        names << node.unescaped if node.is_a?(Prism::SymbolNode) && !action_names
        names << node.unescaped if node.is_a?(Prism::StringNode) && !action_names && node.unescaped.match?(/\A[a-z_]\w*[?!]?\z/)
        names << node.name.to_s if node.is_a?(Prism::CallNode) && self_call?(node)
        stack.concat(node.compact_child_nodes)
      end
      names.uniq
    end

    # The names of the methods a node may call on self: each call with no
    # receiver or self as receiver, and each symbol, which `method(:name)`,
    # `send(:name)`, or a callback option may turn into a call.
    #: (Prism::Node?) -> Array[String]
    def self.names_in(node)
      return [] unless node
      names = [] #: Array[String]
      stack = [[node, false]] #: Array[[Prism::Node, bool]]
      while (pair = stack.pop)
        current, quiet = pair
        names << current.name.to_s if current.is_a?(Prism::CallNode) && self_call?(current)
        names << current.unescaped if current.is_a?(Prism::SymbolNode) && !quiet
        quiet = naming?(current) if current.is_a?(Prism::CallNode)
        # A key of a hash names no method: `redirect_to(show: 1)`.
        children = current.compact_child_nodes
        children -= [current.key] if current.is_a?(Prism::AssocNode) && current.key.is_a?(Prism::SymbolNode)
        stack.concat(children.map { [_1, quiet] })
      end
      names.uniq
    end

    # Calls whose symbols name a template, a status, a route, or a key of
    # params, and run no method: `render :show`, `head :ok`,
    # `redirect_to action: :index`, `params[:show]`. The calls in their
    # arguments still run.
    NAMING = %i[render render_to_string head redirect_to redirect_back respond_with url_for].freeze #: Array[Symbol]

    #: (Prism::CallNode) -> bool
    def self.naming?(call) = NAMING.include?(call.name) || call.name.end_with?("_path", "_url") ||
      (call.name == :[] && params_call?(call.receiver))

    #: (Prism::Node?) -> bool
    def self.self_call?(node)
      node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
    end

    #: (Prism::Node?) -> bool
    def self.params_call?(node)
      node.is_a?(Prism::CallNode) && node.name == :params && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) &&
        !node.arguments && !node.block
    end

    # Whether a call takes a writer or a reader of the params by its name.
    #: (Prism::CallNode) -> bool
    def self.names_params?(call) = (call.arguments&.arguments || []).any? { (REBINDERS + HANDLES).include?(literal(_1)) }

    # Whether a receiver is an object the text was handed, which may be the
    # controller: a block's parameter, a variable, or what a call gives, as
    # `itself` does. A constant is no controller.
    #: (Prism::Node?) -> bool
    def self.handed?(node)
      !node.nil? && !node.is_a?(Prism::SelfNode) && !constant?(node)
    end

    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The params of self or of an object the text was handed.
    #: (Prism::Node?) -> bool
    def self.params_of?(node)
      params_call?(node) || (node.is_a?(Prism::CallNode) && node.name == :params && handed?(node.receiver) && !node.arguments && !node.block &&
        !request_parameters?(node))
    end

    #: (Prism::Node?) -> String?
    def self.literal(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end

    # Each read of params[key] under a node, with its key (nil where the key
    # is no literal) and its line.
    #: (Prism::Node?) -> Array[[String?, Integer]]
    def self.reads(node)
      found = [] #: Array[[String?, Integer]]
      stack = [node].compact
      while (current = stack.pop)
        if current.is_a?(Prism::CallNode) && current.name == :[] && params_call?(current.receiver)
          arguments = current.arguments&.arguments || []
          key = arguments.one? ? literal(arguments.first) : nil
          found << [key, current.location.start_line]
        end
        stack.concat(current.compact_child_nodes)
      end
      found.sort_by(&:last)
    end

    # The key of a place that hands params itself on, as `find(params)` does:
    # whoever gets it may read any key there.
    ANY_KEY = "*" #: String

    # Each place under a node where params is no receiver, with its line.
    #: (Prism::Node?) -> Array[[String?, Integer]]
    def self.hand_ons(node)
      found = [] #: Array[[String?, Integer]]
      stack = [[node, nil]] #: Array[[Prism::Node?, Prism::Node?]]
      while (pair = stack.pop)
        current, parent = pair
        next unless current

        found << [ANY_KEY, current.location.start_line] if params_call?(current) && !receiver_of?(current, parent)
        current.compact_child_nodes.each { stack << [_1, current] }
      end
      found.sort_by(&:last)
    end

    # The rows of reads with a row for each of the keys in place of one that
    # hands params on.
    #: (Array[Hash[String, untyped]], Array[String]) -> Array[Hash[String, untyped]]
    def self.each_key(reads, keys) = reads.flat_map { |read| read.fetch("key") == ANY_KEY ? keys.map { read.merge("key" => _1, "handed" => true) } : [read] }

    # The keys that a text reads outside every def, where no reach says for
    # which action.
    #: (String) -> Array[String?]
    def self.loose_keys(text)
      return [] unless text.match?(/\bparams\b/)

      found = [] #: Array[String?]
      stack = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = stack.pop)
        next if node.is_a?(Prism::DefNode)

        if node.is_a?(Prism::CallNode) && node.name == :[] && params_call?(node.receiver)
          arguments = node.arguments&.arguments || []
          found << (arguments.one? ? literal(arguments.first) : nil)
        end
        stack.concat(node.compact_child_nodes)
      end
      found.uniq
    end

    # The keys that a text reads on the params of another object, as
    # `controller.params[:id]` does: the object may be any controller, in
    # any action. nil is a key that is no literal. A request answers
    # `params` with a hash of its own.
    #: (String) -> Array[String?]
    def self.outside_keys(text)
      return [] unless text.match?(/\.\s*params\b/)

      found = [] #: Array[String?]
      stack = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = stack.pop)
        if node.is_a?(Prism::CallNode) && node.name == :[]
          held = node.receiver
          if held.is_a?(Prism::CallNode) && held.name == :params && held.receiver && !params_call?(held) && !request_call?(held.receiver)
            arguments = node.arguments&.arguments || []
            found << (arguments.one? ? literal(arguments.first) : nil)
          end
        end
        stack.concat(node.compact_child_nodes)
      end
      found.uniq
    end

    # The keys a node writes on params, or "*" for a write of any key: an
    # assignment to params or to the request's parameters, a call that
    # changes them, and any way to them that is not on the list below. The
    # list is of shapes whose run is known not to write the parameters a
    # later read finds, so a shape nobody looked at, such as a local that
    # holds params or the request's env, counts as a write.
    #: (Prism::Node?) -> Array[String]
    def self.writes_in(node)
      written = [] #: Array[String]
      stack = [[node, nil]] #: Array[[Prism::Node?, Prism::Node?]]
      while (pair = stack.pop)
        current, parent = pair
        next unless current

        written << "*" if rebinds?(current)
        if current.is_a?(Prism::CallNode)
          if current.name == :[]= && params_of?(current.receiver)
            key = literal(current.arguments&.arguments&.first)
            written << (key || "*")
          elsif current.name == :params= && !constant?(current.receiver)
            written << "*"
          elsif WRITERS.include?(current.name) && (params_of?(current.receiver) || request_parameters?(current.receiver))
            written << "*"
          elsif !reached_as_read?(current, parent)
            written << "*"
          end
        end
        current.compact_child_nodes.each { stack << [_1, current] }
      end
      written.uniq
    end

    # Calls on params that read it or give a new object, never params
    # itself (as `permit!` and `presence` do) nor the hash under it.
    PARAMS_READS = %i[[] require permit expect fetch key? has_key? include? member? dig to_unsafe_h to_unsafe_hash
      to_h to_hash slice except without merge reverse_merge with_defaults permitted? empty? any? keys values
      each each_pair each_value each_key values_at extract_value to_query to_param blank? present? nil?
      inspect to_s as_json].freeze #: Array[Symbol]
    # The same for the hashes the request hands out, whose to_h is itself.
    HASH_READS = %i[[] fetch key? has_key? include? member? dig slice except merge reverse_merge with_defaults
      empty? any? keys values each each_pair each_value each_key values_at to_query to_param blank? present?
      nil? inspect to_s as_json].freeze #: Array[Symbol]
    # The request's query and body parameters: Action Dispatch merges the
    # path parameters over them (Http::Parameters#parameters), so whatever
    # is done to them gives no value to a key that is a path segment.
    QUERY_AND_BODY = %i[query_parameters request_parameters].freeze #: Array[Symbol]
    # The calls on the request that reach its env, where Action Dispatch
    # keeps the path parameters ("action_dispatch.request.path_parameters")
    # and the parameters params is built from: `headers` reads and writes
    # env by a key that is not a header's name as it is.
    ENV_HANDLES = %i[env headers].freeze #: Array[Symbol]
    HEADER_CALLS = %i[get_header fetch_header has_header? key? set_header add_header delete_header].freeze #: Array[Symbol]
    ENV_CALLS = %i[[] []= fetch key? has_key? include?].freeze #: Array[Symbol]

    # The writers that give a controller other params: its own, its
    # request's, and the one that gives it another request.
    REBINDERS = %w[params= request= set_request! path_parameters=].freeze #: Array[String]
    # The variables a controller keeps them in, which hand out the same objects.
    VARIABLES = %w[@_params @_request].freeze #: Array[String]
    # The readers that hand out the params a write can then change.
    HANDLES = %w[params request parameters path_parameters].freeze #: Array[String]
    # The calls that reach a method by the name they are given.
    NAMERS = %i[alias_method instance_method public_instance_method method public_method send public_send __send__
                delegate].freeze #: Array[Symbol]

    # Whether the node gives the controller other params, or gives one of
    # these methods another name, which the reads here would not know: an
    # assignment through self in any form, a writer's name as a symbol or a
    # string, or a reader's name where a call or an alias takes it.
    #: (Prism::Node) -> bool
    def self.rebinds?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then (REBINDERS + VARIABLES).include?(node.unescaped)
      when Prism::InstanceVariableReadNode then VARIABLES.include?(node.name.to_s)
      when Prism::AliasMethodNode then HANDLES.include?(literal(node.old_name))
      when Prism::CallTargetNode then REBINDERS.include?(node.name.to_s)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then REBINDERS.include?(node.write_name.to_s)
      when Prism::CallNode
        return true if REBINDERS.include?(node.name.to_s) && (node.name != :params= || !constant?(node.receiver))

        NAMERS.include?(node.name) && (node.arguments&.arguments || []).any? { HANDLES.include?(literal(_1)) }
      else false
      end
    end

    # Whether a call that leads to the parameters is used only on the list
    # of `writes_in`: params or the request's parameters as the receiver of
    # a read or of a writer that `writes_in` counts itself, the request as the receiver of any other call, and the
    # request's env only through a literal key outside Action Dispatch's.
    # A call that leads nowhere near them is read as harmless.
    #: (Prism::CallNode, Prism::Node?) -> bool
    def self.reached_as_read?(call, parent)
      if params_of?(call)
        # A write through a call on params itself is counted where it is.
        receiver_of?(call, parent) && (PARAMS_READS + WRITERS).include?(parent_name(parent))
      elsif request_parameters?(call) && QUERY_AND_BODY.include?(call.name)
        true
      elsif request_parameters?(call)
        reads = %i[params parameters].include?(call.name) ? PARAMS_READS : HASH_READS
        receiver_of?(call, parent) && (reads + WRITERS).include?(parent_name(parent))
      elsif request_call?(call)
        receiver_of?(call, parent)
      elsif request_call?(call.receiver) && ENV_HANDLES.include?(call.name)
        receiver_of?(call, parent) && ENV_CALLS.include?(parent_name(parent)) && outside_action_dispatch?(parent)
      elsif request_call?(call.receiver) && HEADER_CALLS.include?(call.name)
        outside_action_dispatch?(call)
      else
        true
      end
    end

    #: (Prism::Node?) -> bool
    def self.request_call?(node)
      node.is_a?(Prism::CallNode) && node.name == :request && !constant?(node.receiver) && !node.arguments && !node.block
    end

    #: (Prism::Node, Prism::Node?) -> bool
    def self.receiver_of?(node, parent) = parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)

    #: (Prism::Node?) -> Symbol?
    def self.parent_name(parent) = parent.is_a?(Prism::CallNode) ? parent.name : nil

    # Whether a call's first argument is a literal key of env that is not
    # one of Action Dispatch's own.
    #: (Prism::Node?) -> bool
    def self.outside_action_dispatch?(call)
      return false unless call.is_a?(Prism::CallNode)

      key = call.arguments&.arguments&.first
      key.is_a?(Prism::StringNode) && !key.unescaped.start_with?("action_dispatch.")
    end

    #: (Prism::Node?) -> bool
    def self.request_parameters?(node)
      node.is_a?(Prism::CallNode) && REQUEST.include?(node.name) && node.receiver.is_a?(Prism::CallNode) &&
        node.receiver.name == :request
    end

    # Whether a node calls a method whose name its text does not give.
    #: (Prism::Node?) -> bool
    def self.dynamic?(node)
      stack = [node].compact
      while (current = stack.pop)
        # A send on another object runs that object's method, not one of
        # the controller's.
        if current.is_a?(Prism::CallNode) && self_call?(current)
          return true if DISPATCH.include?(current.name)
          if SENDS.include?(current.name) || ASKS.include?(current.name)
            first = current.arguments&.arguments&.first
            # `try { ... }` runs its block and no method by a name.
            return true unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) || (first.nil? && current.block.is_a?(Prism::BlockNode))
          end
        end
        stack.concat(current.compact_child_nodes)
      end
      false
    end

    # The tags of an ERB template, as Erubi reads them, and a word that a
    # text has to hold to reach the params: a name that `writes_in` knows,
    # or a backslash, which may spell one.
    ERB_TAG = /<%(={1,2}|-|\#|%|\|)?(.*?)([-=])?%>/m #: Regexp
    PARAMS_WORD = /params|parameters|request|\\/ #: Regexp
    # The handlers whose template is Ruby text as it is.
    RUBY_TEMPLATES = %w[.rb .ruby .builder .jbuilder].freeze #: Array[String]

    # Whether a view or a helper, whose params are the controller's own
    # object, uses them in any way but the reads that `writes_in` lists.
    # A text that is not read as Ruby, as a template of another handler,
    # may write them wherever it names them.
    #: (String, String) -> bool
    def self.view_writes?(path, text)
      return true if path.end_with?(".erb") && inline_writes?(erb_code(text))
      return true if path.end_with?(*RUBY_TEMPLATES) && inline_writes?(text)
      return false unless text.match?(PARAMS_WORD)
      return ruby_writes?(text) if RUBY_TEMPLATES.include?(File.extname(path))
      return true unless File.extname(path) == ".erb"

      ruby_writes?(erb_code(text))
    end

    # The Ruby in the tags of an ERB template, one tag a line, in a method
    # as Action View runs it, so a yield may stand in it. The text between
    # them is no Ruby, and neither is a comment or a tag that Erubi writes
    # out as it is.
    #: (String) -> String
    def self.erb_code(text)
      code = text.scan(ERB_TAG).filter_map { |mark, code, _| code unless %w[# %].include?(mark) }
      "def template\n#{code.join("\n")}\nend"
    end

    #: (String) -> bool
    def self.ruby_writes?(code)
      return false unless code.match?(PARAMS_WORD)

      result = Trees.parse(code)
      !result.success? || !writes_in(result.value).empty?
    end

    # Whether a text may render a template that it gives as a text, which
    # may write params as any view may. Such a template is named by the
    # option `inline`, and options travel: through a hash, a splat, a
    # method, or a key in a variable. The handler that reads the template
    # can change while the app runs, so no text of one is trusted either.
    # The word as a symbol or a string counts wherever it stands, but as
    # `disposition:` of a call of send_file or send_data on self in one of
    # the classes and modules named `senders`, whose methods of those names
    # are Rails' own.
    #: (String, ?senders: Array[String]) -> bool
    def self.inline_writes?(text, senders: [])
      return false unless text.match?(/inline|\\/)

      result = Trees.parse(text)
      return true unless result.success?

      stack = [[result.value, nil]] #: Array[[Prism::Node, String?]]
      while (entry = stack.pop)
        node, owner = entry
        return true if literal(node) == "inline"

        inner = owner
        case node
        when Prism::ClassNode, Prism::ModuleNode then inner = owner == "" ? "" : [owner, node.constant_path.slice.delete_prefix("::")].compact.join("::")
        # Another self may run the block of such a call.
        when Prism::SingletonClassNode then inner = ""
        when Prism::CallNode
          inner = "" if node.name.end_with?("_eval", "_exec") || %i[new define].include?(node.name)
        end
        skipped = node.is_a?(Prism::CallNode) && node.receiver.nil? && SENDERS.include?(node.name.to_s) && senders.include?(owner) ? dispositions(node) : [] #: Array[Prism::Node]
        node.compact_child_nodes.each do |child|
          next stack << [child, inner] unless child.is_a?(Prism::ArgumentsNode) && skipped.any?

          child.arguments.each do |argument|
            parts = argument.is_a?(Prism::KeywordHashNode) ? argument.elements : [argument]
            parts.each { stack << [_1, inner] unless skipped.include?(_1) }
          end
        end
      end
      false
    end
    SENDERS = %w[send_file send_data].freeze #: Array[String]

    # The `disposition: :inline` of a call's own keywords.
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.dispositions(call)
      last = call.arguments&.arguments&.last
      return [] unless last.is_a?(Prism::KeywordHashNode)

      last.elements.select { _1.is_a?(Prism::AssocNode) && literal(_1.key) == "disposition" && literal(_1.value) == "inline" }
    end

    # Whether a text may give send_file or send_data another body: it
    # defines a method of the name, or spells the name.
    #: (String) -> bool
    def self.redefines_sending?(text)
      return false unless text.match?(/send_file|send_data|\\/)

      stack = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = stack.pop)
        return true if SENDERS.include?(literal(node)) || (node.is_a?(Prism::DefNode) && SENDERS.include?(node.name.to_s))

        stack.concat(node.compact_child_nodes)
      end
      false
    end

    # What a text names to change which handler reads a template, or how
    # the handler of ERB does.
    HANDLER_CHANGE = /template_handler|erb_implementation|Handlers::ERB|erb_trim_mode/ #: Regexp

    # The names that a view or a helper calls on its controller, whether one
    # calls one whose name its text does not give, and whether one changes params.
    #: (Hash[String, String]) -> Hash[String, untyped]
    def self.controller_calls(texts)
      names = [] #: Array[String]
      dynamic = writes = false
      texts.each do |path, text|
        writes ||= view_writes?(path, text)
        text.scan(/\bcontroller\s*\.\s*([a-z_]\w*[?!]?)/) { names << Regexp.last_match(1).to_s }
        dynamic ||= text.match?(/\bcontroller\s*\.\s*(?:send|public_send|__send__|method|instance_exec|instance_eval)\b/)
      end
      { "names" => names.uniq.sort, "dynamic" => dynamic, "writes" => writes }
    end

    # The reads of each class with the reason each one does not hold, nil
    # where it holds, and the routes that reach it. `observed` is what the
    # conformance saw: the routes, each dispatched class with the classes
    # and modules of the application among its ancestors, the hooks, and
    # the key params wrapping writes.
    #: (Hash[String, Hash[String, Hash[String, untyped]]], Hash[String, untyped], Hash[String, untyped], ?direct: bool, ?handed: bool) -> Hash[String, Array[Hash[String, untyped]]]
    def self.held(summary, observed, views, direct: false, handed: false)
      classes = summary.fetch("classes")
      modules = summary.fetch("modules")
      dispatched = observed.fetch("classes")
      routes = observed.fetch("routes")
      hooks = observed.fetch("hooks")
      chain = ->(klass) { dispatched.fetch(klass).fetch("ancestors") }
      defines = ->(klass, name) { chain.(klass).find { classes.dig(_1, "methods", name) } }
      routed = Hash.new { |hash, key| hash[key] = [] }
      routes.each { routed[_1.fetch("class")] |= [_1.fetch("action")] }
      reach = Hash.new { |hash, key| hash[key] = [] }
      grown = false
      add = lambda do |owner, name, reachers|
        key = [owner, name]
        before = reach[key].size
        reach[key] |= reachers
        grown ||= reach[key].size != before
      end
      # What every action of a dispatched class may run, besides the action
      # itself: the names a body, a module, a hook, or a view hands on.
      dispatched.each do |klass, facts|
        actions = routed[klass].map { [klass, _1] }
        names = views.fetch("names").dup #: Array[String]
        chain.(klass).each do |owner|
          entry = classes[owner]
          names |= entry["names"] if entry
          names |= hooks.fetch(owner, nil) || []
        end
        facts.fetch("modules").each { names |= modules.dig(_1, "names") || [] }
        names.each do |name|
          owner = defines.(klass, name)
          add.(owner, name, actions) if owner
        end
        routed[klass].each do |action|
          owner = defines.(klass, action)
          if owner
            add.(owner, action, [[klass, action]])
          else
            # An action the class does not define runs action_missing or
            # method_missing where the application defines one.
            %w[action_missing method_missing].each do |name|
              found = defines.(klass, name)
              add.(found, name, [[klass, action]]) if found
            end
          end
        end
        chain.(klass).each do |owner|
          (classes.dig(owner, "filters") || []).each do |name, only, except|
            ran = routed[klass].select { |action| (only.nil? || only.include?(action)) && (except.nil? || !except.include?(action)) }
            found = defines.(klass, name)
            add.(found, name, ran.map { [klass, _1] }) if found
          end
        end
      end
      loop do
        grown = false
        reach.keys.each do |(owner, name)|
          callees = classes.dig(owner, "methods", name, "calls") || []
          reach[[owner, name]].group_by(&:first).each do |klass, reachers|
            callees.each do |callee|
              found = defines.(klass, callee)
              add.(found, callee, reachers) if found
            end
          end
        end
        break unless grown
      end
      apart = unrouted(summary, observed, views)
      by_action = routes.group_by { [_1.fetch("class"), _1.fetch("action")] }
      everywhere = if direct then "the application's code runs an action outside the router"
                   elsif handed then "the application's code may change the parameters of an object it was handed"
                   else everywhere(observed, views)
                   end
      spelled = [*classes.values, *modules.values].flat_map { |entry| entry.fetch("reads").filter_map { _1.fetch("key") } }.uniq - [ANY_KEY]
      result = {} #: Hash[String, Array[Hash[String, untyped]]]
      classes.each do |owner, entry|
        next if entry.fetch("reads").empty?
        result[owner] = each_key(entry.fetch("reads"), spelled).filter_map do |read|
          key = read.fetch("key")
          reachers = reach[[owner, read.fetch("method")]].sort
          met = reachers.flat_map { by_action.fetch(_1, nil) || [] }
          # What keeps the read wide whatever its routes give, apart from
          # what its routes give.
          block = everywhere || (key.nil? ? "the key is no literal" : blocked(reachers, key, dispatched, classes, modules))
          missing = met.find { !_1.fetch("required").include?(key) }
          reason = block ||
            if read.fetch("method").nil? then "it stands in no method of #{owner}"
            elsif reachers.empty? then "no route reaches #{read.fetch('method')}"
            elsif missing then "#{missing.fetch('class')}##{missing.fetch('action')} has a route with no :#{key} segment"
            elsif apart.include?([owner, read.fetch("method")]) then "a view may run #{read.fetch('method')}, and a view can be rendered with no request"
            end
          next if read["handed"] && reason.nil?

          read.merge("reason" => reason, "cleared" => block.nil?, "routes" => met.map { _1.fetch("required") }.uniq.sort)
        end
      end
      # A block of a module's body, as one of `included`, runs on the class
      # that includes the module.
      no_reads = [] #: Array[Hash[String, untyped]]
      no_routes = [] #: Array[Array[String]]
      dispatched.each do |klass, facts|
        loose = facts.fetch("modules").flat_map { |name| each_key(modules.dig(name, "reads") || no_reads, spelled).select { _1.fetch("method").nil? }.map { _1.merge("reason" => "it stands in no method of #{name}", "cleared" => false, "routes" => no_routes) } }
        chain.(klass).each { |owner| result[owner] = (result[owner] || []) | loose if classes.key?(owner) } if loose.any?
      end
      result.merge(held_in_modules(summary, observed, views, everywhere, spelled))
    end

    # The reads in the modules that controllers include, as `held` gives
    # those of the classes. Any action of a controller that includes the
    # module may run its methods, so a read holds only where every route of
    # every such controller gives the key. A method that nothing but callbacks
    # runs (`observed["by_callback"]`) asks only the routes of the actions
    # that they run for. `observed` names the modules that
    # nothing but controllers holds ("shared"), with the methods that a
    # library may call by name; a read in any other module is left out.
    #: (Hash[String, Hash[String, Hash[String, untyped]]], Hash[String, untyped], Hash[String, untyped], String?, Array[String]) -> Hash[String, Array[Hash[String, untyped]]]
    def self.held_in_modules(summary, observed, views, everywhere, spelled)
      shared = observed["shared"] or return {}
      classes = summary.fetch("classes")
      modules = summary.fetch("modules")
      dispatched = observed.fetch("classes")
      viewed = viewed_in_modules(summary, observed, views)
      modules.select { |name, entry| shared.key?(name) && entry.fetch("reads").any? }.to_h do |name, entry|
        holders = dispatched.keys.select { dispatched.fetch(_1).fetch("modules").include?(name) }
        every = observed.fetch("routes").select { holders.include?(_1.fetch("class")) }
        rows = each_key(entry.fetch("reads"), spelled).filter_map do |read|
          key, method = read.values_at("key", "method")
          routes = every #: Array[Hash[String, untyped]]
          routes = every.select { ran?(dispatched.fetch(_1.fetch("class")), method, _1.fetch("action")) } if (observed["by_callback"] || []).include?(method)
          missing = routes.find { !_1.fetch("required").include?(key) }
          reason = everywhere ||
            if key.nil? then "the key is no literal"
            elsif method.nil? then "it stands in no method of #{name}"
            elsif routes.empty? then every.empty? ? "no route reaches #{name}" : "no route reaches #{method}"
            elsif (block = blocked(holders.map { [_1, method] }, key, dispatched, classes, modules)) then block
            elsif missing then "#{missing.fetch('class')}##{missing.fetch('action')} has a route with no :#{key} segment"
            elsif viewed.include?([name, method]) then "a view may run #{method}, and a view can be rendered with no request"
            elsif shared.fetch(name).include?(method) then "a library may call #{method} by its name"
            end
          next if read["handed"] && reason.nil?

          read.merge("reason" => reason, "cleared" => false, "routes" => routes.map { _1.fetch("required") }.uniq.sort)
        end
        [name, rows]
      end
    end

    # Whether a callback of the dispatched class runs the method for the action.
    #: (Hash[String, untyped], String, String) -> bool
    def self.ran?(facts, method, action)
      facts.fetch("callbacks").any? { |name, only, except| name == method && (only.nil? || only.include?(action)) && !except.include?(action) }
    end

    # The macros that give a callback the name of the method it runs.
    CALLBACKS = %i[before_action prepend_before_action append_before_action after_action prepend_after_action append_after_action
                   around_action prepend_around_action append_around_action skip_before_action skip_after_action skip_around_action].freeze #: Array[Symbol]

    # The macros above and the two of Active Support that they stand on.
    MACROS = [*CALLBACKS, :set_callback, :skip_callback].freeze #: Array[Symbol]

    # A spelling count cannot exclude a second invocation through an
    # alias, an escaped string passed to send, a captured method, or a
    # deferred send. Consuming an enumerator can call a private method
    # even when that method never yields.
    # Keep the single-definition rule for controllers with such calls.
    #: (String) -> bool
    def self.indirect_callback?(text)
      tree = Trees.parse(text)
      return true unless tree.success?

      # A relay handed the controller can run its private methods too.
      # Reading self.class alone passes only the class to the caller.
      nodes = [[tree.value, nil]] #: Array[[Prism::Node, Prism::Node?]]
      nodes.any? do |node, parent|
        node.compact_child_nodes.each { nodes << [_1, node] }
        case node
        when Prism::SelfNode then !receiver_of?(node, parent) || parent_name(parent) != :class
        when Prism::AliasMethodNode then true
        when Prism::CallNode
          (self_call?(node) && %i[itself tap then yield_self presence presence_in dup clone freeze].include?(node.name)) ||
            SENDS.include?(node.name) || DISPATCH.include?(node.name) ||
            %i[send_action to_enum enum_for inject reduce eval binding module_eval module_exec
               method instance_method singleton_method define_method define_singleton_method alias_method
               bind bind_call set_callback skip_callback run_callbacks].include?(node.name)
        else false
        end
      end
    end

    # Which of the names nothing but a callback runs: over all the texts, the
    # word stands only in its def and as a symbol straight among
    # the arguments of a macro of callbacks, and nowhere else, a comment or a
    # page included. The actions come from the booted app, which runs in one
    # environment, so each of those calls stands straight in the body of a
    # class or a module, or in an `included` block, and writes its actions
    # out: no condition around it and no name in it says another thing in
    # production. A macro of the app that takes a computed name may name any
    # method. `others` are the texts of libraries and views, where the word is
    # asked for alone. A method that no callback names is not one of them: it
    # asks the routes of every action, as any other method does.
    # Separate private callbacks may share their spelling. The caller
    # checks their owners and supplies the number of disjoint definitions.
    #: (Array[String], Array[String], ?Array[String], ?separate: Hash[String, Integer]) -> Array[String]
    def self.by_callback(names, own, others = [], separate: {})
      return [] if names.none?

      # An enumerator in another file may receive the controller from a
      # filter or from a view. Its selector need not spell the callback.
      if !separate.empty? && [*own, *others].any? { _1.match?(/\b(?:to_enum|enum_for|send_action|controller_instance|bind_call)\b/) }
        separate = {} #: Hash[String, Integer]
      end

      macros = /\b(?:#{MACROS.join("|")})\b/
      given = own.grep(macros).map { Trees.parse(_1) }
      return [] if given.any? { |result| !result.success? || computed_macro?(result.value) }

      names.select do |name|
        word = /(?<!\w)#{Regexp.escape(name)}(?!\w)/
        defs = 0
        named = 0
        [*own, *others].all? do |text|
          count = text.scan(word).size
          next true if count.zero?

          result = Trees.parse(text)
          next false unless result.success?

          nodes = [[result.value, true]] #: Array[[Prism::Node, bool]]
          nodes.each do |node, plain|
            inner = plain && bare_body?(node)
            nodes.concat(node.compact_child_nodes.map { [_1, inner] })
            case node
            when Prism::DefNode
              next unless node.name.to_s == name

              defs += 1
              count -= 1
            when Prism::CallNode
              next unless plain && node.receiver.nil? && CALLBACKS.include?(node.name) && written_out?(node)

              here = (node.arguments&.arguments || []).count { _1.is_a?(Prism::SymbolNode) && _1.unescaped == name }
              named += here
              count -= here
            end
          end
          count.zero? && defs <= separate.fetch(name, 1)
        end && named.positive?
      end
    end

    # Whether what stands straight in the node runs once wherever the file is
    # loaded: the body of a class or a module, or an `included` block.
    #: (Prism::Node) -> bool
    def self.bare_body?(node)
      case node
      when Prism::ProgramNode, Prism::StatementsNode, Prism::ClassNode, Prism::ModuleNode, Prism::BlockNode then true
      when Prism::CallNode then node.receiver.nil? && node.name == :included && node.arguments.nil? && node.block.is_a?(Prism::BlockNode)
      else false
      end
    end

    # Whether the call of a macro writes its actions out. `if:` and `unless:`
    # only take runs away, so their values may be any.
    #: (Prism::CallNode) -> bool
    def self.written_out?(call)
      options = call.arguments&.arguments&.last
      return true unless options.is_a?(Prism::KeywordHashNode)

      options.elements.all? do |pair|
        next false unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)
        next true if %w[if unless].include?(key.unescaped)
        next false unless %w[only except raise].include?(key.unescaped)

        value = pair.value
        (value.is_a?(Prism::ArrayNode) ? value.elements : [value]).all? do |each|
          each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) || each.is_a?(Prism::TrueNode) || each.is_a?(Prism::FalseNode)
        end
      end
    end

    # Whether a macro of callbacks takes a value whose name the text does not
    # show, or its own name is handed on, as `send(:before_action, name)` does.
    #: (Prism::Node) -> bool
    def self.computed_macro?(root)
      nodes = [root] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::SymbolNode, Prism::StringNode then MACROS.include?(node.unescaped.to_sym)
        when Prism::CallNode
          MACROS.include?(node.name) && (node.arguments&.arguments || []).any? do |given|
            case given
            when Prism::SymbolNode, Prism::StringNode, Prism::LambdaNode, Prism::KeywordHashNode, Prism::ConstantReadNode, Prism::ConstantPathNode then false
            when Prism::CallNode then !(given.receiver.nil? && %i[proc lambda].include?(given.name))
            else true
            end
          end
        else false
        end
      end
    end

    # The methods of modules that a view may run, as `unrouted` gives those
    # of the classes: by a name that a view, a helper, a layout, or a hook
    # calls, or through a method that one of them reaches.
    #: (Hash[String, Hash[String, Hash[String, untyped]]], Hash[String, untyped], Hash[String, untyped]) -> Set[[String, String]]
    def self.viewed_in_modules(summary, observed, views)
      classes = summary.fetch("classes")
      modules = summary.fetch("modules")
      none = [] #: Array[String]
      found = Set.new #: Set[[String, String]]
      observed.fetch("classes").each_value do |facts|
        chain, mixed = facts.values_at("ancestors", "modules") #: [Array[String], Array[String]]
        hooks = chain.flat_map { observed.fetch("hooks").fetch(_1, nil) || none } - RUN_BY_REQUEST
        layouts = chain.flat_map { classes.dig(_1, "layouts") || none } + mixed.flat_map { modules.dig(_1, "layouts") || none }
        names = views.fetch("names") + (facts["helpers"] || none) + layouts + hooks #: Array[String]
        seen = Set.new #: Set[String]
        while (name = names.pop)
          next unless seen.add?(name)

          names.concat(chain.flat_map { classes.dig(_1, "methods", name, "calls") || none })
          mixed.each do |one|
            method = modules.dig(one, "methods", name) or next
            found << [one, name]
            names.concat(method.fetch("calls"))
          end
        end
      end
      found
    end

    # Whether a text names the module in another place than its own
    # definition and an `include` that stands straight in the body of a class or
    # a module which holds the module in the booted app too, so an object
    # that no route reached may hold its methods. An `include` in a block, as
    # that of RSpec's anonymous controller, or of a class that only a test
    # loads may be on any object. The last name of a path stands for the
    # whole of it.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) { (String) -> bool } -> bool
    def self.handed_module?(text, name, &holds)
      last = name.split("::").last.to_s
      return false unless text.match?(/\b#{Regexp.escape(last)}\b/)

      known = Set.new.compare_by_identity #: Set[Prism::Node]
      tree = Trees.parse(text).value
      included_in(tree, []).each { |path, arguments| known.merge(arguments) if holds.call(path) }
      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        case node
        when Prism::ModuleNode then known << node.constant_path
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          next true if node.name.to_s == last && !known.include?(node)
        when Prism::StringNode, Prism::SymbolNode, Prism::XStringNode
          next true if node.unescaped.scrub.match?(/\b#{Regexp.escape(last)}\b/)
        end
        nodes.concat(node.compact_child_nodes)
        false
      end
    end

    # What each `include` straight in the body of a class or a module takes,
    # with the path of the class or module.
    # @rbs tree: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[[String, Array[Prism::Node]]]
    def self.included_in(tree, nesting)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements : (tree.body if tree.is_a?(Prism::ClassNode) || tree.is_a?(Prism::ModuleNode))
      return [] unless body

      body.compact_child_nodes.flat_map do |node| #$ [String, Array[Prism::Node]]
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          path.is_a?(Prism::ConstantReadNode) || path.is_a?(Prism::ConstantPathNode) ? included_in(node, [*nesting, path.slice]) : []
        when Prism::CallNode
          next [] unless node.name == :include && node.receiver.nil? && !nesting.empty?

          row = [nesting.join("::"), node.arguments&.arguments || []] #: [String, Array[Prism::Node]]
          [row]
        else []
        end
      end
    end

    # The methods of the controllers that a view may run, each with its
    # class: `GoodsController.render(:show)` and a broadcast render a view
    # with a controller that no route reached, whose parameters are empty.
    # The view runs what `helper_method` names and what it calls on its
    # controller, and the render itself asks for the layout and runs the
    # methods that a library calls by name.
    #: (Hash[String, Hash[String, Hash[String, untyped]]], Hash[String, untyped], Hash[String, untyped]) -> Set[[String, String]]
    def self.unrouted(summary, observed, views)
      classes = summary.fetch("classes")
      found = Set.new #: Set[[String, String]]
      none = [] #: Array[String]
      observed.fetch("classes").each_value do |facts|
        chain = facts.fetch("ancestors") #: Array[String]
        hooks = chain.flat_map { observed.fetch("hooks").fetch(_1, nil) || [] } - RUN_BY_REQUEST
        layouts = chain.flat_map { classes.dig(_1, "layouts") || [] } + facts.fetch("modules").flat_map { summary.dig("modules", _1, "layouts") || [] }
        names = views.fetch("names") + (facts["helpers"] || none) + layouts + hooks #: Array[String]
        seen = Set.new #: Set[String]
        while (name = names.pop)
          next unless seen.add?(name)

          owners = chain.select { classes.dig(_1, "methods", name) }
          owners.each { found << [_1, name] }
          names.concat(owners.flat_map { classes.dig(_1, "methods", name, "calls") || [] })
        end
      end
      found
    end
    # What Rails calls by name only for the action of a request.
    RUN_BY_REQUEST = %w[process process_action dispatch send_action].freeze #: Array[String]

    # Whether the def on the line of the text hands the action on as it came:
    # it calls `super` with what it was given alone, and writes no argument.
    #: (String, Integer) -> bool
    def self.hands_action_on?(text, line)
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        return passes_on?(node) if node.is_a?(Prism::DefNode) && node.location.start_line == line

        nodes.concat(node.compact_child_nodes)
      end
      false
    end

    #: (Prism::DefNode) -> bool
    def self.passes_on?(definition)
      given = definition.locals.first((definition.parameters&.compact_child_nodes || []).size)
      inner = [definition.body].compact #: Array[Prism::Node]
      inner.each { |node| inner.concat(node.compact_child_nodes) }
      inner.any?(Prism::ForwardingSuperNode) && inner.none? do |node|
        case node
        when Prism::SuperNode, Prism::DefNode then true
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
          given.include?(node.name)
        when Prism::CallNode
          # `name.replace("show")` changes the text it was given.
          RUN_BY_REQUEST.include?(node.name.to_s) || (node.receiver.is_a?(Prism::LocalVariableReadNode) && given.include?(node.receiver.name))
        else false
        end
      end
    end

    # The reason no read holds in this application, or nil.
    #: (Hash[String, untyped], Hash[String, untyped]) -> String?
    def self.everywhere(observed, views)
      if observed.fetch("dynamic") then "a route takes its controller or its action from the path"
      elsif observed.fetch("blocks").positive? then "a route runs a block or a Rack application that may run a controller"
      elsif (place = observed.fetch("classes").each_value.filter_map { _1["acts"] }.first) then "#{place} may run another action than the route's"
      elsif views["writes"] then "a view or a helper changes params"
      elsif views.fetch("dynamic") then "a view calls its controller by a name its text does not give"
      end
    end

    # The reason a read in a method that these actions reach does not hold
    # whatever the routes, or nil: something on the way writes params, runs
    # a name it does not give, or wraps the key.
    #: (Array[[String, String]], String, Hash[String, Hash[String, untyped]], Hash[String, Hash[String, untyped]], Hash[String, Hash[String, untyped]]) -> String?
    def self.blocked(reachers, key, dispatched, classes, modules)
      reachers.map(&:first).uniq.each do |klass|
        facts = dispatched.fetch(klass)
        return "#{klass} wraps the parameters in :#{key}" if facts["wrapper"] == key
        facts.fetch("ancestors").each do |owner|
          entry = classes[owner] or next
          return "#{owner} writes params" if entry.fetch("writes").include?("*") || entry.fetch("writes").include?(key)
          return "#{owner} calls a method by a name its text does not give" if entry.fetch("dynamic")
        end
        facts.fetch("modules").each do |name|
          entry = modules.fetch(name, nil) #: Hash[String, untyped]?
          return "#{klass} includes #{name}, which the contract does not read" unless entry
          return "#{name} writes params" if entry.fetch("writes").include?("*") || entry.fetch("writes").include?(key)
          return "#{name} calls a method by a name its text does not give" if entry.fetch("dynamic")
        end
      end
      nil
    end

    # The keys each class's params types, for the classes the contract may
    # write on: a key that every read of it under that params holds. The
    # params of a class is its own where it has typed keys, and the nearest
    # ancestor's otherwise, so a key of a class must hold in each
    # descendant that keeps its params.
    # Where the caller gives `above`, it says for each class and module where
    # Ruby looks for a method after it, modules included, so a module's params
    # may stand before the superclass's.
    #: (Hash[String, Array[Hash[String, untyped]]], Hash[String, String?], Array[String], ?above: Hash[String, Array[String]]?) -> Hash[String, Array[String]]
    def self.typed(reads, parents, writable, above: nil)
      own = reads.to_h do |owner, list|
        keys = list.group_by { _1.fetch("key") }.select { |key, found| key && found.all? { _1.fetch("reason").nil? } }.keys.sort
        [owner, writable.include?(owner) ? keys : []]
      end
      ancestors = lambda do |owner|
        next above.fetch(owner, []) if above

        found = [] #: Array[String]
        while (owner = parents[owner])
          found << owner
        end
        found
      end
      keys = own.select { _2.any? }
      loop do
        holder = ->(owner) { [owner, *ancestors.(owner)].find { keys.key?(_1) } }
        narrowed = keys.to_h do |owner, typed|
          kept = typed.select do |key|
            reads.all? { |other, list| holder.(other) != owner || list.none? { _1.fetch("key") == key && _1.fetch("reason") } }
          end
          [owner, kept]
        end.select { _2.any? }
        break if narrowed == keys
        keys = narrowed
      end
      keys
    end

    # The class whose params a read in this class's methods reaches.
    #: (String?, Hash[String, Array[String]], Hash[String, String?]) -> String?
    def self.holder(owner, keys, parents)
      return nil unless owner

      keys.key?(owner) ? owner : holder(parents[owner], keys, parents)
    end
  end
end
