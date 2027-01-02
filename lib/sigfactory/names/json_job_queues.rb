# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../parameters"
require_relative "../redefined"
require_relative "../results"
require_relative "../trees"
require_relative "../written_out"

module Sigfactory
  # Recognizes self-contained JSON-backed job queue classes whose `enqueue`
  # pushes `JSON.generate([klass.name, *args])` into a private Array ivar and
  # whose `work` reads it back with `JSON.parse` and calls
  # `Object.const_get(name).new(*args)`.
  #
  # When no definition or dynamic call can break the queue or the JSON
  # round-trip, this provides:
  # - the `enqueue` call sites whose first argument (a static class constant)
  #   does not escape to unknown code (`HandedClasses`), and
  # - synthetic `klass.new` calls whose arguments carry the JSON round-tripped
  #   types (for instance, `Symbol` becomes `String`, while `Integer`, `Float`,
  #   `String`, `bool`, and `nil` stay as they are).
  #
  # It never hardcodes class, method, or ivar names. It is pure: texts and
  # calls in, queue facts and synthetic calls out. It knows Prism and nothing
  # of the checker, files, or Rails.
  module JsonJobQueues
    # A class matching the closed JSON queue pattern.
    Queue = Data.define(
      :owner, #: String -- top-level class name without leading colons
      :push, #: String -- enqueue method name
      :work, #: String -- drain method name
      :ivar, #: Symbol -- backing Array instance variable
      :path, #: String -- file defining the class
      :work_line #: Integer -- line of `Object.const_get(name).new(*args)`
    )

    # One verified enqueue call site `receiver.push(Klass, *args)`.
    Site = Data.define(
      :queue, #: Queue
      :path, #: String
      :line, #: Integer
      :klass, #: String -- top-level class name without leading colons
      :arg_offset #: Integer -- start byte offset of the class constant node
    )

    # All resolved queues and their enqueue call sites.
    Result = Data.define(
      :queues, #: Array[Queue]
      :sites #: Array[Site]
    )

    # Empty result when no queue matches.
    EMPTY = Result.new(queues: [], sites: []).freeze #: Result

    # Methods whose redefinition anywhere breaks the JSON round-trip or queue contract.
    GUARDED = %w[generate parse const_get name << each to_json as_json method_missing respond_to_missing?].to_set.freeze #: Set[String]
    # Owners whose redefinition may affect Array, Hash, Module, Class, JSON, or Object.
    BASE_OWNERS = %w[Array Hash Enumerable Object Module Class Kernel BasicObject JSON Symbol String Integer Float].to_set.freeze #: Set[String]
    # Calls that may load extensions, add singleton methods, or observe/mutate state dynamically.
    FORBIDDEN_CALLS = %i[
      eval instance_eval module_eval class_eval instance_exec class_exec module_exec
      send __send__ public_send const_set remove_const instance_variable_get instance_variable_set
      define_singleton_method define_method singleton_class
      require_relative load autoload
      private_class_method public_class_method
      refine using alias_method undef_method remove_method
    ].to_set.freeze #: Set[Symbol]

    # Analyze the checked texts for closed JSON job queue classes.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Result
    def self.find(texts)
      return EMPTY if texts.each_value.none?(/\bJSON\.generate\b/) || texts.each_value.none?(/\bJSON\.parse\b/)
      return EMPTY if texts.each_value.none?(/\bconst_get\b/)
      return EMPTY if texts.each_value.any?(/json\/add/)

      trees = texts.filter_map { |path, text| (result = Trees.parse(text)).success? ? [path, result.value] : nil } #: Array[[String, Prism::Node]]
      return EMPTY if trees.empty?
      return EMPTY unless texts.each_value.any?(/\brequire\s*\(?\s*["']json["']\s*\)?/)

      unread = texts.except(*trees.map(&:first)).values.map(&:scrub)
      return EMPTY if unread.any?(WrittenOut::COMPUTES) || unread.any?(/\b(?:JSON|const_get|to_json|as_json)\b/)

      definitions = Redefined.definitions(texts)
      all_modules = module_names(trees)
      all_classes, nested_classes = class_defs(trees)
      return EMPTY if guarded_redefined?(definitions)
      return EMPTY if constant_reassigned?(trees)
      return EMPTY if visibility_changed?(trees, all_modules)
      return EMPTY if singleton_definitions?(trees)

      queues = trees.flat_map { |path, tree| queues_in(path, tree) }
      return EMPTY if queues.empty?

      # Keep only queues that are uniquely defined, never subclassed, never
      # reopened, never mixed into, and whose push method name belongs to this
      # queue alone across the program.
      queues = queues.select do |queue|
        unique_queue?(queue, all_classes, nested_classes, trees, definitions)
      end
      return EMPTY if queues.empty?

      # Reject dynamic calls that could enqueue or mutate outside static sites,
      # and require each queue's `work_line` to contain only one `new` call.
      work_const_get_places = Set.new(queues.map { [_1.path, _1.work_line] }) #: Set[[String, Integer]]
      return EMPTY if unsafe_dynamic_calls?(trees, work_const_get_places)
      return EMPTY if extra_new_on_work_line?(trees, work_const_get_places)

      sites = collect_sites(trees, queues, all_classes, nested_classes)
      return EMPTY unless sites

      Result.new(queues:, sites:)
    end

    # The `[path, offset]` pairs of class constants handed only to a queue's
    # verified enqueue method, so `HandedClasses` does not treat them as escaped.
    # @rbs result: Result
    #: (Result) -> Set[[String, Integer]]
    def self.kept_offsets(result)
      result.sites.to_set { [_1.path, _1.arg_offset] }
    end

    # Append synthetic `::Klass.new(*roundtripped_args)` calls corresponding to
    # resolved `queue.push` calls, and return any job classes whose static site
    # failed to resolve so callers keep those classes' `initialize` open.
    # @rbs result: Result
    # @rbs calls: Array[Parameters::Call]
    #: (Result, Array[Parameters::Call]) -> [Array[Parameters::Call], Set[String]]
    def self.expand_calls(result, calls)
      return [calls, Set.new] if result.sites.empty?

      work_places = result.queues.to_set { [_1.path, _1.work_line] }
      by_place = result.sites.group_by { [_1.path, _1.line, _1.queue.push] }
      matched_sites = Set.new #: Set[Site]
      kept = [] #: Array[Parameters::Call]
      extra = [] #: Array[Parameters::Call]
      calls.each do |call|
        next if call.name == "new" && work_places.include?([call.path, call.line])

        kept << call
        matches = by_place[[call.path, call.line, call.name]]
        next unless matches && matches.one?

        site = matches.fetch(0)
        next unless call.kind == "typed" && call.reached == ["::#{site.queue.owner}##{site.queue.push}"]
        next unless call.spread.nil? && call.keywords.empty? && !call.arguments.empty?

        matched_sites << site
        converted = call.arguments.drop(1).map { |node, type| [node, roundtrip_type(type)] } #: Array[[String, String]]
        no_keywords = {} #: Hash[String, String]
        extra << Parameters::Call.new(
          path: call.path, line: call.line, name: "new", kind: "typed",
          receiver: "const", receiver_type: "singleton(::#{site.klass})",
          reached: ["::#{site.klass}.new"], arguments: converted, keywords: no_keywords, spread: nil,
          placed: nil, gives: nil, beside: nil
        )
      end
      unmatched = result.sites.reject { matched_sites.include?(_1) }.to_set(&:klass)
      [extra.empty? ? kept : kept + extra, unmatched]
    end

    # Convert a static RBS type into what survives `JSON.parse(JSON.generate(x))`.
    # Anything that may serialize via custom `to_json` or lose precision/structure
    # becomes `untyped`.
    # @rbs type: String
    #: (String) -> String
    def self.roundtrip_type(type)
      arms = Results.arms(type)
      return "untyped" if arms.empty?

      mapped = arms.map { |arm| roundtrip_arm(arm) }
      return "untyped" if mapped.any?("untyped")

      mapped.uniq.sort.join(" | ")
    end

    # @rbs arm: String
    #: (String) -> String
    def self.roundtrip_arm(arm)
      case arm
      when "::Integer", "Integer" then "::Integer"
      when "::Float", "Float" then "::Float"
      when "::String", "String" then "::String"
      when "::Symbol", "Symbol" then "::String"
      when "true", "false", "bool", "nil" then arm
      when /\A(?:::)?Array\[(.+)\]\z/
        inner = roundtrip_type(Regexp.last_match(1).to_s)
        inner == "untyped" ? "::Array[untyped]" : "::Array[#{inner}]"
      else
        "untyped"
      end
    end
    private_class_method :roundtrip_arm

    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> Array[Queue]
    def self.queues_in(path, tree)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements.body : [] #: Array[Prism::Node]
      body.filter_map do |node|
        next unless node.is_a?(Prism::ClassNode) && node.superclass.nil?
        next unless node.constant_path.is_a?(Prism::ConstantReadNode)
        next unless node.body.is_a?(Prism::StatementsNode)

        defs = node.body.body
        next unless defs.size == 3 && defs.all?(Prism::DefNode)

        init_def = defs.find { _1.is_a?(Prism::DefNode) && _1.name == :initialize }
        next unless init_def.is_a?(Prism::DefNode) && init_def.parameters.nil?

        ivar = empty_array_init(init_def.body) or next
        others = defs.reject { _1.equal?(init_def) }.filter_map { _1 if _1.is_a?(Prism::DefNode) }
        next unless others.size == 2

        push_def, work_def = match_push_and_work(others, ivar)
        next unless push_def && work_def

        work_line = work_const_get_line(work_def, ivar) or next
        Queue.new(owner: node.constant_path.name.to_s, push: push_def.name.to_s, work: work_def.name.to_s, ivar:, path:, work_line:)
      end
    end
    private_class_method :queues_in

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.empty_array_init(body)
      stmt = single_statement(body)
      return unless stmt.is_a?(Prism::InstanceVariableWriteNode)
      return unless stmt.value.is_a?(Prism::ArrayNode) && stmt.value.elements.empty?

      stmt.name
    end
    private_class_method :empty_array_init

    # @rbs defs: Array[Prism::DefNode]
    # @rbs ivar: Symbol
    #: (Array[Prism::DefNode], Symbol) -> [Prism::DefNode?, Prism::DefNode?]
    def self.match_push_and_work(defs, ivar)
      first, second = defs
      return [nil, nil] unless first && second
      return [first, second] if push_def?(first, ivar) && work_const_get_line(second, ivar)
      return [second, first] if push_def?(second, ivar) && work_const_get_line(first, ivar)

      [nil, nil]
    end
    private_class_method :match_push_and_work

    # Matches `def push(job, *arguments) = @ivar << JSON.generate([job.name, *arguments])`.
    # @rbs node: Prism::DefNode
    # @rbs ivar: Symbol
    #: (Prism::DefNode, Symbol) -> bool
    def self.push_def?(node, ivar)
      params = node.parameters or return false
      return false unless params.requireds.size == 1 && params.requireds.first.is_a?(Prism::RequiredParameterNode)
      return false unless params.rest.is_a?(Prism::RestParameterNode) && params.rest.name
      return false unless params.optionals.empty? && params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      job_param = params.requireds.first
      rest_param = params.rest
      return false unless job_param.is_a?(Prism::RequiredParameterNode) && rest_param.is_a?(Prism::RestParameterNode)

      stmt = single_statement(node.body)
      return false unless stmt.is_a?(Prism::CallNode) && !stmt.safe_navigation? && stmt.name == :<<
      return false unless stmt.receiver.is_a?(Prism::InstanceVariableReadNode) && stmt.receiver.name == ivar

      args = stmt.arguments&.arguments || []
      return false unless args.size == 1 && stmt.block.nil?

      gen = args.first
      return false unless json_call?(gen, :generate) && gen.is_a?(Prism::CallNode)

      gen_args = gen.arguments&.arguments || []
      gen_array = gen_args.first
      return false unless gen_args.size == 1 && gen_array.is_a?(Prism::ArrayNode)

      elems = gen_array.elements
      return false unless elems.size == 2

      head, tail = elems
      return false unless head.is_a?(Prism::CallNode) && !head.safe_navigation? && head.name == :name && head.arguments.nil? && head.block.nil?
      return false unless head.receiver.is_a?(Prism::LocalVariableReadNode) && head.receiver.name == job_param.name

      return false unless tail.is_a?(Prism::SplatNode)
      expr = tail.expression
      expr.is_a?(Prism::LocalVariableReadNode) && expr.name == rest_param.name
    end
    private_class_method :push_def?

    # Matches `def work; @ivar.each { |text| name, *args = JSON.parse(text); Object.const_get(name).new(*args) }; end`.
    # @rbs node: Prism::DefNode
    # @rbs ivar: Symbol
    #: (Prism::DefNode, Symbol) -> Integer?
    def self.work_const_get_line(node, ivar)
      return unless node.parameters.nil?

      stmt = single_statement(node.body)
      return unless stmt.is_a?(Prism::CallNode) && !stmt.safe_navigation? && stmt.name == :each && stmt.arguments.nil?
      return unless stmt.receiver.is_a?(Prism::InstanceVariableReadNode) && stmt.receiver.name == ivar

      block = stmt.block
      return unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode)

      bp = block.parameters
      return unless bp.locals.empty? && bp.parameters.is_a?(Prism::ParametersNode)
      inner_params = bp.parameters
      return unless inner_params.requireds.size == 1 && inner_params.requireds.first.is_a?(Prism::RequiredParameterNode)
      return unless inner_params.optionals.empty? && inner_params.rest.nil? && inner_params.posts.empty? && inner_params.keywords.empty? && inner_params.keyword_rest.nil? && inner_params.block.nil?

      text_param = inner_params.requireds.first
      return unless text_param.is_a?(Prism::RequiredParameterNode)

      body = block.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.size == 2

      assign, build = body.body
      return unless assign.is_a?(Prism::MultiWriteNode) && assign.lefts.size == 1 && assign.rights.empty?
      left_target = assign.lefts.first
      return unless left_target.is_a?(Prism::LocalVariableTargetNode)
      rest_splat = assign.rest
      return unless rest_splat.is_a?(Prism::SplatNode)
      rest_target = rest_splat.expression
      return unless rest_target.is_a?(Prism::LocalVariableTargetNode)
      parse_call = assign.value
      return unless json_call?(parse_call, :parse) && parse_call.is_a?(Prism::CallNode)

      parse_args = parse_call.arguments&.arguments || []
      parse_first = parse_args.first
      return unless parse_args.size == 1 && parse_first.is_a?(Prism::LocalVariableReadNode) && parse_first.name == text_param.name

      name_var = left_target.name
      args_var = rest_target.name
      return unless build.is_a?(Prism::CallNode) && !build.safe_navigation? && build.name == :new && build.block.nil?

      new_args = build.arguments&.arguments || []
      new_first = new_args.first
      return unless new_args.size == 1 && new_first.is_a?(Prism::SplatNode)
      splat_expr = new_first.expression
      return unless splat_expr.is_a?(Prism::LocalVariableReadNode) && splat_expr.name == args_var

      lookup = build.receiver
      return unless lookup.is_a?(Prism::CallNode) && !lookup.safe_navigation? && lookup.name == :const_get && lookup.block.nil?
      return unless lookup.receiver.is_a?(Prism::ConstantReadNode) && lookup.receiver.name == :Object

      lookup_args = lookup.arguments&.arguments || []
      lookup_first = lookup_args.first
      return unless lookup_args.size == 1 && lookup_first.is_a?(Prism::LocalVariableReadNode) && lookup_first.name == name_var

      lookup.location.start_line
    end
    private_class_method :work_const_get_line

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.json_call?(node, name)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.name == name && node.block.nil?

      node.receiver.is_a?(Prism::ConstantReadNode) && node.receiver.name == :JSON
    end
    private_class_method :json_call?

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.single_statement(body)
      return body unless body.is_a?(Prism::StatementsNode)

      body.body.size == 1 ? body.body.first : nil
    end
    private_class_method :single_statement

    # @rbs queue: Queue
    # @rbs all_classes: Hash[String, Integer]
    # @rbs nested_classes: Set[String]
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Queue, Hash[String, Integer], Set[String], Array[[String, Prism::Node]], Array[Redefined::Definition]) -> bool
    def self.unique_queue?(queue, all_classes, nested_classes, trees, definitions)
      return false unless all_classes[queue.owner] == 1 && !nested_classes.include?(queue.owner)

      # No other def or definition may share the push method name, so every
      # resolved call of `push` is provably a call on this queue class.
      push_defs = definitions.count { |d| d.singleton != true && matches_name?(d, queue.push) }
      return false unless push_defs == 1

      # Reject any other definition (including prepend/include/extend/def) on
      # the queue class itself.
      queue_defs = definitions.count do |d|
        owners = d.owners
        owners.nil? || owners.any? { |o| o.delete_prefix("::") == queue.owner }
      end
      return false unless queue_defs == 3

      trees.all? do |_, tree|
        each_node(tree).none? do |node|
          (node.is_a?(Prism::ClassNode) && node.superclass && node.superclass.slice.delete_prefix("::") == queue.owner) ||
            (node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name) && (
              (node.arguments&.arguments || []).any? { _1.slice.delete_prefix("::") == queue.owner } ||
              node.receiver&.slice&.delete_prefix("::") == queue.owner
            ))
        end
      end
    end
    private_class_method :unique_queue?

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs queues: Array[Queue]
    # @rbs all_classes: Hash[String, Integer]
    # @rbs nested_classes: Set[String]
    #: (Array[[String, Prism::Node]], Array[Queue], Hash[String, Integer], Set[String]) -> Array[Site]?
    def self.collect_sites(trees, queues, all_classes, nested_classes)
      by_push = queues.to_h { [_1.push, _1] }
      sites = [] #: Array[Site]
      seen_places = Set.new #: Set[[String, Integer, String]]
      trees.each do |path, tree|
        each_node(tree).each do |node|
          next unless node.is_a?(Prism::CallNode) && (queue = by_push[node.name.to_s])
          return nil if node.safe_navigation? || node.block
          return nil unless seen_places.add?([path, node.location.start_line, queue.push])

          args = node.arguments&.arguments || []
          return nil if args.empty? || args.any?(Prism::SplatNode) || args.any?(Prism::KeywordHashNode) || args.any?(Prism::ForwardingArgumentsNode)

          first = args.first
          return nil unless first.is_a?(Prism::ConstantReadNode)

          klass = first.name.to_s
          return nil unless all_classes[klass] == 1 && !nested_classes.include?(klass)

          sites << Site.new(queue:, path:, line: node.location.start_line, klass:, arg_offset: first.location.start_offset)
        end
      end
      sites
    end
    private_class_method :collect_sites

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs work_places: Set[[String, Integer]]
    #: (Array[[String, Prism::Node]], Set[[String, Integer]]) -> bool
    def self.extra_new_on_work_line?(trees, work_places)
      trees.any? do |path, tree|
        counts = Hash.new(0) #: Hash[Integer, Integer]
        each_node(tree).each do |node|
          next unless node.is_a?(Prism::CallNode) && node.name == :new

          line = node.location.start_line
          counts[line] += 1 if work_places.include?([path, line])
        end
        counts.each_value.any? { _1 > 1 }
      end
    end
    private_class_method :extra_new_on_work_line?

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> bool
    def self.singleton_definitions?(trees)
      trees.any? do |_, tree|
        each_node(tree).any? do |node|
          node.is_a?(Prism::SingletonClassNode) || (node.is_a?(Prism::DefNode) && !node.receiver.nil?)
        end
      end
    end
    private_class_method :singleton_definitions?

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> bool
    def self.constant_reassigned?(trees)
      trees.any? do |_, tree|
        each_node(tree).any? do |node|
          next false unless node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantPathWriteNode) ||
                            node.is_a?(Prism::ConstantOrWriteNode) || node.is_a?(Prism::ConstantAndWriteNode) ||
                            node.is_a?(Prism::ConstantOperatorWriteNode)

          name = if node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) ||
                    node.is_a?(Prism::ConstantAndWriteNode) || node.is_a?(Prism::ConstantOperatorWriteNode)
                   node.name.to_s
                 else
                   node.target.slice.split("::").last.to_s
                 end
          BASE_OWNERS.include?(name)
        end
      end
    end
    private_class_method :constant_reassigned?

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs allowed_const_get: Set[[String, Integer]]
    #: (Array[[String, Prism::Node]], Set[[String, Integer]]) -> bool
    def self.unsafe_dynamic_calls?(trees, allowed_const_get)
      trees.any? do |path, tree|
        const_get_counts = Hash.new(0) #: Hash[Integer, Integer]
        hit = each_node(tree).any? do |node|
          next false unless node.is_a?(Prism::CallNode)
          next true if FORBIDDEN_CALLS.include?(node.name)

          if node.name == :const_get
            line = node.location.start_line
            return true unless allowed_const_get.include?([path, line])

            const_get_counts[line] += 1
          end
          if node.name == :require
            req_args = node.arguments&.arguments || []
            req_first = req_args.first
            next true unless req_args.size == 1 && req_first.is_a?(Prism::StringNode) && req_first.unescaped == "json"
          end
          false
        end
        hit || const_get_counts.each_value.any? { _1 > 1 }
      end
    end
    private_class_method :unsafe_dynamic_calls?

    # Reject if any guarded method (including `to_json`, `as_json`, `name`,
    # `generate`, `parse`, `const_get`, `<<`, `each`, `method_missing`) is
    # defined or redefined anywhere, including on subclasses or Fake* classes.
    # @rbs definitions: Array[Redefined::Definition]
    #: (Array[Redefined::Definition]) -> bool
    def self.guarded_redefined?(definitions)
      definitions.any? do |defn|
        names = defn.names
        names.nil? || names.any? { |entry| GUARDED.any? { |g| entry.is_a?(Regexp) ? entry.match?(g) : entry == g } }
      end
    end
    private_class_method :guarded_redefined?

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs all_modules: Set[String]
    #: (Array[[String, Prism::Node]], Set[String]) -> bool
    def self.visibility_changed?(trees, all_modules)
      targets = BASE_OWNERS | all_modules
      trees.any? { |_, tree| visibility_in?(tree, [], targets) }
    end
    private_class_method :visibility_changed?

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs targets: Set[String]
    #: (Prism::Node, Array[String], Set[String]) -> bool
    def self.visibility_in?(node, nesting, targets)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        next_nesting = nesting + [node.constant_path.slice.split("::").last.to_s]
        return node.compact_child_nodes.any? { visibility_in?(_1, next_nesting, targets) }
      end
      if node.is_a?(Prism::CallNode) && %i[private protected].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        args = node.arguments&.arguments || []
        return true if args.any? { |arg| (arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)) && GUARDED.include?(arg.unescaped) }
        return true if args.empty? && nesting.any? { targets.include?(_1) }
      end
      node.compact_child_nodes.any? { visibility_in?(_1, nesting, targets) }
    end
    private_class_method :visibility_in?

    # @rbs defn: Redefined::Definition
    # @rbs target: String
    #: (Redefined::Definition, String) -> bool
    def self.matches_name?(defn, target)
      names = defn.names
      return true if names.nil?

      names.any? { |entry| entry.is_a?(Regexp) ? entry.match?(target) : entry == target }
    end
    private_class_method :matches_name?

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> Set[String]
    def self.module_names(trees)
      names = Set.new #: Set[String]
      trees.each do |_, tree|
        each_node(tree).each { names << _1.name.to_s if _1.is_a?(Prism::ModuleNode) }
      end
      names
    end
    private_class_method :module_names

    # Collect counts of top-level class definitions and the last names of any
    # nested or path-qualified class definitions (`class ::Foo`, `class A::B`).
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> [Hash[String, Integer], Set[String]]
    def self.class_defs(trees)
      counts = Hash.new(0) #: Hash[String, Integer]
      nested = Set.new #: Set[String]
      trees.each do |_, tree|
        collect_class_defs(tree, 0, counts, nested)
      end
      [counts, nested]
    end
    private_class_method :class_defs

    # @rbs node: Prism::Node
    # @rbs depth: Integer
    # @rbs counts: Hash[String, Integer]
    # @rbs nested: Set[String]
    #: (Prism::Node, Integer, Hash[String, Integer], Set[String]) -> void
    def self.collect_class_defs(node, depth, counts, nested)
      next_depth = depth
      if node.is_a?(Prism::ClassNode)
        path_node = node.constant_path
        if path_node.is_a?(Prism::ConstantReadNode)
          name = path_node.name.to_s
          counts[name] += 1 if depth.zero?
          nested << name unless depth.zero?
        else
          last = path_node.slice.split("::").last.to_s
          counts[last] += 1
          nested << last
        end
        next_depth = depth + 1
      elsif node.is_a?(Prism::ModuleNode)
        next_depth = depth + 1
      end
      node.compact_child_nodes.each { collect_class_defs(_1, next_depth, counts, nested) }
    end
    private_class_method :collect_class_defs

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.each_node(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end
    private_class_method :each_node
  end
end
