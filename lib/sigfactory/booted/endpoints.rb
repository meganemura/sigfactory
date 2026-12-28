# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Reads the endpoints of the Grape APIs the booted app holds: each block
  # and helper method of the app's that Grape runs with an endpoint as
  # self, and the helpers that endpoint answers. It runs inside the app,
  # beside Reflect. It asks Grape's settings and never the text, so helpers from an API above, shared modules, namespaces, and
  # mounts are resolved already. It writes no signature and knows no type.
  #
  # Grape keeps its settings in stores whose readers changed in 3.0 and
  # 4.0, while every version since 2.0 gives them all in to_hash under the
  # same names, so that is what this reads.
  module Endpoints
    # The filters Grape runs with instance_eval on the endpoint.
    FILTERS = %i[befores before_validations after_validations afters finallies].freeze #: Array[Symbol]

    # The settings that hold the blocks of rescue_from.
    RESCUES = %i[
      rescue_handlers base_only_rescue_handlers all_rescue_handler
      grape_exceptions_rescue_handler internal_grape_exceptions_rescue_handler
    ].freeze #: Array[Symbol]

    MODULE_NAME = Module.instance_method(:name) #: UnboundMethod

    # @rbs!
    #   self.@readings: Hash[String, EndpointParams]
    #   self.@known: Hash[untyped, untyped]

    # What the endpoints of the app are, or nil where it has none. A place
    # is a line of a file, by its path from the root, where a block or a def
    # opens that runs on an endpoint; one that runs on several has the
    # helpers all of them answer. helpers lists the distinct sets of them,
    # and a place names its set by its index.
    # @rbs root: String
    # @rbs method_fact: ^(Symbol, untyped) -> Hash[Symbol, untyped]
    #: (String, ^(Symbol, untyped) -> Hash[Symbol, untyped]) -> Hash[Symbol, untyped]?
    def self.read(root, method_fact)
      return nil unless defined?(::Grape::Endpoint) && defined?(::Grape::API)

      places = {} #: Hash[[String, Integer], Array[untyped]]
      files = [] #: Array[String]
      ran = {} #: Hash[untyped, Array[untyped]]
      endpoints = ObjectSpace.each_object(Object.const_get("Grape::Endpoint")).to_a #: Array[untyped]
      endpoints.each do |endpoint|
        next unless endpoint.inheritable_setting

        setting = settings(endpoint)
        modules = setting.fetch(:helpers).reverse.flat_map(&:ancestors).uniq
        [endpoint.source, *setting.fetch(:blocks)].each do |block|
          place = place(block, root) or next
          places[place] = places.key?(place) ? shared(places.fetch(place), modules) : modules
        end
        modules.each { |mod| ran[mod] = ran.key?(mod) ? shared(ran.fetch(mod), modules) : modules }
      end

      elsewhere = included_elsewhere(ran.keys)
      ran.each do |mod, modules|
        names = mod.instance_methods(false) + mod.private_instance_methods(false)
        found = names.filter_map { place(mod.instance_method(_1), root) }
        files.concat(found.map(&:first))
        next if elsewhere.include?(mod)

        found.each { |place| places[place] = places.key?(place) ? shared(places.fetch(place), modules) : modules }
      end
      files.concat(places.keys.map(&:first))
      files.concat(defined_in(ran.keys, root))
      return nil if places.empty?

      described = {} #: Hash[Array[untyped], Hash[Symbol, untyped]]
      set_at = places.transform_values { |modules| described[modules] ||= described(modules, method_fact) }
      sets = set_at.values.uniq
      {
        helpers: sets,
        places: set_at.sort_by(&:first).map { |(path, line), set| { path: path, line: line, helpers: sets.index(set) } },
        files: files.uniq.sort,
        scopes: scopes(ran.keys)
      }
    end

    # The types a param of the name can have after Grape converted it, by
    # what `type:` names. Every version since 2.0 gives an instance of the
    # class, or nil for a blank value and for a null. Any other type stays
    # untyped: an Array may hold nil and can be changed in place, and a
    # class of the app's own, JSON, and File convert as they like.
    TYPES = {
      "Integer" => "::Integer", "Float" => "::Float", "BigDecimal" => "::BigDecimal", "Numeric" => "::Numeric",
      "String" => "::String", "Symbol" => "::Symbol", "Date" => "::Date", "DateTime" => "::DateTime", "Time" => "::Time",
      "Grape::API::Boolean" => "bool"
    }.freeze #: Hash[String, String]

    # Grape's own validators that write no param. CoerceValidator writes the
    # converted value and DefaultValidator the default; any other, such as a
    # contract or a class of the app's, may write what it likes.
    QUIET = %w[
      Presence AllowBlank Values ExceptValues Regexp SameAs Length HashElements As
      AllOrNoneOf AtLeastOneOf ExactlyOneOf MutualExclusion MutuallyExclusive
    ].map { "Grape::Validations::Validators::#{_1}Validator" }.freeze #: Array[String]
    COERCE = "Grape::Validations::Validators::CoerceValidator" #: String
    DEFAULT = "Grape::Validations::Validators::DefaultValidator" #: String

    # The params that hold one type in the block of an endpoint: for each
    # block, by where it opens, the keys with their types, and for a key or
    # a whole block that has none, the reason. Where several endpoints run
    # one block, as a mounted API's do, a key has the type all of them give.
    # Only the code that an endpoint runs is asked here: what any other text
    # of the app writes is Workspace#changed_params's to say on each run.
    # @rbs root: String
    #: (String) -> Array[Hash[Symbol, untyped]]
    def self.inputs(root)
      return [] unless defined?(::Grape::Endpoint) && defined?(::Grape::API)

      require_relative "../endpoint_params"
      found = {} #: Hash[[String, Integer], Array[Hash[Symbol, untyped]]]
      ObjectSpace.each_object(Object.const_get("Grape::Endpoint")) do |endpoint|
        next unless endpoint.inheritable_setting

        place = place(endpoint.source, root) or next
        (found[place] ||= []) << input(endpoint)
      end
      found.sort_by(&:first).map do |(path, line), each|
        reasons = each.filter_map { _1[:reason] } #: Array[String?]
        reasons = ["its block is not written at the route"] unless reading(File.join(root, path)).route?(line)
        reason = reasons.first
        declared = !reason && reading(File.join(root, path)).declared_reads?(line) && each.all? { _1[:declared] }
        { path: path, line: line, reason: reason, declared: declared, params: reason ? [] : agreed(each.map { _1.fetch(:params) }) }
      end
    end

    # What one endpoint gives its block: the reason nothing has a type, or
    # its params.
    # @rbs endpoint: untyped
    #: (untyped) -> Hash[Symbol, untyped]
    def self.input(endpoint)
      setting = settings(endpoint)
      modules = setting.fetch(:helpers).flat_map(&:ancestors).uniq
      reason = unlike(endpoint, setting, modules)
      return { reason: reason, params: [] } if reason

      validations = validations(endpoint)
      other = validations.find { |validator| ![*QUIET, COERCE, DEFAULT].include?(validator.fetch(:name)) }
      return { reason: "#{other.fetch(:name) || "a validator with no name"} may write any param", params: [] } if other

      after = [endpoint.source, *setting.fetch(:after)].map { code_place(_1) } + helper_places(modules) + added_places(endpoint.class)
      written = writes(after)
      # A key that a filter writes before the check is converted with the
      # rest. An object that it keeps can be written after the check too.
      before = writes(setting.fetch(:before).map { code_place(_1) })
      any = written[EndpointParams::ANY] || before[EndpointParams::ANY]
      return { reason: "#{any} may write any param", params: [] } if any

      path = segments(endpoint)
      segments = path - before.keys
      names = validations.reject { _1.fetch(:reach) == :nested }.flat_map { _1.fetch(:attributes) }.uniq.grep(/\A[a-z_]\w*\z/i)
      params = names.map do |name|
        own = validations.select { _1.fetch(:attributes).include?(name) && _1.fetch(:reach) != :nested }
        type, why = type(own)
        type, why = nil, "#{written.fetch(name)} writes it" if type && written.key?(name)
        type, why = nil, "it is part of the path, and code that runs before the check may write it" if type && path.include?(name) && !segments.include?(name)
        { name: name, type: type, nil: type ? !(segments.include?(name) || present?(own)) : true, reason: why }
      end
      { reason: nil, params: params, declared: declared?(endpoint, params) }
    end

    # Grape copies declared leaves into another indifferent hash.
    # A rename can overwrite a different leaf. Nested declarations and
    # contract maps rebuild values, and a path key can be absent altogether.
    # @rbs endpoint: untyped
    # @rbs params: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> bool
    def self.declared?(endpoint, params)
      return false unless defined?(::Grape::DeclaredParamsHandler)

      root = File.dirname(Object.const_source_location("Grape::Endpoint")&.first.to_s)
      method = endpoint.class.instance_method(:declared)
      return false unless method.source_location&.first == File.join(root, "dsl/declared.rb")

      handler = Object.const_get("Grape::DeclaredParamsHandler") #: untyped
      source = File.join(root, "declared_params_handler.rb")
      return false unless %i[initialize call recursive_declared declared_hash declared_hash_attr declare_leaf build_memo_key handle_passed_param empty_value_for].all? do |name|
        handler.instance_method(name).source_location&.first == source
      end

      setting = endpoint.inheritable_setting
      return false unless setting.route_renamed_params.empty? && setting.contract_key_maps.empty?

      keys = setting.route_declared_params.map(&:key)
      return false unless keys.all? { _1.is_a?(Symbol) || _1.is_a?(String) }

      leaves = keys.map(&:to_s)
      params.all? { !_1[:type] || leaves.include?(_1.fetch(:name)) }
    rescue NameError
      false
    end

    # Why the endpoint's params are not the ones Grape itself gives, if so.
    # @rbs endpoint: untyped
    # @rbs setting: Hash[Symbol, Array[untyped]]
    # @rbs modules: Array[untyped]
    #: (untyped, Hash[Symbol, Array[untyped]], Array[untyped]) -> String?
    def self.unlike(endpoint, setting, modules)
      own = %i[params request env].find { |name| !MODULE_NAME.bind_call(endpoint.class.instance_method(name).owner).to_s.start_with?("Grape::") }
      own ||= %i[params request env declared].find { |name| modules.any? { _1.method_defined?(name, false) || _1.private_method_defined?(name, false) } }
      return "code other than Grape's defines #{own}" if own

      builders = [*setting.fetch(:builders), Object.const_get("Grape").config.param_builder] #: Array[untyped]
      "its params are built by #{builders.last}" unless builders.compact.all? { _1.to_s.match?(/hash_?with_?indifferent_?access/i) }
    end

    # The validators of an endpoint, each with the class that runs, the keys
    # it checks, its option, and what of the params it reaches: the top
    # level on every request (:always), the top level under a condition
    # (:given), or a Hash inside (:nested). Up to 3.0 Grape kept what it
    # makes a validator from, since then the validator, and since 4.2 one
    # that several scopes share.
    # @rbs endpoint: untyped
    #: (untyped) -> Array[Hash[Symbol, untyped]]
    def self.validations(endpoint)
      setting = endpoint.inheritable_setting
      list = setting.respond_to?(:route_validations) ? setting.route_validations : setting.route[:saved_validations]
      (list || []).map do |each|
        if each.is_a?(Hash)
          { name: MODULE_NAME.bind_call(each[:validator_class]), attributes: names(each[:attributes]), option: each[:options], reach: reach(each[:params_scope]) }
        else
          scope = each.instance_variable_get(:@scope)
          validator = each.respond_to?(:validator) ? each.validator : each
          { name: MODULE_NAME.bind_call(validator.class), attributes: names(validator.instance_variable_get(:@attrs)),
            option: validator.instance_variable_get(:@options), reach: reach(scope) }
        end
      end
    end

    # @rbs attributes: untyped
    #: (untyped) -> Array[String]
    def self.names(attributes) = [attributes].flatten.map { |name| name.to_s }

    # @rbs scope: untyped
    #: (untyped) -> Symbol
    def self.reach(scope)
      found = :always #: Symbol
      while scope
        return :nested if scope.instance_variable_get(:@element)

        found = :given if scope.instance_variable_get(:@dependent_on) || scope.instance_variable_get(:@optional)
        scope = scope.instance_variable_get(:@parent)
      end
      found
    end

    # The type the validators of one key give it on every request, or nil
    # with the reason.
    # @rbs own: Array[Hash[Symbol, untyped]]
    #: (Array[Hash[Symbol, untyped]]) -> [String?, String?]
    def self.type(own)
      coerced = own.select { _1.fetch(:name) == COERCE }
      return [nil, "it is declared with no type"] if coerced.empty?
      return [nil, "it is converted only under a condition"] if coerced.none? { _1.fetch(:reach) == :always }

      types = coerced.map { |validator| converted(validator.fetch(:option)) }.uniq
      return [nil, "it is declared with several types"] if types.size > 1

      type = types.first
      return [nil, "no exact type is known for what it is converted to"] unless type

      given = own.select { _1.fetch(:name) == DEFAULT }.map { _1.fetch(:option) }
      return [nil, "its default is worked out on each request"] if given.any? { _1.respond_to?(:call) }

      given.all? { _1.nil? || instance?(_1, type) } ? [type, nil] : [nil, "its default is no #{type}"]
    end

    # @rbs option: untyped
    #: (untyped) -> String?
    def self.converted(option)
      type, with = option.is_a?(Hash) ? option.values_at(:type, :method) : [option.type, option.coerce_method]
      type = type[:value] if type.is_a?(Hash)
      with.nil? && type.is_a?(Class) ? TYPES[MODULE_NAME.bind_call(type)] : nil
    end

    # @rbs value: untyped
    # @rbs type: String
    #: (untyped, String) -> bool
    def self.instance?(value, type)
      type == "bool" ? value == true || value == false : value.is_a?(Object.const_get(type))
    end

    # Whether the validators of a key let no nil through: a default that is
    # not nil stands in for one, and a required param that may not be blank
    # refuses one.
    # @rbs own: Array[Hash[Symbol, untyped]]
    #: (Array[Hash[Symbol, untyped]]) -> bool
    def self.present?(own)
      always = own.select { _1.fetch(:reach) == :always }
      names = always.map { _1.fetch(:name).to_s.delete_prefix("Grape::Validations::Validators::") }
      refuses = always.any? do |validator|
        option = validator.fetch(:option)
        validator.fetch(:name).to_s.end_with?("::AllowBlankValidator") && (option.is_a?(Hash) ? option[:value] == false : option == false)
      end
      always.any? { _1.fetch(:name) == DEFAULT && !_1.fetch(:option).nil? } || (refuses && names.include?("PresenceValidator"))
    end

    # The names that every route of the endpoint gives as a segment its path
    # must have. The router never gives a blank one.
    # @rbs endpoint: untyped
    #: (untyped) -> Array[String]
    def self.segments(endpoint)
      paths = endpoint.routes.map do |route|
        path = route.pattern.origin.to_s
        nil while path.gsub!(/\([^()]*\)/, "")
        path.scan(%r{/:([a-z_]\w*)(?=/|\z|\.)}).flatten
      end
      paths.reduce(:&) || []
    end

    # The keys the defs and blocks at the places write, each with where.
    # @rbs places: Array[[String, Integer]?]
    #: (Array[[String, Integer]?]) -> Hash[String, String]
    def self.writes(places)
      none = {} #: Hash[String, String]
      places.uniq.reduce(none) do |all, place|
        path, line = place
        next { EndpointParams::ANY => "code with no text" }.merge(all) unless path && line

        reading(path).writes(line).transform_values { "#{File.basename(path)}:#{_1}" }.merge(all)
      end
    end

    # A file, read once for all the endpoints that run code of it. One that
    # cannot be read may write any param (EndpointParams#writes).
    # @rbs path: String
    #: (String) -> EndpointParams
    def self.reading(path)
      @readings ||= {} #: Hash[String, EndpointParams]
      @readings[path] ||= EndpointParams.new((Inputs.text(path) if File.file?(path)).to_s)
    end

    # @rbs code: untyped
    #: (untyped) -> [String, Integer]?
    def self.code_place(code)
      path, line = code&.source_location
      path && line ? [path, line] : nil
    end

    # Where the methods of the helpers are, a gem's included. What Grape
    # mixes into every module of helpers is its own.
    # @rbs modules: Array[untyped]
    #: (Array[untyped]) -> Array[[String, Integer]?]
    def self.helper_places(modules)
      modules.reject { MODULE_NAME.bind_call(_1).to_s.start_with?("Grape::") }.flat_map do |mod|
        (mod.instance_methods(false) + mod.private_instance_methods(false)).map { code_place(mod.instance_method(_1)) }
      end
    end

    # @rbs lists: Array[Array[Hash[Symbol, untyped]]]
    #: (Array[Array[Hash[Symbol, untyped]]]) -> Array[Hash[Symbol, untyped]]
    def self.agreed(lists)
      names = lists.flatten.map { _1.fetch(:name) }.uniq.sort
      names.map do |name|
        each = lists.map { |list| list.find { _1.fetch(:name) == name } }
        found = each.compact
        first = found.first || {} #: Hash[Symbol, untyped]
        next found.find { _1.fetch(:type).nil? } || first if found.any? { _1.fetch(:type).nil? }
        next { name: name, type: nil, nil: true, reason: "endpoints that share the block declare it differently" } if each.include?(nil) || found.map { _1.fetch(:type) }.uniq.size > 1

        first.merge(nil: found.any? { _1.fetch(:nil) })
      end
    end

    # Where the code of each method is that something other than Grape puts
    # on every endpoint, by reopening Grape::Endpoint or including a module
    # in it. A method that Forwardable makes calls the one method its
    # statement names, and Grape has such methods of its own: the statement
    # is in a text that Workspace#changed_params reads.
    # @rbs endpoint: untyped
    #: (untyped) -> Array[[String, Integer]?]
    def self.added_places(endpoint)
      known = ["#{File.dirname(Object.const_source_location("Grape::Endpoint")&.first.to_s)}/", Object.const_source_location("Forwardable")&.first || "forwardable.rb"]
      (endpoint.ancestors - Object.ancestors).flat_map do |mod|
        (mod.instance_methods(false) + mod.private_instance_methods(false)).map { mod.instance_method(_1) }
          .select { |method| method.source_location && known.none? { |place| method.source_location.fetch(0).start_with?(place) } }.map { code_place(_1) }
      end
    end

    # The helper modules of an endpoint, in the order Grape mixes them in,
    # and the filters and rescue blocks that run on it. Grape 4.2 answers
    # helpers and filters that the scope declares after the route too, from
    # the scope itself.
    # @rbs endpoint: untyped
    #: (untyped) -> Hash[Symbol, Array[untyped]]
    def self.settings(endpoint)
      hash = (endpoint.instance_variable_get(:@scope_setting) || endpoint.inheritable_setting).to_hash
      blocks = FILTERS.flat_map { held(hash, _1) }
      blocks += RESCUES.flat_map { held(hash, _1) } if rescues_on_endpoint?
      {
        helpers: held(hash, :helpers).grep(Module), blocks: blocks.grep(Proc),
        before: %i[befores before_validations].flat_map { held(hash, _1) }, after: held(hash, :after_validations),
        builders: held(hash, :build_params_with),
        formats: held(hash, :format), formatters: held(hash, :formatters)
      }
    end

    # Whether Grape runs a block of rescue_from on the endpoint. Up to 2.0
    # it ran on the middleware, and the method did not take the endpoint.
    #: () -> bool
    def self.rescues_on_endpoint?
      error = Object.const_get("Grape::Middleware::Error") #: untyped
      error.instance_method(:run_rescue_handler).parameters.any? { |_, name| name == :endpoint }
    rescue NameError
      false
    end

    # Every value a setting holds under the name, in whichever store.
    # @rbs hash: Hash[untyped, untyped]
    # @rbs name: Symbol
    #: (Hash[untyped, untyped], Symbol) -> Array[untyped]
    def self.held(hash, name)
      hash.flat_map do |key, value|
        next leaves(value) if key == name

        value.is_a?(Hash) ? held(value, name) : []
      end
    end

    # @rbs value: untyped
    #: (untyped) -> Array[untyped]
    def self.leaves(value)
      case value
      when Hash then value.values.flat_map { leaves(_1) }
      when Array then value.flat_map { leaves(_1) }
      else [value]
      end
    end

    # The helper modules that something besides an endpoint mixes in too,
    # such as a controller: their methods run on that as well. Grape's
    # middleware took the helpers up to 2.4, for the rescue blocks alone.
    # @rbs modules: Array[untyped]
    #: (Array[untyped]) -> Array[untyped]
    def self.included_elsewhere(modules)
      own = %w[Grape::Endpoint Grape::Middleware::Base].map { Object.const_get(_1) } #: Array[untyped]
      classes = ObjectSpace.each_object(Class).reject { |klass| own.any? { |api| Module.instance_method(:<=).bind_call(klass, api) } }
      modules.select { |mod| classes.any? { |klass| Module.instance_method(:<).bind_call(klass, mod) } }
    end

    # The helper modules two endpoints share. Grape runs `helpers do` again
    # for each mount of an API, and makes another module with no name of
    # the same defs, so such a module is known by where its methods are.
    # @rbs one: Array[untyped]
    # @rbs other: Array[untyped]
    #: (Array[untyped], Array[untyped]) -> Array[untyped]
    def self.shared(one, other)
      known = other.to_set { known(_1) }
      one.select { known.include?(known(_1)) }
    end

    # @rbs mod: untyped
    #: (untyped) -> untyped
    def self.known(mod)
      return mod if MODULE_NAME.bind_call(mod)

      none = {} #: Hash[untyped, untyped]
      @known ||= none.compare_by_identity
      @known[mod] ||= mod.instance_methods(false).sort.map { [_1, mod.instance_method(_1).source_location] }
    end

    # The named APIs and helper modules whose `params` is Grape's own, which
    # runs its block on the scope of the params. Any other class of the same
    # file may have a method of that name, and so may an API.
    # @rbs modules: Array[untyped]
    #: (Array[untyped]) -> Array[String]
    def self.scopes(modules)
      grape = "#{File.dirname(Object.const_source_location("Grape::Endpoint")&.first.to_s)}/"
      (Object.const_get("Grape::API").singleton_class.then { ObjectSpace.each_object(_1).to_a } + modules).filter_map do |mod|
        name = MODULE_NAME.bind_call(mod) or next
        name if mod.singleton_class.method_defined?(:params) && mod.method(:params).source_location&.first.to_s.start_with?(grape)
      end.uniq.sort
    end

    # The app's files that define an API or a helper module.
    # @rbs modules: Array[untyped]
    # @rbs root: String
    #: (Array[untyped], String) -> Array[String]
    def self.defined_in(modules, root)
      api = Object.const_get("Grape::API") #: untyped
      apis = ObjectSpace.each_object(api.singleton_class).to_a #: Array[untyped]
      (apis + modules).filter_map do |mod|
        name = MODULE_NAME.bind_call(mod) or next
        source = Object.const_source_location(name) or next
        path = source.first and within(path, root)
      rescue NameError
        nil
      end
    end

    # The helpers a set of modules gives: the modules by name, nearest
    # first, and the methods of those with no name, which `helpers do` makes.
    # @rbs modules: Array[untyped]
    # @rbs method_fact: ^(Symbol, untyped) -> Hash[Symbol, untyped]
    #: (Array[untyped], ^(Symbol, untyped) -> Hash[Symbol, untyped]) -> Hash[Symbol, untyped]
    def self.described(modules, method_fact)
      named, made = modules.partition { MODULE_NAME.bind_call(_1) }
      methods = made.flat_map { |mod| mod.instance_methods(false).map { method_fact.call(_1, mod.instance_method(_1)) } }
      { modules: named.map { MODULE_NAME.bind_call(_1) }, methods: methods.uniq { _1.fetch(:name) }.sort_by { _1.fetch(:name) } }
    end

    # Where a block or a method of the app's opens.
    # @rbs code: untyped
    # @rbs root: String
    #: (untyped, String) -> [String, Integer]?
    def self.place(code, root)
      path, line = code&.source_location
      path = path && within(path, root)
      path && line ? [path, line] : nil
    end

    # The path from the root, for a file of the app's own.
    # @rbs path: String
    # @rbs root: String
    #: (String, String) -> String?
    def self.within(path, root)
      full = File.realpath(path)
      base = File.join(File.realpath(root), "")
      relative = full.delete_prefix(base)
      full.start_with?(base) && !relative.start_with?("vendor/") ? relative : nil
    rescue SystemCallError
      nil
    end
  end
end
