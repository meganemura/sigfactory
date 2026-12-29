# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require_relative "hand_lines"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The places where a type that a person or an agent wrote under
  # sig/ may be broken, though every other written type holds:
  #
  #     app/models/user.rb:12  argument  `params[:name]` has no type
  #
  # Each written line is asked twice. HandLines says which values the checker
  # saw come to it and at which of them it knows no type. The rules that would
  # have written the type (Results, Parameters) say what else may bring one: a
  # call that nobody followed, a write by a computed name, a read before the
  # first write. They answer for the written lines as if those were not there,
  # while the checker reads them (Judged).
  #
  # A list or a hash that is changed later brings its new elements to no line,
  # so there the rules alone speak, and each has a leak of the kind `fill`.
  #
  # What neither can read is a leak with a name too (`unread`), so a line with
  # no row has been asked in full by both.
  #
  # It is pure: texts and answers in. It knows Prism, RBS, and nothing of the
  # checker, Rails, or files.
  module Leaks
    # A missing superclass in an outline can mean either Object or an
    # expression the outline cannot name. Keep the distinction for dispatch.
    # A class opened without a parent may also have been assigned earlier.
    #: (Hash[String, String?], Array[String], Set[String]) -> [Hash[String, String?], Set[String], Set[String]?]
    def self.entry_classes(parents, texts, nested)
      nested = nested.dup
      names = parents.keys.flat_map { _1.split("::") }.uniq
      uncertain = Set.new #: Set[String]
      mixed = Set.new #: Set[String]
      texts.each do |text|
        root = Trees.of(text).value
        top = root.statements.body
        direct = {} #: Hash[Prism::Node, String]
        top.each do |space|
          next unless space.is_a?(Prism::ClassNode) || space.is_a?(Prism::ModuleNode)
          next unless space.body.is_a?(Prism::StatementsNode)

          space.body.body.each { direct[_1] = space.name.to_s }
        end
        nodes = [root] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          # A string can create a class before a parentless reopening.
          # Read the decoded text, including heredocs and quoted escapes.
          if node.is_a?(Prism::StringNode)
            node.unescaped.scrub.scan(/[[:upper:]][[:alnum:]_]*/) { |word| uncertain << word.to_s }
          end
          if node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name)
            receiver = node.receiver
            receiver = receiver.receiver if receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class
            target = receiver ? Outline.written(receiver) : direct[node]
            mixed << (target&.split("::")&.last || Redefined::ANY)
                    elsif (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)) &&
              node.unescaped.scrub.match?(/\b(?:include|prepend|extend)\b(?!\?)/)
            # A send or evaluated text can change constant lookup on
            # another class, including its singleton class via extend.
            mixed << Redefined::ANY
          end
          next unless node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)

          name = node.name.to_s
          nested << name unless top.include?(node) && node.constant_path.is_a?(Prism::ConstantReadNode)
          next unless node.is_a?(Prism::ClassNode) && (parent = node.superclass)

          # A qualified or computed expression can select another class
          # through an alias, even when its final component looks familiar.
          uncertain << name unless parent.is_a?(Prism::ConstantReadNode) && top.include?(node) && parents[name] == parent.name.to_s
        end
      end
      uncertain.merge(ClosedWorld.constants_given(texts, names | mixed.to_a, beside: true))
      known = parents.reject { |name, _| name.split("::").any? { uncertain.include?(_1) } }
      # Library modules can supply constants absent from the source trees.
      # Only a top-level class with a complete, unaffected ancestry can
      # still rely on a short guard name. Absolute names skip that lookup.
      unmixed = nil #: Set[String]?
      unless mixed.empty?
        unmixed = Set.new
        if mixed.disjoint?(uncertain) && !mixed.include?(Redefined::ANY) && (Receivers::ROOTS & mixed.to_a).empty?
          known.each_key do |name|
            next if name.include?("::") || nested.include?(name)

            above, complete = Receivers.ancestry(known, name)
            unmixed << name if complete && above.none? { mixed.include?(_1) }
          end
        end
      end
      [known, nested, unmixed]
    end

    # Tests and scripts can reopen a class or change an object directly.
    # They need no inferred signatures of their own to break a written one.
    # A computed name (nil) can reach any variable. An assignment inside
    # instance_eval may be visible to both walks at the same line.
    #: (Hash[String, String]) -> Hash[String?, Set[String]]
    def self.outside_writes(texts)
      places = {} #: Hash[String?, Set[String]]
      texts.each do |path, text|
        next if path.end_with?(".erb", ".haml", ".slim")

        tree = Trees.of(text)
        next unless tree.success?

        writes = Outline.ivar_writes(tree.value) + Outline.variable_sets_in(tree.value)
        writes.each { |name, line| (places[name] ||= Set.new) << "#{path}:#{line}" }
      end
      places
    end

    # What the rules said of the written lines. more holds, by the owner, the
    # method, and the parameter, the reasons behind the first one.
    Judged = Data.define(
      :jobs, #: Set[String]
      :mailers, #: Hash[[String, String], Array[String]]
      :dynamic_constants, #: bool
      :outside_writes, #: Hash[String?, Set[String]]
      :parents, #: Hash[String, String?]
      :nested, #: Set[String]
      :unmixed, #: Set[String]?
      :inventory, #: Array[Redefined::Definition]
      :named, #: Hash[[String, Integer], String]
      :other_each, #: bool
      :inputs, #: Inputs?
      :decisions, #: Results::Decisions
      :more, #: Hash[[String, String, String], Array[String]]
      :seen, #: [Array[Results::Result], Array[Parameters::Call], Array[Results::Assignment]]
      :records, #: Set[String]
      :classes, #: Set[String]
      :class_tests, #: ClassTests
      :writers, #: Set[[String, String, bool]]
      :unchecked, #: Array[String]
      :rounds #: Integer
    )

    # One way a wrong value may come to a written line. at is the place in the
    # code, nil where the reason names none, and what the value or the reason.
    Leak = Data.define(
      :path, #: String
      :line, #: Integer
      :type, #: String
      :subject, #: String
      :kind, #: String
      :at, #: String?
      :what #: String
    )

    PLACE = /(?<![\w\/.])([\w\/.\-]+\.\w+):(\d+)/ #: Regexp
    # Group by the reason the rule gives, keeping the original row numbers.
    # A generic refusal at a call or write has no identifying detail beyond
    # its location. A wider type alone says nothing about another promise.
    # For the human summary, repeated diagnostics within one source
    # file share an example. Keep all other detail, including other sites.
    #: (Array[Leak], ?by_file: bool) -> Array[Array[Integer]]
    def self.groups(rows, by_file: false)
      groups = {} #: Hash[[String, String, String?], Array[Integer]]
      rows.each_with_index do |row, index|
        reason = row.what
        site = row.at
        if row.kind == "other" || row.kind == "fill"
          site = row.subject
        elsif reason.match?(/\A(?:the value (?:passed|written)|the check does not read the call|the block's parameter|the local |the parameter |the body |the empty hash|what the template)/)
          # These describe distinct sources, even when they share wording.
          if by_file && site
            reason = reason.gsub(PLACE) { |place| place == site ? "the reported location" : place }
            site = site.sub(/:\d+\z/, "")
          end
          site ||= row.subject
        else
          reason = reason.gsub(PLACE, "the reported location")
          site = nil
        end
        (groups[[row.kind, reason, site]] ||= []) << index + 1
      end
      groups.values.sort_by { |lines| [-lines.size, lines.first] }
    end

    # One place in the code can break many written types, and a person
    # changes a place once. So the listing has one entry for each place,
    # the one that most types depend on first. A row with no place goes
    # by its reason instead.
    #: (Array[Leak]) -> Array[Array[Integer]]
    def self.places(rows)
      places = {} #: Hash[String, Array[Integer]]
      rows.each_with_index do |row, index|
        # No place reads as a reason does, so the two share the keys.
        key = row.at || row.what.gsub(PLACE, "the reported location")
        (places[key] ||= []) << index + 1
      end
      places.values.sort_by { |lines| [-types(rows, lines), -lines.size, lines.first] }
    end

    #: (Array[Leak], Array[Integer]) -> Integer
    def self.types(rows, lines)
      lines.map { rows.fetch(_1 - 1).then { |row| [row.path, row.line, row.subject] } }.uniq.size
    end

    # The entry of one place from places. The example is the first row of
    # the reason that the most rows there share.
    #: (Array[Leak], Array[Integer]) -> String
    def self.describe_place(rows, lines)
      reasons = lines.group_by { rows.fetch(_1 - 1).then { |row| [row.kind, row.what.gsub(PLACE, "the reported location")] } }.values
      row = rows.fetch(reasons.max_by(&:size)&.first.to_i - 1)
      count = types(rows, lines)
      named = count == 1 ? "1 written type" : "#{count} written types"
      head = row.at ? "#{row.at}: #{named} may break here" : "No place shown: #{named} may break"
      head += " for #{reasons.size} reasons" if reasons.size > 1
      "#{head}, for example #{example(row, at: nil)} [--leaks --json lines #{ranges(lines)}]".gsub(/[\r\n]+/, " ")
    end

    # A check to make in the application, never evidence that it passed.
    #: (String) -> String?
    def self.inspection(reason)
      case reason
      when /\Ano call the checker read reaches it/
        "Check each caller before it passes the argument, including callers outside the checked code."
      when /\Athe value passed at .* is untyped/
        "Check the value once at the call site and pass that same checked value."
      when /\Aprepend of .* may replace it/
        "Inspect the prepended method and each path that returns without calling super."
      when /instance_variable_set at /
        "Identify the receiver and the variable name at runtime before relying on this write."
      when /\Ait is Ruby's attribute reader of /
        "Compare every write to the backing variable with the result type and check for a read before initialization."
      when /\Ait calls .* on .*sigfactory decides no type/
        "Check the delegated method's return values on every possible target, including nil."
      when /\Athe value written at .* is untyped/
        "Inspect the right-hand side on every path to this write and compare its values with the declared type."
      when /\ARails may run .* for a link/
        "Check the route helpers and the arguments Rails supplies when building links to records."
      when /\A[:"].* at .* names it,/
        "Follow the literal to its use and check which arguments the dispatcher passes."
      when /\Athe block around the call of /
        "Check which object runs the block and which method receives its arguments."
      when /\Aa text calls .* by its name/
        "The name alone cannot identify the receiver or arguments of an indirect call."
      when /\ARuby itself may call /
        "Application calls alone cannot establish what arguments Ruby supplies."
      end
    end

    #: (Array[Leak], Array[Integer], ?location: String?) -> String
    def self.describe(rows, lines, location: nil)
      row = rows.fetch(lines.fetch(0) - 1)
      example = example(row, location:, at: row.at)
      places = lines.filter_map { rows.fetch(_1 - 1).at }.uniq.size
      across = places > 1 ? " at #{places} places" : ""
      reference = "[--leaks --json lines #{ranges(lines)}]"
      (lines.one? ? "#{example} #{reference}" : "#{lines.size} leaks#{across}, for example #{example} #{reference}").gsub(/[\r\n]+/, " ")
    end

    #: (Leak, ?location: String?, at: String?) -> String
    def self.example(row, at:, location: nil)
      reason = row.what == HIDDEN ? "further reasons behind this refusal were not checked" : row.what
      hint = inspection(reason) if row.kind == "rule"
      if row.kind == "unread" && row.subject.start_with?("*")
        hint = "Check every extra positional argument or keyword value, including values supplied through splats."
      elsif row.kind == "result" && reason.include?("for a reason not found")
        hint = "Compare each return path with the written type, including implicit nil."
      end
      # A class test does not establish the elements of a collection,
      # an interface or the persistence of a record.
      name = row.type.delete_prefix("::")
      if %w[Integer String Symbol Float].include?(name)
        if row.kind == "result" || (reason == "the receiver can override its class check" && row.subject.start_with?("the result of "))
          hint = "Store the result once in x, then use `raise unless #{name} === x` immediately before returning x. The value can override is_a?."
        elsif row.kind == "argument" || (row.kind == "rule" && reason.start_with?("the value passed at "))
          hint = "At the caller, store the argument once in x and use `raise unless #{name} === x` immediately before passing x."
        end
      end
      location ||= "#{row.path}:#{row.line}"
      label = row.kind == "unread" ? "not verified" : "possible leak"
      example = "#{location}: #{label} (#{row.kind}) for #{row.subject} (written `#{row.type}`): #{reason}#{" (#{at})" if at}"
      example += "#{example.end_with?(".") ? "" : "."} #{hint}" if hint
      example
    end

    # These are one-based line numbers in the ungrouped JSON stream.
    #: (Array[Integer]) -> String
    def self.ranges(lines)
      lines.chunk_while { |a, b| b == a + 1 }.map do |part|
        part.one? ? part.first.to_s : "#{part.first}-#{part.last}"
      end.join(",")
    end

    # Replaying the rule without a call must also remove it from the
    # independent list of possible sites. Otherwise the replay reports the
    # very call just removed as one that the checker failed to read.
    #: (Hash[[String, bool], UnsharedObjects::Kept], String, bool, Set[[String, Integer]], ?except: String?) -> Hash[[String, bool], UnsharedObjects::Kept]
    def self.remaining(held, owner, singleton, gone, except: nil)
      return held if gone.empty? && !except

      key = [owner, singleton] #: [String, bool]
      sites = held.fetch(key, nil)
      return held unless sites

      calls = sites.calls.reject { gone.include?([_1, _2]) }.to_set
      maybe = sites.maybe.reject { gone.include?([_1, _2]) }.to_set
      named = except ? sites.named - [except] : sites.named
      { key => sites.with(calls:, maybe:, named:) }
    end


    # Every reason that keeps a method's parameters untyped, one after the
    # other: what the first one names is taken away and the rule is asked
    # again. The rule gives its first reason alone, and closing that one would
    # only show the next. A reason with no place is about code outside the
    # checked files, a library's or an unread file's, which are taken away as a
    # whole. Where nothing more can be taken away, that is said too.
    # @rbs method: Parameters::Method
    # @rbs names: Array[Parameters::Name]
    # @rbs calls: Array[Parameters::Call]
    # @rbs &decide: (Parameters::Method, Array[Parameters::Name], Array[Parameters::Call], bool unread, Set[[String, Integer]] gone, String? except) -> Array[Parameters::Decision]
    #: (Parameters::Method, Array[Parameters::Name], Array[Parameters::Call], ?limit: Integer) { (Parameters::Method, Array[Parameters::Name], Array[Parameters::Call], bool, Set[[String, Integer]], String?) -> Array[Parameters::Decision] } -> Hash[String, Array[String]]
    def self.behind(method, names, calls, limit: 40)
      return {} if limit <= 0

      # The first answer is common. Later answers need a separate set of
      # removed sites for each parameter. A call already reported for one
      # may still be waiting behind an earlier call for another.
      first = yield(method, names, calls, true, Set.new, nil)
      found = {} #: Hash[String, Array[String]]
      first.group_by(&:parameter).each do |parameter, initial|
        next unless initial.any?(&:reason)

        reasons = behind_parameter(method, names, calls, initial, limit) do |one, remaining, left, unread, gone, except|
          yield(one, remaining, left, unread, gone, except).select { _1.parameter == parameter }
        end
        found[parameter] = reasons unless reasons.empty?
      end
      found
    end

    #: (Parameters::Method, Array[Parameters::Name], Array[Parameters::Call], Array[Parameters::Decision], Integer) { (Parameters::Method, Array[Parameters::Name], Array[Parameters::Call], bool, Set[[String, Integer]], String?) -> Array[Parameters::Decision] } -> Array[String]
    def self.behind_parameter(method, names, calls, initial, limit)
      found = [] #: Array[String]
      gone = Set.new #: Set[[String, Integer]]
      except = nil #: String?
      unread = true
      limit.times do |round|
        rows = round.zero? ? initial : yield(method, names, calls, unread, gone, except)
        fresh = Set.new #: Set[[String, Integer]]
        left = rows.filter_map do |row|
          reason = row.reason or next
          # With every caller taken away, none is left, which says nothing.
          next if !gone.empty? && (reason.include?(Parameters::UNREACHED) || reason.start_with?("no call the checker read reaches it"))

          # The kept-object rule remembers a name without its sites.
          # Literal mentions are leads, not evidence that a call reaches
          # this receiver. Do not remove any calls at those lines.
          if reason.start_with?("a text calls ")
            bare = Parameters.called_as(method)
            except = bare
            sites = names.filter_map do |name|
              next unless name.name == bare && %w[symbol string].include?(name.how)

              "check whether `#{bare}` at #{name.path}:#{name.line} supplies the method name for an indirect call"
            end
            found |= sites
          end
          found |= [reason]
          reason.scan(PLACE) { |path, line| fresh << [path.to_s, line.to_i] }
          row.parameter
        end
        return found if left.empty?

        fresh -= gone
        # A place in a library is in no list of the app's calls.
        if method.open
          method = method.with(open: nil)
        elsif !fresh.empty?
          gone.merge(fresh)
          # Index the few reported sites instead of allocating a pair for every candidate.
          lines = {} #: Hash[String, Set[Integer]]
          fresh.each { |path, line| (lines[path] ||= Set.new) << line }
          names = names.reject { lines[_1.path]&.include?(_1.line) }
          calls = calls.reject { lines[_1.path]&.include?(_1.line) }
        elsif unread
          unread = false
        else
          found |= [HIDDEN]
          return found
        end
      end
      found << "more than #{limit} reasons, and the rest were not asked for"
      found
    end

    TEMPLATE = /(\.\w+\.\w+)\.rb(?=:\d+\z)/ #: Regexp

    # The rule stops at a reason that nothing here can take away.
    HIDDEN = "what else the rule says behind the reason above was not asked" #: String

    Inputs = Data.define(
      :mutations, #: Hash[String, Array[String]]
      :fillings, #: Hash[[String, String], Array[String]]
      :accessors, #: Array[Redefined::Definition]
      :methods, #: Array[Results::Method]
      :results, #: Array[Results::Result]
      :writes, #: Array[Results::Assignment]
      :settled #: Array[[String, String]]
    )

    # Once the first refusal agrees with the rule, remove just that value
    # and ask again. The type left over can itself exceed the written type.
    # Keep a refusal from an earlier stage alongside the exits. A lost
    # hash shape is reported only after the rule has visited every exit.
    class Inputs
      # @rbs @methods_by_name: Hash[String, Array[Results::Method]]
      # @rbs @results_by_name: Hash[String, Array[Results::Result]]
      # @rbs @writes_by_name: Hash[String, Array[Results::Assignment]]

      # Keep all definitions in source order, including duplicate bodies
      # and writes by other owners. Rebuild the groups for Data#with too.
      #: (mutations: Hash[String, Array[String]], fillings: Hash[[String, String], Array[String]], accessors: Array[Redefined::Definition], methods: Array[Results::Method], results: Array[Results::Result], writes: Array[Results::Assignment], settled: Array[[String, String]]) -> void
      def initialize(mutations:, fillings:, accessors:, methods:, results:, writes:, settled:)
        @methods_by_name = methods.group_by(&:name)
        @results_by_name = results.group_by(&:name)
        @writes_by_name = writes.group_by(&:name)
        super
      end

      #: (String, String, bool) -> Array[Results::Result]
      def bodies(owner, name, singleton)
        @results_by_name.fetch(name, []).select { _1.owner == owner && _1.singleton == singleton }
      end

      #: (String?, String, bool) -> Array[Results::Method]
      def implementations(owner, name, singleton)
        @methods_by_name.fetch(name, []).select { _1.owner == owner && _1.singleton == singleton }
      end

      #: (String) -> Array[Results::Assignment]
      def assignments(name) = @writes_by_name.fetch(name, [])

      #: (String, String, bool, String) -> [Array[String], String?]?
      def exits(owner, name, singleton, first)
        method = @methods_by_name.fetch(name, []).find { _1.owner == owner && _1.singleton == singleton }
        return unless method

        defs = bodies(owner, name, singleton)
        return unless defs.one?

        body = defs.first
        found = [] #: Array[String]
        # Keep the uncertainty about whether the block runs, then ask
        # what this implementation would return if it did run.
        if first.start_with?("it is defined in a block at ")
          _, reason = Results.verdict(method, [body], Set["#{body.path}:#{body.line}"])
          return unless reason == first

          found << first
        end
        loop do
          type, reason = Results.verdict(method, [body], Set.new)
          found << first if found.empty? && reason != first
          return [found + [reason], nil] if reason && reason.include?(Results::KEYS_LOST)
          return [found, type] unless reason
          return unless reason.start_with?("the value its body ends with", "a value it returns")

          found << reason
          if reason.start_with?("the value its body ends with")
            return if body.body == "bot"

            body = body.with(body: "bot")
          else
            rest = body.returns.dup
            at = rest.index { |value| Results.unwritten(value, selfs: true) }
            return unless at

            rest.delete_at(at)
            body = body.with(returns: rest)
          end
          return [found, nil] if body.body == "bot" && body.returns.empty?
        end
      end

      #: (String, String, String) -> [Array[String], String?]?
      def stores(owner, name, first)
        left = assignments(name).dup
        # A mixin or a subclass may share this variable. Without the
        # rule's family table we cannot tell which writes reach it.
        return if left.empty? || left.any? { _1.owner != owner }

        found = [] #: Array[String]
        ready = settled.include?([owner, name])
        loop do
          type, reason = Results.variable(left, false, ready)
          return if found.empty? && reason != first
          return [found, type] unless reason

          write = left.find { Results.write_reason(_1) == reason }
          return unless write

          found << reason
          left.delete(write)
          return [found, ready ? nil : "nil"] if left.empty?
        end
      end
    end

    Early = Data.define(
      :variables, #: Array[Assigned::Variable]
      :openings #: Hash[String, String]
    )

    # A keyword with the same required type across caller overloads
    # can be checked without selecting a particular overload.
    #: (HandLines::Claim, RBS::Source::RBS) -> bool
    def self.shared_keyword?(claim, source)
      name = claim.parameter
      return false unless name && !claim.number && claim.type.start_with?("::")

      locator = RBS::Locator.new(buffer: source.buffer, dirs: source.directives, decls: source.declarations)
      member = locator.find(line: claim.line, column: claim.column).grep(RBS::AST::Members::MethodDefinition).first
      return false unless member.is_a?(RBS::AST::Members::MethodDefinition) && member.overloads.size > 1 && !member.overloading?

      # The synthetic block returning the body-only marker checks the
      # implementation. Its untyped slot is not another caller contract.
      checked = false
      member.overloads.each do |overload|
        function = overload.method_type.type
        return false unless function.is_a?(RBS::Types::Function)
        slot = function.required_keywords[name.to_sym]&.type
        block = overload.method_type.block
        next if slot.is_a?(RBS::Types::Bases::Any) && block&.required && block.type.is_a?(RBS::Types::UntypedFunction) &&
                block.type.return_type.to_s == "::#{Interfaces::NAMESPACE}::#{Interfaces::ALONE}"

        return false unless slot && slot.to_s == claim.type
        checked = true
      end
      checked
    end

    # A method's own unbounded variable accepts the value supplied at
    # this call. A receiver parameter or a bounded variable need not.
    #: (HandLines::Claim, RBS::Source::RBS) -> bool
    def self.free_writer_input?(claim, source)
      locator = RBS::Locator.new(buffer: source.buffer, dirs: source.directives, decls: source.declarations)
      nodes = locator.find(line: claim.line, column: claim.column)
      method = nodes.grep(RBS::MethodType).first
      return false unless method.is_a?(RBS::MethodType) && method.type_params.one?

      variable = method.type_params.first
      return false if variable.upper_bound_type || variable.name.to_s != claim.type

      function = method.type
      return false unless function.is_a?(RBS::Types::Function) && function.required_positionals.one?

      return false unless function.each_param.one? && !function.forwarding
      block = method.block
      return false if block && (block.required || !block.type.is_a?(RBS::Types::UntypedFunction) || !block.type.return_type.is_a?(RBS::Types::Bases::Any))

      input = function.required_positionals.first.type
      input.is_a?(RBS::Types::Variable) && input.name == variable.name && function.return_type == input
    end

    # Match the resolved type back to the original declaration by its
    # source position. Keep the spelling the author used in the report.
    # A relative Card inside Desk can mean Desk::Card or a class in an
    # enclosing namespace, even when ::Card is also declared.
    #: (HandLines::signatures) -> Hash[[String, Integer, Integer], String]
    def self.guard_types(signatures)
      env = RBS::Environment.new
      signatures.each_key do |path|
        env.add_source(HandLines.source(path, signatures.fetch(path)))
      end
      types = {} #: Hash[[String, Integer, Integer], String]
      env.resolve_type_names.each_rbs_source do |source|
        path = source.buffer.name.to_s
        source.declarations.each do |decl|
          HandLines.claimed(decl, "", path).compact.each do |line|
            types[[path, line.line, line.column]] = line.type
          end
        end
      end
      types
    rescue RBS::BaseError
      # A broken or conflicting declaration cannot justify a guard.
      {}
    end

    # @rbs signatures: Hash[String, String]
    # @rbs judged: Judged
    # @rbs files: ^() -> Array[String]
    # @rbs wanted: Array[String]
    # @rbs &text: (String) -> String?
    #: (Hash[String, String], Judged, Early, ?files: ^() -> Array[String], ?wanted: Array[String]) { (String) -> String? } -> [Array[HandLines::Claim], Array[Leak], Array[[HandLines::Claim, String]], Set[[HandLines::Claim, String]]]
    def self.of(signatures, judged, early, files: -> { [] }, wanted: [], &text)
      sources = HandLines.sources(signatures)
      claims = HandLines.claims(sources, true)
      possible = possible_writers(claims, files, &text)
      resolved = guard_types(sources)
      roots = Roots.new(judged.seen[1], judged.seen[0], judged.classes, judged.records, judged.class_tests, judged.nested, judged.unmixed, &text)
      # A self?. declaration gives two methods the same source position.
      seen = HandLines.of(sources, judged.seen[0], judged.seen[2], judged.seen[1], &text).to_h { [[_1.path, _1.line, _1.column, _1.subject], _1] }
      guards = roots.guarded_sites(judged.seen[1])
      rules = Rules.new(judged, early, roots)
      # HandLines goes by the method that a call reached. One that the checker
      # refused, or whose receiver has no type, reached none.
      unmatched = judged.seen[1].select { _1.reached.empty? }.group_by { _1.name == "new" ? "initialize" : _1.name }
      entries = [] #: Array[[HandLines::Claim, String]]
      first_arguments = nil #: Hash[[String, String, bool], Array[HandLines::Claim]]?
      # Only the claims of the wanted files are judged, since that takes most
      # of the time where a project has many. Each is still judged against
      # all of them.
      asked = wanted.empty? ? claims : claims.select { wanted.include?(_1.path) }
      leaks = asked.flat_map do |claim|
        if claim.kind == "argument" && claim.number == 0 && judged.writers.include?(["::#{claim.owner}", claim.name, claim.singleton])
          next [] if free_writer_input?(claim, HandLines.source(claim.path, sources.fetch(claim.path)))
        end
        if claim.kind == "result" && judged.writers.include?(["::#{claim.owner}", claim.name, claim.singleton])
          by_writer = first_arguments ||= claims.select { _1.kind == "argument" && _1.number == 0 }.group_by do |input|
            [input.owner, input.name, input.singleton] #: [String, String, bool]
          end
          inputs = by_writer.fetch([claim.owner, claim.name, claim.singleton], [])
          # Only the result follows from the parameter. Keep every caller.
          next [] if inputs.one? && inputs.first.type == claim.type
        end
        # The comparison at the attribute's column concerns storage only.
        accessor = %w[reader writer].include?(claim.kind)
        line = seen[[claim.path, claim.line, claim.column, claim.subject]] unless accessor
        shared_delivery = false
        if claim.kind == "other" && claim.parameter && !claim.number && judged.mailers.key?(["::#{claim.owner}", claim.name])
          argument = claim.with(kind: "argument")
          routes = judged.mailers.fetch(["::#{claim.owner}", claim.name])
          identified = judged.seen[1].all? { _1.name != claim.name || _1.reached.intersect?(routes) }
          if identified && forwarded_keyword?(argument, judged.mailers, judged.seen[1]) && shared_keyword?(claim, HandLines.source(claim.path, sources.fetch(claim.path)))
            shared_delivery = true
            claim = argument
          end
        end
        # A shared overload result needs no choice of argument list. Require
        # every observed exit to match, then keep the ordinary rule checks.
        if claim.kind == "other" && claim.subject.start_with?("the result of ")
          siblings = claims.select { _1.path == claim.path && _1.subject == claim.subject }
          if siblings.size > 1 && siblings.all? { _1.type == claim.type }
            exits = HandLines.return_sites(roots.method_sites(claim))
            if !exits.empty? && exits.all? { |_, _, given| given == claim.type }
              line = HandLines.observed(claim.path, claim.line, claim.column, claim.type, claim.subject, exits)
              claim = claim.with(kind: "result")
            end
          end
        end
        role = claim.kind
        claim = claim.with(kind: role == "reader" ? "result" : "argument") if accessor
        type = resolved.fetch([claim.path, claim.line, claim.column], "")
        # Generated declarations are outside the handwritten environment.
        # Do not infer a top-level spelling if the implementation also
        # declares that short name under a namespace.
        if !claim.type.start_with?("::") && type == "::#{claim.type}" && judged.nested.include?(claim.type)
          type = ""
        end
        guard = claim.with(type:)
        found = [] #: Array[[String, String?, String]]
        found.concat(values(claim, line, roots)) if line
        found << ["unread", nil, UNSEEN] if (line.nil? || (line.agree.zero? && line.open.empty?)) && !%w[other rest relation yield].include?(claim.kind)
        if claim.kind == "argument"
          missing = unmatched.fetch(claim.name, [])
          if found.one? && found.first.last == UNSEEN && delivered_job?(claim, judged.jobs, judged.parents, missing, judged.seen[1])
            found.clear
          else
            found.concat(missing.filter_map { |call| missed(claim, call) })
          end
        end

        # Compare a relative interface only after resolving its namespace.
        compared = claim.type.match?(/\A_[A-Z]\w*\z/) && type.start_with?("::") ? guard : claim
        said = claim.kind == "yield" ? roots.yields(claim) : rules.of(compared, line)
        if claim.kind == "store" && !claim.singleton && said.any? { _1.first == "early" } && roots.guarded_write?(guard, judged.inputs)
          # A constructor refusal about allocation, inheritance or another
          # path is independent of the guard and must survive.
          said.reject! { |kind, _, reason| kind == "early" && reason.start_with?("::#{claim.owner}#") && reason.end_with?(" reads it before a write") }
        end
        # The rule names why no value was seen, where it says anything.
        found.reject! { |kind, _, what| kind == "unread" && what == UNSEEN } if (accessor && !said.empty?) || found.size > 1 || said.any? { |kind, _, what| %w[rule other].include?(kind) && (claim.kind != "argument" || what.match?(/no call the checker read|passe[sd]|leaves it to its default/)) }
        # Where the rule names the same call, its reason says the same twice.
        found.reject! { |kind, at, what| kind == "argument" && what.end_with?("passes `untyped`") && said.any? { |_, _, other| other.include?(at.to_s) } }
        # The rule may have widened a checked local in the round without
        # the handwritten signatures. Keep every other reason at that call.
        if claim.kind == "argument"
          said.reject! do |kind, place, what|
            next false unless kind == "rule" && place && what == "the value passed at #{place} is untyped"

            file, _, number = place.rpartition(":")
            roots.checked_argument?(guard, file, number.to_i) || (shared_delivery && judged.seen[1].any? do |call|
              call.path == file && call.line == number.to_i && call.name == claim.name &&
                call.reached.intersect?(judged.mailers.fetch(["::#{claim.owner}", claim.name]))
            end)
          end
        end
        # An unresolved receiver may dispatch elsewhere. If the slot
        # is supplied and fits either way, keep only independent reasons.
        unreachable = said.any? { |kind, _, why| kind == "rule" && why == Parameters::UNREACHED }
        if claim.kind == "argument" && (unreachable || found.any? { _1.last == UNSEEN })
          candidates = unmatched.fetch(claim.name, []).select do |call|
            claim.name != "initialize" || call.receiver_type == "singleton(::#{claim.owner})"
          end
          unless candidates.empty?
            found.reject! { _1.last == UNSEEN }
            candidates.each do |call|
              if said.empty? && compatible_slot?(claim, call)
                roots.checked_argument?(claim, call.path, call.line)
                next
              end

              place = "#{call.path}:#{call.line}".sub(TEMPLATE, "\\1")
              found << ["unread", place, "check whether this call of `#{call.name}` reaches the declared method and supplies this parameter"]
            end
          end
        end
        if claim.kind == "store" && claim.singleton && said.any? { _1.first == "unread" }
          writes = judged.seen[2].select { _1.singleton && _1.owner == "::#{claim.owner}" && _1.name == claim.name }
          unless writes.empty?
            said.reject! { _1.last == NO_WRITE }
            writes.each do |write|
              found << ["unread", "#{write.path}:#{write.line}", "check this write of `#{write.type}` on the class object and reads before initialization"]
            end
          end
        end
        if claim.kind == "store"
          places = judged.outside_writes
          places.fetch(claim.name, Set.new).each do |at|
            found << ["unread", at, "check whether this unchecked write or writer for `#{claim.name}` can reach `#{claim.owner}`"]
          end
          places.fetch(nil, Set.new).each do |at|
            found << ["unread", at, "check whether this unchecked operation can change `#{claim.name}` of `#{claim.owner}`"]
          end
        end
        if claim.kind == "argument" && claim.number == 0
          possible.fetch(claim.name, []).each do |place|
            found << ["unread", place, "check whether this assignment calls `#{claim.owner}#{claim.singleton ? "." : "#"}#{claim.name}` and what value it passes"]
          end
        end
        if claim.kind == "result" && claim.type == "nil" && (!found.empty? || !said.empty?)
          sites = judged.seen[0].select { _1.owner == "::#{claim.owner}" && _1.name == claim.name && _1.singleton == claim.singleton }
          if sites.one? && roots.nil_exits?(claim, sites.first)
            found.reject! { |kind, _, why| kind == "result" && why.start_with?("the body is untyped even though ") }
            said.reject! { |kind, at, why| kind == "rule" && at == "#{sites.first.path}:#{sites.first.line}" && why.start_with?("the value its body ends with (") && why.include?("is untyped") }
          end
        end
        if claim.kind == "result" && !claim.singleton && found.one? && said.empty? && found.first.last.start_with?("check the previous value of `@")
          found.clear if roots.checked_cache?(claim, judged, found.first[1])
        end
        if claim.kind == "argument" && claim.number && found.empty? && said.one?
          default_kind, default_at, default_reason = said.first
          if default_kind == "rule" && default_at && default_reason == "the call at #{default_at} leaves it to its default" && roots.checked_options?(claim, judged.seen[0], judged.seen[1], default_at)
            said.clear
          end
        end
        found.concat(said)
        key = claim.name == "initialize" ? "::#{claim.owner}.new" : "::#{claim.owner}#{claim.singleton ? "." : "#"}#{claim.name}"
        guards.fetch([claim.kind, key], []).each do |at, why|
          found << ["unread", at, why]
        end
        if !found.empty? && %w[argument rest].include?(role)
          entry = roots.entry(guard, judged) do |reason|
            # Keep every original site. Replace the generic suggestion
            # where present, otherwise explain the check on one row only.
            index = found.index { |kind, _, why| kind == "unread" && why.start_with?("check `#{claim.parameter}` at entry") }
            kind, at, why = found.fetch(index || 0)
            found[index || 0] = [kind, at, index ? reason : "#{why}. #{reason}"]
          end
          if entry
            site, writes = entry
            entries << [claim, site]
            found.clear
            writes.each { |at| found << ["unread", at, "check this write or possible change to `#{claim.parameter}` after its entry check"] }
          end
        end
        if found.one? && found.first.last == UNSEEN && forwarded_keyword?(claim, judged.mailers, judged.seen[1])
          next []
        end
        found.uniq.map do |kind, at, what|
          if kind == "rule" && what.start_with?("the value written at ", "the value passed at ") && what.include?("is untyped")
            model = claim.type.split(" & ").first.to_s.delete_prefix("::")
            if judged.records.include?("::#{model}") && claim.type == Signatures.unsaved(model)
              what = "#{what}. Unsaved records are allowed. Check for a #{model} test on the same value, with no reassignment before this site"
            end
          end
          what = "#{role} #{claim.name}: #{what}" if accessor
          what = "#{what}. Check the argument at the call site" if kind == "argument"
          Leak.new(path: claim.path, line: claim.line, type: claim.type, subject: claim.subject, kind:, at:, what:)
        end
      end
      [claims.reject { %w[reader writer].include?(_1.kind) }, leaks, entries, roots.caller_checks]
    end

    NO_WRITE = "no write of it was read, so a read of it may give nil" #: String
    # A failed direct call on a sibling cannot reach this job. Require
    # independent evidence from every class delivery to the target.
    #: (HandLines::Claim, Set[String], Hash[String, String?], Array[Parameters::Call], Array[Parameters::Call]) -> bool
    def self.delivered_job?(claim, jobs, parents, missing, calls)
      return false unless claim.name == "perform" && !claim.singleton && claim.number == 0

      owner = "::#{claim.owner}"
      parent = parents[claim.owner]
      return false unless parent && jobs.include?(owner)
      return false unless missing.all? do |call|
        receiver = call.receiver_type.to_s
        sibling = receiver.delete_prefix("(").delete_suffix(" | nil)")
        sibling != owner && jobs.include?(sibling) && parents[sibling.delete_prefix("::")] == parent
      end

      seen = false
      calls.each do |call|
        route = case call.name
                when "perform_now" then "::ActiveJob::Execution::ClassMethods#perform_now"
                when "perform_later" then "::ActiveJob::Enqueuing::ClassMethods#perform_later"
                else next
                end
        receiver = call.receiver_type.to_s
        next if jobs.any? { |job| job != owner && receiver == "singleton(#{job})" }
        return false unless receiver == "singleton(#{owner})" && call.kind == "typed" && call.reached == [route] && compatible_slot?(claim, call)
        seen = true
      end
      seen
    end

    # Count only mailer calls identified by the existing delivery analysis.
    #: (HandLines::Claim, Hash[[String, String], Array[String]], Array[Parameters::Call]) -> bool
    def self.forwarded_keyword?(claim, mailers, calls)
      return false unless claim.kind == "argument" && !claim.singleton && !claim.number

      routes = mailers.fetch(["::#{claim.owner}", claim.name], [])
      return false if routes.empty?

      sent = calls.select { _1.name == claim.name && _1.reached.intersect?(routes) }
      !sent.empty? && sent.all? { _1.kind == "typed" && _1.reached.one? && compatible_slot?(claim, _1) }
    end

    UNSEEN = "no value was compared with it" #: String

    #: (HandLines::Claim, Parameters::Call) -> bool
    def self.compatible_slot?(claim, call)
      return false if call.spread || call.placed
      given = claim.number ? call.arguments[claim.number]&.last : call.keywords[claim.parameter.to_s]
      return false unless given && !given.empty? && !given.match?(/\b(?:untyped|bot)\b/)

      Rules.outside(given, claim.type).empty?
    end

    # What a call that reached no method may still bring to a parameter: nil
    # where it passes nothing there, or only what the line says.
    # @rbs claim: HandLines::Claim
    # @rbs call: Parameters::Call
    #: (HandLines::Claim, Parameters::Call) -> [String, String?, String]?
    def self.missed(claim, call)
      receiver = call.receiver_type.to_s
      return if claim.name == "initialize" && receiver != "singleton(::#{claim.owner})"

      given = claim.parameter && call.keywords[claim.parameter]
      given ||= call.arguments[claim.number || 0]&.last if claim.number
      if given.nil?
        return if call.spread.nil?

        given = "untyped"
      end
      return if Rules.outside(given, claim.type).empty?

      at = "#{call.path}:#{call.line}".sub(TEMPLATE, "\\1")
      why = ["", "untyped"].include?(receiver) ? "a call of `#{call.name}` that the checker follows to no method" : "the checker refuses the call of `#{call.name}` on `#{receiver}`, which"
      ["argument", at, "#{why} passes `#{given}`"]
    end

    # The values with no type that come to a line, each by what it stands on.
    # @rbs claim: HandLines::Claim
    # @rbs line: HandLines::Line
    # @rbs roots: Roots
    #: (HandLines::Claim, HandLines::Line, Roots) -> Array[[String, String?, String]]
    def self.values(claim, line, roots)
      line.open.flat_map do |place|
        path, _, number = place.rpartition(":")
        # What the checker reads of a template lies at its path with .rb.
        if place.match?(TEMPLATE)
          passed = [claim.kind, place.sub(TEMPLATE, "\\1"), "what the template passes there has no type"] #: [String, String?, String]
          next [passed]
        end

        roots.of(claim, path, number.to_i).map { |at, what| [claim.kind, at, what] } #: Array[[String, String?, String]]
      end
    end

    # A compound assignment may show only a reader call. A multiple
    # assignment may show a writer with no argument or receiver type.
    # A matching name alone never establishes which method was reached.
    #: (Array[HandLines::Claim], ^() -> Array[String]) { (String) -> String? } -> Hash[String, Array[String]]
    def self.possible_writers(claims, files)
      names = claims.filter_map do |claim|
        claim.name if (claim.kind == "writer" || claim.kind == "argument") && claim.number == 0 && claim.name.match?(/[\w[:^ascii:]]=\z/)
      end.to_set
      sites = {} #: Hash[String, Array[String]]
      return sites if names.empty?

      pattern = Regexp.union(names.map { _1.delete_suffix("=") })
      files.call.each do |file|
        source = yield file
        next unless source && source.match?(pattern)

        tree = Trees.of(source)
        next unless tree.success?

        tree.value.breadth_first_search do |node|
          case node
          when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
            name = Outline.taken_names(node).first
            (sites[name] ||= []) << "#{file}:#{(node.message_loc || node.location).start_line}" if name && names.include?(name)
          end
          false
        end
      end
      sites.transform_values do |places|
        places.uniq.sort_by do |place|
          path, _, line = place.rpartition(":")
          [path, line.to_i]
        end
      end
    end

    # What the rules say of a written line.
    class Rules
      # @rbs @early: Early
      # @rbs @judged: Judged
      # @rbs @roots: Roots
      # @rbs @methods: Hash[[String, String, bool], Results::Decision]
      # @rbs @variables: Hash[[String, String], Results::Variable]
      # @rbs @assignments: Hash[[String, bool], Array[Results::Assignment]]?
      # @rbs @parameters: Hash[[String, String, String], Parameters::Decision]
      # @rbs @fills: Array[[Parameters::Call, Array[String]]]?
      # @rbs @writer_sites: Hash[[String, String], Array[String]]?

      # Use the owner in the reason: a related class may supply the writer.
      # The checker has no def for a method made by attr_writer.
      #: () -> Hash[[String, String], Array[String]]
      def writer_sites
        @writer_sites ||= begin
          sites = {} #: Hash[[String, String], Array[String]]
          @judged.inventory.each do |site|
            next unless site.singleton == false && %w[attr_writer attr_accessor attr].include?(site.label)

            site.owners&.each do |owner|
              site.names&.each do |name|
                next unless name.end_with?("=")

                (sites[["::#{owner}", "@#{name.delete_suffix("=")}"]] ||= []) << "#{site.path}:#{site.line}"
              end
            end
          end
          sites
        end
      end
      private :writer_sites

      # A reason that says again what HandLines shows by its place.
      SAID = /\A(?:the value its body ends with|a value it returns)\b.* (?:is|has) untyped\b|passes? (?:an )?untyped|\bis untyped\b/ #: Regexp

      DEFAULTED = /\Athe call at \S+ leaves it to its default\z/ #: Regexp

      # @rbs judged: Judged
      #: (Judged, Early, Roots) -> void
      def initialize(judged, early, roots)
        @roots = roots
        @early = early
        @judged = judged
        @methods = judged.decisions.methods.to_h { [[_1.owner.delete_prefix("::"), _1.name, _1.singleton], _1] }
        @variables = judged.decisions.variables.to_h { [[_1.owner.delete_prefix("::"), _1.name], _1] }
        @parameters = judged.decisions.parameters.to_h { [[_1.owner.delete_prefix("::"), _1.method, _1.parameter], _1] }
      end

      # @rbs claim: HandLines::Claim
      # @rbs line: HandLines::Line?
      #: (HandLines::Claim, HandLines::Line?) -> Array[[String, String?, String]]
      def of(claim, line)
        method = claim.singleton ? "self.#{claim.name}" : claim.name.to_s
        row = case claim.kind
              when "result" then @methods.fetch([claim.owner, claim.name, claim.singleton], nil)
              when "store" then @variables.fetch([claim.owner, claim.singleton ? "self.#{claim.name}" : claim.name], nil)
              when "argument" then @parameters.fetch([claim.owner, method, claim.parameter.to_s], nil)
              when "relation"
                why = case claim.parameter
                      when "class alias", "module alias" then "check that #{claim.owner} and #{claim.type} name the same Ruby object"
                      when "block self" then "check the receiver at calls that run the block with another self, including instance_exec and instance_eval"
                      when "superclass" then "check the superclass in the Ruby class declaration"
                      when "self type" then "check every object that can receive this module's methods"
                      when "interface member" then "check each implementation of this interface member"
                      else "check whether Ruby supplies the declared #{claim.parameter} and its methods"
                      end
                return [["unread", "#{claim.path}:#{claim.line}", why]]
              else return [["unread", nil, "a line of this form is not asked about"]]
              end
        return [["unread", nil, unasked(claim)]] unless row
        return wider(claim, row.type, line) if row.type

        reasons = claim.kind == "argument" ? @judged.more.fetch([claim.owner, method, claim.parameter.to_s], []) : [] #: Array[String]
        first = row.reason.to_s
        owner = "::#{claim.owner}"
        inputs = @judged.inputs
        more = if claim.kind == "store"
                 inputs&.stores(owner, claim.name, first)
               elsif claim.kind == "result"
                 if (reader = first.match(/\A(it is Ruby's attribute reader of (@\w+), which stays untyped: )(.*)\z/))
                   sites = inputs&.fillings&.fetch([owner, reader[2].to_s], [])
                   values = if sites && sites.include?(reader[3].to_s.delete_suffix(", so sigfactory leaves its parameters untyped"))
                              [sites, nil]
                            else
                              inputs&.stores(owner, reader[2].to_s, reader[3].to_s)
                            end #: [Array[String], String?]?
                   [values[0].map { |why| "#{reader[1]}#{why}" }, values[1]] if values
                 else
                   if inputs && (changes = inputs.mutations[first])
                     [changes, nil]
                   elsif inputs && first.start_with?("the checker read no def")
                     sites = inputs.accessors.select { _1.owners&.include?(claim.owner) && _1.names&.include?(claim.name) && (_1.singleton.nil? || _1.singleton == claim.singleton) }
                     unless sites.empty?
                       sources = sites.map { |site| "#{site.label} at #{site.path}:#{site.line} reads @@#{claim.name}, whose initial value and later writes through #{claim.name}= must satisfy the result type" }
                       @judged.seen[1].each do |call|
                         sources << "a call of #{call.name} at #{call.path}:#{call.line} may replace @@#{claim.name}" if call.name == "#{claim.name}="
                       end
                       [sources, nil]
                     end
                   else
                     inputs&.exits(owner, claim.name, claim.singleton, first)
                   end
                 end
               end #: [Array[String], String?]?
        reasons = more ? more[0] : [first] if reasons.empty?
        # No ordinary call remains to inspect. A caller outside the
        # checked code can still supply any value, even through a name.
        # Point at each matching definition, never at an unrelated method.
        if claim.kind == "argument" && reasons.last == HIDDEN && reasons[-2]&.start_with?(Parameters::UNREACHED)
          definitions = @roots.method_sites(claim)
          reasons = reasons.take(reasons.size - 1) unless definitions.empty?
        end
        told = (line&.open || []).to_set { _1.sub(TEMPLATE, "\\1") }
        rows = [] #: Array[[String, String?, String]]
        reasons.each do |reason|
          if reason == HIDDEN
            rows << ["unread", nil, HIDDEN]
            next
          end

          at = reason[PLACE]
          next if reason.match?(SAID) && (at ? told.include?(at) : !told.empty?)

          why = reason.sub(/, so sigfactory leaves (?:it|its result|its parameters) untyped\z/, "")
          if !at && (claim.kind == "store" || claim.kind == "result") &&
             (writer = why.match(/an attribute writer on (\S+) can store other values in (@[[:word:]]+)\z/))
            places = writer_sites.fetch([writer[1].to_s, writer[2].to_s], [])
            unless places.empty?
              places.uniq.each { |place| rows << ["rule", place, why] }
              next
            end
          end
          rows << ["rule", at, why]
        end
        definitions&.each do |body|
          advice = if @judged.records.include?("::#{claim.type.delete_prefix("::").delete_suffix("?")}")
                     "check that `#{claim.parameter}` is a saved record before passing it. A class check at entry also accepts unsaved records"
                   else
                     "check `#{claim.parameter}` at entry to `#{claim.name}` with a raising class check, or check each value before passing it"
                   end
          rows << ["unread", "#{body.path}:#{body.line}", advice]
        end
        # Such calls all bring one value, the default's, so one row says it.
        left, rows = rows.partition { _1.last.match?(DEFAULTED) }
        rows.concat(left.first(1).map { |kind, at, what| [kind, at, left.size > 1 ? "#{what}, as #{left.size - 1} more do" : what] })
        rows.concat(wider(claim, more[1], line)) if more && more[1]
        rows << ["unread", nil, HIDDEN] if !more && claim.kind != "argument" && !rows.empty?
        rows
      end

      # @rbs claim: HandLines::Claim
      #: (HandLines::Claim) -> String
      def unasked(claim)
        case claim.kind
        when "store" then NO_WRITE
        when "argument" then "no rule follows the callers of this parameter"
        else "no rule was asked about it"
        end
      end

      # A type the rules give that has an arm the written one lacks.
      # @rbs claim: HandLines::Claim
      # @rbs type: String
      # @rbs line: HandLines::Line?
      #: (HandLines::Claim, String, HandLines::Line?) -> Array[[String, String?, String]]
      def wider(claim, type, line)
        return [] if type == "void"

        open, extra = self.class.outside(type, claim.type).partition { _1.match?(/\buntyped\b/) }
        # A value with no type is asked for where it comes to the line. What
        # is put into a list or a hash later comes to no line, and only the
        # rule tells of it.
        rows = open.any? { _1.include?("[") || _1.include?("{") } || (!open.empty? && (line.nil? || line.open.empty?)) ? held(claim, type) : [] #: Array[[String, String?, String]]
        return rows if extra.empty?
        if extra == ["nil"] && claim.kind == "store"
          variable = @early.variables.find { _1.owner.delete_prefix("::") == claim.owner && _1.name == claim.name }
          reason = variable&.reason
          at = "#{variable.path}:#{variable.line}" if variable && variable.path && variable.line
          if reason == Assigned::Verdict::CONSTRUCTION && !@early.openings.empty?
            @early.openings.each { |place, why| rows << ["early", place, why] }
            return rows
          end
          return rows << ["early", at, reason || "the rules give a nil too: a read may come before the first write, or no `initialize` ran for the object"]
        end

        if claim.kind == "store"
          # A wider type can also come from a rule with no matching write.
          # Keep the unlocated warning for any arm the assignments do not explain.
          writes = @assignments ||= @judged.seen[2].group_by do |write|
            [write.name, write.singleton] #: [String, bool]
          end
          missing = extra
          elsewhere = false
          writes.fetch([claim.name, claim.singleton], []).each do |write|
            arms = self.class.arms(write.type) & extra
            next if arms.empty?

            # A mixin or subclass may write the same arm as a local method.
            # The shared type alone cannot tell which other owners reach us.
            if write.owner.to_s.delete_prefix("::") != claim.owner
              elsewhere = true
              next
            end
            rows << ["other", "#{write.path}:#{write.line}", "the rules give `#{type}`"]
            missing -= arms
          end
          if elsewhere && missing.empty?
            rows << ["unread", nil, "check whether writes to `#{claim.name}` in other classes or modules also reach these objects"]
          end
          return rows.uniq if missing.empty?
        end
        rows << ["other", nil, "the rules give `#{type}`"]
      end

      # The methods that put a value into what they are called on.
      FILLS = %w[<< push append unshift prepend insert concat replace fill []= store add merge! update merge add? default=].to_set.freeze #: Set[String]

      # Keep each call once, in checker order, even when several arms match.
      #: () -> Array[[Parameters::Call, Array[String]]]
      def possible_fills
        @fills ||= @judged.seen[1].filter_map do |call|
          next unless FILLS.include?(call.name) && call.receiver_type
          next unless call.spread || (call.arguments.filter_map(&:last) + call.keywords.values).any? { _1.to_s.match?(/\buntyped\b/) }

          arms = self.class.arms(call.receiver_type.to_s).select { _1.include?("[") }
          [call, arms] unless arms.empty?
        end
      end
      private :possible_fills

      # What a list or a hash of the line may come to hold. The calls are found
      # by the type of their receiver, since the line may be reached under
      # any name. A list that goes by a local with no type, or a send, is not
      # found so, and the rule's own word stands behind the calls for these.
      # @rbs claim: HandLines::Claim
      # @rbs type: String
      #: (HandLines::Claim, String) -> Array[[String, String?, String]]
      def held(claim, type)
        written = self.class.arms(claim.type)
        fills = possible_fills.filter_map { |call, arms| call if arms.intersect?(written) }
        rows = fills.map { ["fill", "#{_1.path}:#{_1.line}".sub(TEMPLATE, "\\1"), "`#{_1.name}` puts a value with no type into a `#{_1.receiver_type}`"] } #: Array[[String, String?, String]]
        rows << ["fill", nil, "the rules give `#{type}`: code may change what it holds in a way that is not followed"]
      end

      # A class covers its literals. The converse would hide a different
      # literal of the same class, or a value known only by its class.
      #: (String, String) -> Array[String]
      def self.outside(given, written)
        allowed = arms(written)
        (arms(given) - allowed).reject do |arm|
          case arm
          when /\A["']/ then allowed.include?("String")
          when /\A:(?!:)/ then allowed.include?("Symbol")
          when /\A-?\d+\z/ then allowed.include?("Integer")
          else false
          end
        end
      end

      # @rbs type: String
      #: (String) -> Array[String]
      def self.arms(type)
        text = type.strip
        # An escaped quote can hide a bar inside a literal. Let the RBS
        # parser find the alternatives before comparing their spellings.
        if text.include?("\\")
          begin
            parsed = RBS::Parser.parse_type(text)
            case parsed
            when RBS::Types::Union then return parsed.types.flat_map { arms(_1.to_s) }
            when RBS::Types::Optional then return arms(parsed.type.to_s) + ["nil"]
            else return [text]
            end
          rescue RBS::ParsingError
            return [text]
          end
        end
        text = "#{text.delete_suffix("?").delete_prefix("(").delete_suffix(")")} | nil" if text.end_with?("?")
        Results.arms(text).flat_map do |arm|
          next ["nil"] if arm == "::NilClass"
          next %w[true false] if arm.delete_prefix("(").delete_suffix(")") == "bool"
          next arms(arm.delete_suffix("?")) + ["nil"] if arm.end_with?("?")
          next [arm] if arm.start_with?('"', "'") || (arm.start_with?(":") && !arm.start_with?("::"))

          # Keep a standalone interface, including its namespace. Otherwise
          # two unrelated absolute interface names would both become empty.
          next [arm] if arm.match?(/\A::(?:[A-Z]\w*::)*_[A-Z]\w*\z/)

          # What sigfactory adds to a class with & makes it narrower. One checker
          # writes a union in a list with parentheses and a person without.
          [arm.split(" & ").reject { _1.include?("::_") || _1.include?("Sigfactory") }.first.to_s.gsub(/(?<![\w:])::/, "").delete("()")]
        end
      end
    end

    # What a value with no type stands on: the call whose result nothing
    # types, followed through the receiver, the arguments that choose the
    # result, the locals, and the branches of the def around it.
    class Roots
      # @rbs @guards: Hash[[String, Integer], [Prism::UnlessNode, Prism::CallNode]]?
      # @rbs @last_source: String?
      # @rbs @last_tree: Prism::ProgramNode?
      # @rbs @definitions: Hash[[String, Integer], Array[Prism::DefNode]]?
      # @rbs @inventory: Array[Redefined::Definition]?
      # @rbs @literal: Hash[String, Array[Integer]]
      # @rbs @other: Array[Integer]
      # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs @results: Hash[[String, Integer], Array[Results::Result]]
      # @rbs @method_sites: Hash[[String?, String, bool], Array[Results::Result]]
      # @rbs @class_tests: ClassTests?
      # @rbs @records: Set[String]
      # @rbs @classes: Set[String]
      # @rbs @nested: Set[String]
      # @rbs @unmixed: Set[String]?
      # @rbs @text: ^(String) -> String?

      attr_reader :caller_checks #: Set[[HandLines::Claim, String]]

      # @rbs calls: Array[Parameters::Call]
      # @rbs results: Array[Results::Result]
      # @rbs &text: (String) -> String?
      #: (Array[Parameters::Call], Array[Results::Result], Set[String], Set[String], ?ClassTests?, ?Set[String], ?Set[String]?) { (String) -> String? } -> void
      def initialize(calls, results, classes, records, class_tests = nil, nested = Set.new, unmixed = nil, &text)
        @literal = {}
        @other = []
        @definitions = nil
        @unmixed = unmixed
        @nested = nested
        @caller_checks = Set.new
        @class_tests = class_tests
        @records = records
        @classes = classes
        @calls = calls.group_by { [_1.path, _1.line, _1.name] }
        @results = results.group_by { [_1.path, _1.line] }
        @method_sites = results.group_by { [_1.owner, _1.name, _1.singleton] }
        @text = text
      end

      # Ruby passes keywords as a final positional hash to methods with
      # no keyword parameters. Check the omitted and supplied forms together.
      #: (HandLines::Claim, Array[Results::Result], Array[Parameters::Call], String) -> bool
      def checked_options?(claim, results, calls, at)
        number = claim.number
        return false unless number && !claim.singleton && claim.name != "initialize"
        match = /\A::Hash\[::Symbol, *(::[A-Z]\w*(?:::[A-Z]\w*)*\??)\]\z/.match(claim.type)
        return false unless match

        sites = results.select { _1.owner == "::#{claim.owner}" && _1.name == claim.name && !_1.singleton }
        return false unless sites.one?
        site = sites.first
        tree = Trees.of(@text.call(site.path) || "").value
        _, body = starts(claim.with(kind: "result"), tree, site.line)
        return false unless body.is_a?(Prism::DefNode)
        params = body.parameters
        return false unless params && params.requireds.size == number && params.optionals.one? && !params.rest && params.posts.empty? && params.keywords.empty? && !params.keyword_rest
        option = params.optionals.first
        return false unless option.name.to_s == claim.parameter && option.value.is_a?(Prism::HashNode) && option.value.elements.empty?

        omitted = [] #: Array[String]
        sent = calls.select { _1.name == claim.name }
        sent.each do |call|
          return false unless call.kind == "typed" && call.reached == ["::#{claim.owner}##{claim.name}"]
          return false if call.spread || call.placed || call.arguments.size != number
          source = Trees.of(@text.call(call.path) || "").value
          nodes = [] #: Array[Prism::CallNode]
          walk(source, source) do |node, _|
            nodes << node if node.is_a?(Prism::CallNode) && node.name.to_s == claim.name && (node.message_loc || node.location).start_line == call.line
          end
          return false unless nodes.one?
          if call.keywords.empty?
            return false unless nodes.first.arguments&.arguments.to_a.size == number
            omitted << "#{call.path}:#{call.line}"
            next
          end
          return false unless call.keywords.values.all? { !_1.empty? && !_1.match?(/\b(?:untyped|bot)\b/) && Rules.outside(_1, match[1].to_s).empty? }

          hash = nodes.first.arguments&.arguments&.last
          return false unless hash.is_a?(Prism::KeywordHashNode) && hash.elements.size == call.keywords.size
          return false unless hash.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && call.keywords.key?(_1.key.unescaped) }
        end
        sent.size > 1 && omitted == [at]
      end

      # Both the stored value and the fallback must have been checked
      # independently of the handwritten return type.
      #: (HandLines::Claim, Judged, String?) -> bool
      def checked_cache?(claim, judged, at)
        owner = "::#{claim.owner}"
        sites = judged.seen[0].select { _1.owner == owner && _1.name == claim.name && !_1.singleton }
        return false unless sites.one? && sites.first.returns.empty? && claim.type.start_with?("::")
        return false if judged.parents.value?(claim.owner)

        site = sites.first
        tree = Trees.of(@text.call(site.path) || "").value
        _, body = starts(claim, tree, site.line)
        return false unless body.is_a?(Prism::DefNode) && body.body.is_a?(Prism::StatementsNode) && body.body.body.one?

        node = body.body.body.first
        return false unless node.is_a?(Prism::InstanceVariableOrWriteNode) && at == "#{site.path}:#{node.location.start_line}"
        walk(body, body) { |part, _| return false if part.is_a?(Prism::ReturnNode) }
        name = node.name.to_s
        return false if judged.outside_writes.key?(nil) || judged.outside_writes.key?(name)

        variables = judged.decisions.variables.select { _1.owner == owner && _1.name == name }
        return false unless variables.one? && !variables.first.reason && variables.first.type == claim.type

        writes = judged.seen[2].select { _1.owner == owner && !_1.singleton && _1.name == name }
        return false unless writes.one? && writes.first.type == claim.type && writes.first.path == site.path && writes.first.line == node.location.start_line

        value = node.value
        return false unless value.is_a?(Prism::CallNode) && value.name == :new && !value.block

        calls = @calls.fetch([site.path, (value.message_loc || value.location).start_line, "new"], [])
        calls.one? && calls.first.kind == "typed" && calls.first.gives == claim.type && calls.first.reached == ["#{claim.type}.new"]
      end

      # An unrelated untyped expression can obscure the whole body.
      # Consult the calls already checked at both exits of a final if.
      #: (HandLines::Claim, Results::Result) -> bool
      def nil_exits?(claim, site)
        return false unless site.returns.empty?

        tree = Trees.of(@text.call(site.path) || "").value
        _, body = starts(claim, tree, site.line)
        return false unless body.is_a?(Prism::DefNode) && body.body.is_a?(Prism::StatementsNode)

        last = body.body.body.last
        return false unless last.is_a?(Prism::IfNode) && last.subsequent.is_a?(Prism::ElseNode)

        walk(body, body) { |node, _| return false if node.is_a?(Prism::ReturnNode) }
        [last.statements, last.subsequent.statements].all? do |branch|
          node = branch&.body&.last
          next false unless node.is_a?(Prism::CallNode) && !node.block && !node.receiver

          number = (node.message_loc || node.location).start_line
          calls = @calls.fetch([site.path, number, node.name.to_s], [])
          calls.one? && calls.first.reached == ["::Kernel##{node.name}"] && %w[nil bot].include?(calls.first.gives.to_s)
        end
      end

      # @rbs claim: HandLines::Claim
      # @rbs path: String
      # @rbs line: Integer
      #: (HandLines::Claim, String, Integer) -> Array[[String?, String]]
      def of(claim, path, line)
        tree = source_tree(path)
        return [] if claim.kind == "argument" && checked_argument?(claim, path, line)

        places = [] #: Array[[String?, String]]
        if claim.kind == "store"
          walk(tree, tree) do |node, _|
            next unless node.is_a?(Prism::MultiWriteNode)

            node.lefts.each_with_index do |target, index|
              next unless target.is_a?(Prism::InstanceVariableTargetNode) && target.name.to_s == claim.name && target.location.start_line == line

              places << ["#{path}:#{line}", "check value #{index + 1} assigned to #{claim.name} by `#{short(node.value)}`, including nil if too few values are supplied"]
            end
          end
        end
        nodes, body = starts(claim, tree, line)
        return places if nodes.empty? && !places.empty?
        return [["#{path}:#{line}", "the value there has no type, and its expression was not found"]] if nodes.empty?

        # A way that raises gives no value.
        given = nodes.reject { _1.is_a?(Prism::CallNode) && _1.receiver.nil? && %i[raise fail].include?(_1.name) }
        return places if given.empty?

        if claim.kind == "result" && given.one? && checked?(given.first, body, claim.type, path)
          return []
        end

        # A case without an else may still give nil. When only known
        # classes remain, require an explicit exit on the unmatched path.
        if claim.kind == "result" && given.size > 1
          arms = Results.arms(claim.type).map { _1.sub("singleton(::", "singleton(") }
          other = given.reject do |item|
            item.is_a?(Prism::ConstantReadNode) && @classes.include?(item.slice) && arms.include?("singleton(#{item.slice})")
          end
          return [] if other.empty? && closed_case?(body, path)

          given = other unless other.empty?
        end
        found = places | given.flat_map { follow(_1, path, body, []) }
        # The checker can give the final call a precise type from a
        # signature yet leave the whole body untyped. Name the dependency
        # at that call. The separate refusal for the body still stands.
        if found.empty? && claim.kind == "result" && given.one? && (last = given.first).is_a?(Prism::CallNode)
          number = (last.message_loc || last.location).start_line
          calls = @calls.fetch([path, number, last.name.to_s], [])
          if calls.one? && (type = calls.first.gives) && !calls.first.reached.empty?
            return leaf("#{path}:#{number}", "the body is untyped even though #{calls.first.reached.join(" or ")} gives `#{type}` at `#{short(last)}`")
          end
        end
        if found.empty? && given.one?
          value = given.first
          case value
          when Prism::HashNode, Prism::KeywordHashNode
            why = value.elements.empty? ? "the empty hash supplies no key or value types" : "check the keys and values supplied by `#{short(value)}`"
            return leaf("#{path}:#{value.location.start_line}", "#{why}, including later writes through aliases")
          when Prism::LocalVariableReadNode
            walk(body, body) do |node, _|
              next unless node.is_a?(Prism::LocalVariableWriteNode) && node.name == value.name

              found << ["#{path}:#{node.location.start_line}", "check the assignment of `#{short(node.value)}` to `#{value.name}` and later changes before line #{line}"]
            end
          end
        end
        found.empty? ? [["#{path}:#{line}", "`#{short(given.first)}` has no type, for a reason not found"]] : found
      end

      #: (HandLines::Claim) -> Array[Results::Result]
      def method_sites(claim) = @method_sites.fetch(["::#{claim.owner}", claim.name, claim.singleton], [])

      # A block can also be forwarded, captured or called in another
      # method. Direct yields supply concrete places to check, without
      # certifying that those are all the calls of the block.
      #: (HandLines::Claim) -> Array[[String, String?, String]]
      def yields(claim)
        found = [] #: Array[[String, String?, String]]
        # For yields only, definitions_at already returns every def on the line.
        sites = method_sites(claim)
        sites.uniq { [_1.path, _1.line] }.each do |result|
          _, nodes = definitions_at(result.path, claim.name, result.line)
          nodes.each do |node|
            pending = node.compact_child_nodes #: Array[Prism::Node]
            pending.each do |child|
              next if child.is_a?(Prism::DefNode) || child.is_a?(Prism::ClassNode) || child.is_a?(Prism::ModuleNode)

              pending.concat(child.compact_child_nodes)
              if child.is_a?(Prism::YieldNode)
                found << ["unread", "#{result.path}:#{child.location.start_line}", "check the values passed to the block by `#{short(child)}` against `#{claim.type}`"]
              elsif (child.is_a?(Prism::LocalVariableReadNode) && child.name == node.parameters&.block&.name) ||
                    (child.is_a?(Prism::CallNode) && %i[binding eval local_variable_get].include?(child.name)) ||
                    child.is_a?(Prism::ForwardingArgumentsNode) || child.is_a?(Prism::ForwardingSuperNode) ||
                    child.is_a?(Prism::SuperNode) || (child.is_a?(Prism::BlockArgumentNode) && !child.expression)
                found << ["unread", "#{result.path}:#{child.location.start_line}", "check calls through the captured or forwarded block here, including later calls through another name"]
              end
            end
          end
        end
        found << ["unread", nil, "check the arguments of the block, including calls through a forwarded block"] if found.empty?
        found
      end

      # A checker may have narrowed a local already. Its apparent agreement
      # with a handwritten result or parameter then rests on the constant
      # in the test naming the expected class at run time.
      #: (Array[Parameters::Call]) -> Hash[[String, String], Array[[String, String]]]
      def guarded_sites(calls)
        sites = {} #: Hash[[String, String], Array[[String, String]]]
        paths = calls.group_by(&:path)
        (paths.keys | @results.keys.map(&:first)).each do |path|
          text = @text.call(path) || ""
          next unless text.match?(/===|\b(?:when|in|is_a|kind_of|instance_of)\b/)

          rows = paths.fetch(path, [])
          tree = Trees.of(text).value
          walk(tree, tree) do |node, body|
            # A type checker can narrow even an untyped receiver of
            # is_a?. The object itself can supply a different answer.
            predicate = node.predicate if node.is_a?(Prism::UnlessNode)
            receiver_guard = predicate.is_a?(Prism::CallNode) && %i[is_a? kind_of?].include?(predicate.name) &&
              node.is_a?(Prism::UnlessNode) && raises?(node.statements, path)
            tests = case node
                    when Prism::UnlessNode then [nil]
                    when Prism::WhenNode then node.conditions
                    when Prism::InNode then [node.pattern]
                    when Prism::CallNode
                      if node.name == :=== then [node.receiver]
                      elsif ClassTests::ASKS.include?(node.name) then node.arguments&.arguments || []
                      else next
                      end
                    else next
                    end
            next unless receiver_guard || tests.any? { |test| (test.is_a?(Prism::ConstantReadNode) || test.is_a?(Prism::ConstantPathNode)) && @class_tests&.shadowed?(test) }

            line = node.location.start_line
            why = receiver_guard ? "the receiver can override its class check" : "check which constant Ruby finds for this class test before relying on the narrowed type"
            place = ["#{path}:#{line}", why] #: [String, String]
            # A second def on the same line must not take the first one's
            # warning. Without a matching name keep every possible owner.
            results = @results.fetch([path, body.location.start_line], [])
            if body.is_a?(Prism::DefNode) && results.size > 1
              matching = results.select { _1.name == body.name.to_s }
              results = matching unless matching.empty?
            end
            results.each do |result|
              key = "#{result.owner}#{result.singleton ? "." : "#"}#{result.name}"
              (sites[["result", key]] ||= []) << place
            end
            rows.each do |call|
              # A multiline call can begin before the guard in its argument.
              next if receiver_guard && call.line < line
              next unless call.line.between?(body.location.start_line, body.location.end_line)

              call.reached.each { |key| (sites[["argument", key]] ||= []) << place }
            end
          end
        end
        sites
      end

      # A single required input, a non-returning guard and the write.
      # No earlier call on self, default, rescue or alternate exit can
      # publish an uninitialized object. Keep later or unknown writes.
      #: (HandLines::Claim, Inputs?) -> bool
      def guarded_write?(claim, inputs)
        return false unless inputs

        owner = "::#{claim.owner}"
        writes = inputs.assignments(claim.name).select { _1.owner == owner }
        write = writes.first
        return false unless writes.one? && write && !write.singleton && write.within == "initialize" && Rules.outside(write.type, claim.type).empty?

        defs = inputs.bodies(owner, "initialize", false)
        result = defs.first
        return false unless defs.one? && result && result.path == write.path

        _, nodes = definitions_at(write.path, "initialize", result.line)
        found = false
        nodes.each do |node|
          next unless node.body.is_a?(Prism::StatementsNode) && node.body.body.size == 2

          guard, store = node.body.body
          next unless store.is_a?(Prism::InstanceVariableWriteNode) && store.name.to_s == claim.name && store.location.start_line == write.line
          value = store.value
          next unless value.is_a?(Prism::LocalVariableReadNode) && node.parameters&.slice == value.name.to_s
          next unless guard.is_a?(Prism::UnlessNode) && !guard.else_clause && raises?(guard.statements, write.path)
          next unless simple_raise?(guard.statements, value.name) && guard.predicate.is_a?(Prism::CallNode)
          next unless guard.predicate.receiver.is_a?(Prism::ConstantReadNode)

          found = accepts?(guard.predicate, value.name, write.path, claim.type, initialization: true, owner: claim.owner)
        end
        found
      end

      # Only this definition's body benefits. The call itself still happened.
      #: (HandLines::Claim, Judged) { (String) -> void } -> [String, Array[String]]?
      def entry(claim, judged)
        inputs = judged.inputs
        return unless inputs && claim.parameter
        owner = "::#{claim.owner}"
        defs = inputs.bodies(owner, claim.name, claim.singleton)
        result = defs.first
        return unless defs.one? && result

        return if judged.named.key?([result.path, result.line])

        tree, nodes = definitions_at(result.path, claim.name, result.line)
        node = nodes.first
        return unless nodes.one? && node && node.body.is_a?(Prism::StatementsNode)
        params = node.parameters
        return unless params && params.optionals.empty? && params.posts.empty?
        return unless params.keywords.all? { _1.is_a?(Prism::RequiredKeywordParameterNode) || (_1.is_a?(Prism::OptionalKeywordParameterNode) && (_1.value.is_a?(Prism::FalseNode) || _1.value.is_a?(Prism::NilNode))) }

        local = claim.parameter.to_sym
        first = node.body.body.first
        return unless params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
        if claim.kind == "rest"
          return unless params.rest.is_a?(Prism::RestParameterNode) && params.rest.name == local && params.requireds.size == claim.number
          return unless first.is_a?(Prism::CallNode) && first.name == :each && !first.arguments && first.receiver.is_a?(Prism::LocalVariableReadNode) && first.receiver.name == local
          return if judged.other_each
          each = @calls.fetch([result.path, first.location.start_line, "each"], [])
          return unless each.one? && each.first.reached == ["::Array#each"]
          block = first.block
          return unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode)
          item = block.parameters.parameters&.requireds&.first
          return unless item.is_a?(Prism::RequiredParameterNode) && block.parameters.slice == "|#{item.name}|"
          return unless block.body.is_a?(Prism::StatementsNode) && block.body.body.one?

          guard = block.body.body.first
          checked = item.name
        else
          param = claim.number ? params.requireds[claim.number] : params.keywords.find { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name == local }
          return unless (param.is_a?(Prism::RequiredParameterNode) || param.is_a?(Prism::RequiredKeywordParameterNode)) && param.name == local

          # Only skip a check of another required parameter. Its success
          # path reads just that parameter and runs the built-in class test.
          guard = node.body.body.find do |statement|
            next true unless statement.is_a?(Prism::UnlessNode) && !statement.else_clause
            test = statement.predicate
            next true unless test.is_a?(Prism::CallNode) && test.receiver.is_a?(Prism::ConstantReadNode)
            other = test.arguments&.arguments&.first
            next true unless other.is_a?(Prism::LocalVariableReadNode) && other.name != local
            next true unless params.requireds.any? { _1.is_a?(Prism::RequiredParameterNode) && _1.name == other.name } ||
              params.keywords.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name == other.name }

            !raises?(statement.statements, result.path) || !simple_raise?(statement.statements, other.name) ||
              !accepts?(test, other.name, result.path, test.receiver.slice, initialization: true, owner: claim.owner)
          end
          checked = local
        end
        return unless guard.is_a?(Prism::UnlessNode) && !guard.else_clause && raises?(guard.statements, result.path) && simple_raise?(guard.statements, checked)
        site = "#{result.path}:#{guard.location.start_line}"
        qualified = !judged.dynamic_constants && judged.parents.key?(claim.type.delete_prefix("::")) &&
          declared_path?(tree, claim.type, node.location.start_offset)
        unless accepts?(guard.predicate, checked, result.path, claim.type, owner: claim.owner, qualified:)
          test = guard.predicate
          if test.is_a?(Prism::CallNode) && test.name == :=== && test.receiver.is_a?(Prism::ConstantReadNode)
            name = test.receiver.name.to_s
            argument = test.arguments&.arguments&.first
            if argument.is_a?(Prism::LocalVariableReadNode) && argument.name == checked
              if claim.type.start_with?("::") && claim.type.end_with?("::#{name}") && claim.type != "::#{name}"
                hint = ". Use `#{claim.type} === #{checked}` to test that class" if qualified
                yield "At #{site}, check which class `#{name}` denotes. The written type resolves to `#{claim.type}`#{hint}"
                return
              end
              return unless claim.type == "::#{name}" || (claim.type == name && !@nested.include?(name))

              why = if @nested.include?(name)
                      "a nested constant"
                    elsif @unmixed&.include?(claim.owner) == false
                      "a constant from a mixin"
                    end
              yield "At #{site}, `#{name}` may resolve to #{why}. Use `::#{name} === #{checked}` to test the top-level class" if why
            end
          end
          return
        end

        if (obstacle = competing_body(claim, judged, inputs, result))
          yield "The check at #{site} covers only this body. #{obstacle}"
          return
        end
        writes = [] #: Array[String]
        reads = Set.new #: Set[Integer]
        walk(node.body, node) do |part, _|
          return if part.is_a?(Prism::SuperNode) || part.is_a?(Prism::ForwardingSuperNode)
          return if part.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(part.name)
          if claim.kind == "rest"
            # A direct, non-mutating read of the fresh rest array is safe.
            # An alias, an indexed write or passing it on needs inspection.
            if part.is_a?(Prism::CallNode) && part.receiver.is_a?(Prism::LocalVariableReadNode) &&
                (part == first || (%i[sum length size empty?].include?(part.name) && !part.arguments && !part.block))
              reads << part.receiver.location.start_offset if part.receiver
            end
            if part.is_a?(Prism::LocalVariableReadNode) && part.name == local && !reads.include?(part.location.start_offset)
              writes << "#{result.path}:#{part.location.start_line}"
            end
          end
          next unless part.is_a?(Prism::LocalVariableWriteNode) || part.is_a?(Prism::LocalVariableTargetNode) ||
            part.is_a?(Prism::LocalVariableAndWriteNode) || part.is_a?(Prism::LocalVariableOrWriteNode) || part.is_a?(Prism::LocalVariableOperatorWriteNode)
          next unless part.name == local

          writes << "#{result.path}:#{part.location.start_line}"
        end
        [site, writes.uniq]
      end

      # The argument must be the first thing evaluated after the guard.
      # Another call, a splat, or another write may change which value
      # reaches this parameter. A line with two calls is ambiguous.
      #: (HandLines::Claim, String, Integer) -> bool
      def checked_argument?(claim, path, line)
        return false unless @calls.fetch([path, line, claim.name], []).one?

        tree = source_tree(path)
        guards = @guards ||= adjacent_guards(tree)
        site = guards[[claim.name, line]] or return false
        guard, call = site
        return false unless raises?(guard.statements, path)
        return false unless call.receiver.nil? || call.receiver.is_a?(Prism::LocalVariableReadNode) || call.receiver.is_a?(Prism::SelfNode)

        value = argument(call, claim)
        return false unless value.is_a?(Prism::LocalVariableReadNode)

        first = call.arguments&.arguments&.first
        if first.is_a?(Prism::KeywordHashNode)
          return false if claim.number
          return false unless first.elements.all? { |item| item.is_a?(Prism::AssocNode) && item.key.is_a?(Prism::SymbolNode) }
          return false unless first.elements.count { |item| item.is_a?(Prism::AssocNode) && item.key.is_a?(Prism::SymbolNode) && item.key.unescaped == claim.parameter } == 1

          pair = first.elements.first
          return false unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.value == value
        else
          return false unless claim.number == 0 && first == value
        end
        return false unless accepts?(guard.predicate, value.name, path, claim.type)

        @caller_checks << [claim, "#{path}:#{line}"]
        true
      end

      private

      # A second call of the same name on the same line makes the site
      # ambiguous, even when only one of the calls follows a guard.
      #: (Prism::ProgramNode) -> Hash[[String, Integer], [Prism::UnlessNode, Prism::CallNode]]
      def adjacent_guards(tree)
        guards = {} #: Hash[[String, Integer], [Prism::UnlessNode, Prism::CallNode]]
        counts = Hash.new(0) #: Hash[[String, Integer], Integer]
        walk(tree, tree) do |node, _|
          if node.is_a?(Prism::CallNode)
            counts[[node.name.to_s, (node.message_loc || node.location).start_line]] += 1
          end
          next unless node.is_a?(Prism::StatementsNode)

          node.body.each_cons(2) do |guard, statement|
            next if statement.is_a?(Prism::MultiWriteNode) && !statement.lefts.all? { _1.is_a?(Prism::LocalVariableTargetNode) }
            next if statement.is_a?(Prism::MultiWriteNode) && (statement.rest || !statement.rights.empty?)
            next unless guard.is_a?(Prism::UnlessNode) && !guard.else_clause

            call = case statement
                   when Prism::IfNode then statement.predicate
                   when Prism::LocalVariableWriteNode, Prism::MultiWriteNode then statement.value
                   else statement
                   end
            call = call.left if call.is_a?(Prism::OrNode)
            next unless call.is_a?(Prism::CallNode)
            guards[[call.name.to_s, (call.message_loc || call.location).start_line]] = [guard, call]
          end
        end
        guards.select { |key, _| counts[key] == 1 }
      end

      # A path may change between questions. Only the parsed text is shared,
      # never the evidence about calls or guards at that path.
      #: (String) -> Prism::ProgramNode
      def source_tree(path)
        text = @text.call(path) || ""
        tree = @last_tree
        return tree if tree && @last_source == text && @last_source&.encoding == text.encoding

        source = text.dup.freeze
        root = Trees.of(source).value
        @guards = nil
        @last_source = source
        @definitions = nil
        @last_tree = root
      end

      # Keep every definition at a place, since a second one makes a guard ambiguous.
      #: (String, String, Integer) -> [Prism::ProgramNode, Array[Prism::DefNode]]
      def definitions_at(path, name, line)
        root = source_tree(path)
        definitions = @definitions ||= begin
          index = {} #: Hash[[String, Integer], Array[Prism::DefNode]]
          walk(root, root) do |node, _|
            next unless node.is_a?(Prism::DefNode)

            (index[[node.name.to_s, node.location.start_line]] ||= []) << node
          end
          index
        end
        [root, definitions.fetch([name, line], [])]
      end

      # Only a single literal can be ruled out here. Preserve the original
      # order for the first competing definition named in the report.
      #: (Array[Redefined::Definition], String) -> Array[Redefined::Definition]
      def possible_definitions(inventory, name)
        unless @inventory.equal?(inventory)
          @literal.clear
          @other.clear
          inventory.each_with_index do |definition, index|
            names = definition.names
            literal = names&.first
            if names&.size == 1 && literal.is_a?(String)
              (@literal[literal] ||= []) << index
            else
              @other << index
            end
          end
          @inventory = inventory
        end
        (@literal.fetch(name, []) + @other).sort.map { inventory.fetch(_1) }
      end

      # A guard protects only its own body. Include all possible receivers
      # even for constructors, which have no result method with a family.
      # A module may be prepended indirectly or extend a single receiver.
      #: (HandLines::Claim, Judged, Inputs, Results::Result) -> String?
      def competing_body(claim, judged, inputs, result)
        methods = inputs.implementations(result.owner, claim.name, claim.singleton)
        parents = judged.parents
        candidates = possible_definitions(judged.inventory, claim.name).select do |definition|
          # As in ClosedWorld, a prepend contributes its module's own
          # definitions and a computed load contributes the loaded texts.
          if definition.names
            next false unless ClosedWorld.gives?(definition, claim.name)
          else
            next false if definition.label.start_with?("prepend", Redefined::COMPUTED_LOAD)
          end

          owners = definition.owners
          next true unless owners

          owners.any? do |owner|
            name = owner.delete_prefix("::")
            # A module may supply an instance method to a class or its
            # singleton class. A guarded module has no fixed set of hosts.
            next true unless parents.key?(claim.owner)
            next true if !definition.singleton && !parents.key?(name)
            next false unless definition.singleton.nil? || definition.singleton == claim.singleton

            above, complete = Receivers.ancestry(parents, name)
            !complete || above.include?(claim.owner) || Receivers::ROOTS.include?(claim.owner)
          end
        end
        only = candidates.first
        unless candidates.one? && only && only.def && only.path == result.path && only.line == result.line
          other = candidates.find { !_1.def || _1.path != result.path || _1.line != result.line }
          return "Check whether the definition at #{other.path}:#{other.line} can also handle `#{claim.name}`" if other

          return "Check which definition handles `#{claim.name}`"
        end
        return "Check the callers of `#{claim.name}`" if methods.empty? && claim.name != "initialize"
        if methods.any? { _1.overloaded || _1.replaced || _1.over || !_1.family.empty? || !_1.ahead.empty? }
          return "Check other definitions and overloads of `#{claim.name}`"
        end

        nil
      end

      # Evaluating a message must not publish self or exit before the write.
      #: (Prism::StatementsNode?, Symbol) -> bool
      def simple_raise?(statements, local)
        call = statements&.body&.first
        return false unless call.is_a?(Prism::CallNode)

        args = call.arguments&.arguments || []
        return true if args.empty?
        return true if args.one? && message?(args.first, local)

        exception, message = args
        !exception.nil? && args.size <= 2 && %w[TypeError ArgumentError RuntimeError StandardError].include?(exception.slice.delete_prefix("::")) &&
          (message.nil? || message?(message, local))
      end

      # Interpolation runs only on the failing branch. Permit a read of
      # the rejected argument, never an assignment or an arbitrary send.
      #: (Prism::Node, Symbol) -> bool
      def message?(message, local)
        return true if message.is_a?(Prism::StringNode)
        return false unless message.is_a?(Prism::InterpolatedStringNode) && @class_tests&.inspect_replaced? == false

        message.parts.all? do |part|
          next true if part.is_a?(Prism::StringNode)
          next false unless part.is_a?(Prism::EmbeddedStatementsNode) && part.statements&.body&.one?

          read = part.statements&.body&.first
          read.is_a?(Prism::CallNode) && read.name == :inspect && !read.arguments && !read.block &&
            read.receiver.is_a?(Prism::LocalVariableReadNode) && read.receiver.name == local
        end
      end

      # Require each constant directly in its namespace, before this
      # method. An inherited constant or a class opened through an alias
      # does not establish that the path names the written class.
      #: (Prism::ProgramNode, String, Integer) -> bool
      def declared_path?(tree, type, before)
        return false unless type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)+\z/)

        parts = type.delete_prefix("::").split("::")
        body = tree.statements
        parts.each_with_index do |name, index|
          space = body.body.find do |part|
            (part.is_a?(Prism::ClassNode) || part.is_a?(Prism::ModuleNode)) &&
              part.constant_path.is_a?(Prism::ConstantReadNode) && part.name.to_s == name
          end
          return false unless space.is_a?(Prism::ClassNode) || space.is_a?(Prism::ModuleNode)
          return false if @class_tests&.shadowed?(space.constant_path)
          return space.is_a?(Prism::ClassNode) && space.location.end_offset <= before if index == parts.size - 1

          return false unless space.body.is_a?(Prism::StatementsNode)
          body = space.body
        end
        false
      end

      #: (Prism::Node, Symbol, String, String, ?initialization: bool, ?owner: String?, ?qualified: bool) -> bool
      def accepts?(predicate, local, path, type, initialization: false, owner: nil, qualified: false)
        checks = predicate.is_a?(Prism::OrNode) ? [predicate.left, predicate.right] : [predicate]
        return false unless checks.all? do |test|
          next false unless test.is_a?(Prism::CallNode) && test.name == :=== && !test.block
          next false unless test.receiver.is_a?(Prism::ConstantReadNode) || test.receiver.is_a?(Prism::ConstantPathNode)

          # A namespace opened through a constant alias may hide the
          # top-level guard class even if the checker reports that class.
          if qualified
            next false unless checks.one? && Outline.written(test.receiver) == type
          elsif test.receiver.is_a?(Prism::ConstantReadNode)
            next false if @nested.include?(test.receiver.name.to_s)
            next false if (unmixed = @unmixed) && (!owner || !unmixed.include?(owner))
          else
            next false if test.receiver.parent
          end
          next false if @class_tests&.other_answer?(test.receiver)

          args = test.arguments&.arguments
          read = args&.first
          args&.one? && read.is_a?(Prism::LocalVariableReadNode) && read.name == local
        end

        arms = Results.arms(type).flat_map { |arm| arm.end_with?("?") ? [arm.delete_suffix("?"), "nil"] : [arm] }
        lines = checks.map { _1.location.start_line }
        lines.tally.all? do |line, count|
          rows = @calls.fetch([path, line, "==="], [])
          rows.size == count && rows.all? do |row|
            name = row.receiver_type.to_s[/\Asingleton\(::([\w:]+)\)\z/, 1]
            next false unless name && row.reached == ["::Module#==="] && (initialization || !@records.include?("::#{name}"))

            arms.any? { |arm| arm == "::#{name}" || (arm == name && !@nested.include?(name)) || (arm == "nil" && name == "NilClass") }
          end
        end
      end

      #: (Prism::Node, String) -> bool
      def closed_case?(body, path)
        return false unless body.is_a?(Prism::DefNode) && body.body.is_a?(Prism::StatementsNode)
        return false if @results.fetch([path, body.location.start_line], []).any? { !_1.returns.empty? }

        branch = body.body.body.last
        return false unless branch.is_a?(Prism::CaseNode) && branch.conditions.all? { |arm| arm.statements&.body&.last.is_a?(Prism::ConstantReadNode) }

        raises?(branch.else_clause&.statements, path)
      end

      #: (Prism::StatementsNode?, String) -> bool
      def raises?(statements, path)
        return false if @class_tests&.raise_replaced?

        stop = statements&.body
        call = stop&.first
        return false unless stop&.one? && call.is_a?(Prism::CallNode) && call.name == :raise && !call.block

        return false if call.receiver && call.receiver.slice != "::Kernel"

        raises = @calls.fetch([path, call.location.start_line, "raise"], [])
        raises.one? && raises.first.reached == ["::Kernel#raise"] && raises.first.gives == "bot"
      end

      # Accept only the very read tested on the returning path. A call
      # repeated after a test may give a different value.
      #: (Prism::Node, Prism::Node, String, String) -> bool
      def checked?(read, body, type, path)
        return false unless read.is_a?(Prism::LocalVariableReadNode) && body.is_a?(Prism::DefNode) && body.body.is_a?(Prism::StatementsNode)

        return false if @results.fetch([path, body.location.start_line], []).any? { !_1.returns.empty? }

        statements = body.body.body
        branch = statements.last
        if branch.is_a?(Prism::IfNode) && !branch.subsequent && branch.statements&.body == [read]
          return false unless type.end_with?("?")
          test = branch.predicate
        elsif branch == read && (guard = statements[-2]).is_a?(Prism::UnlessNode) && !guard.else_clause
          return false unless raises?(guard.statements, path)

          test = guard.predicate
        else
          return false
        end
        return false unless test.is_a?(Prism::CallNode) && test.name == :=== && !test.block && (test.receiver.is_a?(Prism::ConstantReadNode) || test.receiver.is_a?(Prism::ConstantPathNode))

        return false if @class_tests&.other_answer?(test.receiver)

        argument = test.arguments&.arguments
        value = argument&.first
        return false unless argument&.size == 1 && value.is_a?(Prism::LocalVariableReadNode) && value.name == read.name

        # The receiver may be a shadowing constant, or have its own ===.
        tests = @calls.fetch([path, (test.message_loc || test.location).start_line, "==="], [])
        # The generated _Unsaved interface admits both saved and unsaved
        # records. A class check says nothing about any other interface.
        expected = type.delete_suffix("?")
        model = expected.split(" & ").first.to_s
        if @records.include?("::#{model.delete_prefix("::")}")
          # A bare model promises saved readers. Model.new passes === too.
          return false unless expected == Signatures.unsaved(model.delete_prefix("::"))

          expected = model
        end
        name = expected.delete_prefix("::")
        tests.one? && tests.first.reached == ["::Module#==="] && tests.first.receiver_type == "singleton(::#{name})"
      end

      # An argument can come from the call or from a default in the def.
      # Keep the original walk order and enclosing body for both.
      #: (Prism::Node, Integer) -> Array[[Prism::Node, Prism::Node]]
      def argument_sites(tree, line)
        sites = Trees.once(tree, :leak_argument_sites) do
          by_line = {} #: Hash[Integer, Array[[Prism::Node, Prism::Node]]]
          walk(tree, tree) do |node, body|
            case node
            when Prism::CallNode
              at = (node.message_loc || node.location).start_line
              (by_line[at] ||= []) << [node, body]
            when Prism::DefNode
              defaults = node.parameters&.optionals.to_a + node.parameters&.keywords.to_a
              defaults.filter_map { _1.value.location.start_line unless _1.is_a?(Prism::RequiredKeywordParameterNode) }.uniq.each do |at|
                (by_line[at] ||= []) << [node, body]
              end
            end
          end
          by_line
        end
        sites.fetch(line, [])
      end

      # The expressions of the claim at the line, with the def around them.
      # @rbs claim: HandLines::Claim
      # @rbs tree: Prism::Node
      # @rbs line: Integer
      #: (HandLines::Claim, Prism::Node, Integer) -> [Array[Prism::Node], Prism::Node]
      def starts(claim, tree, line)
        around = tree #: Prism::Node
        found = [] #: Array[Prism::Node]
        visit = lambda do |node, body|
          case claim.kind
          when "result"
            next unless node.is_a?(Prism::DefNode) && node.location.start_line == line && node.name.to_s == claim.name

            around = node
            found.concat(ends(node.body)) if node.body
            walk(node, node) { |each, _| found.concat([each.arguments&.arguments&.first].compact) if each.is_a?(Prism::ReturnNode) }
          when "store"
            next unless node.location.start_line <= line && node.respond_to?(:name) && node.name.to_s == claim.name && node.class.name.to_s.match?(/InstanceVariable\w*WriteNode/) && node.respond_to?(:value) && node.name_loc.start_line == line

            around = body
            found << node.value
          when "argument"
            if node.is_a?(Prism::CallNode) && node.name.to_s == (claim.name == "initialize" ? "new" : claim.name) && (node.message_loc || node.location).start_line == line
              around = body
              found.concat([argument(node, claim)].compact)
            elsif node.is_a?(Prism::DefNode) && node.name.to_s == claim.name && node.location.start_line <= line && node.location.end_line >= line
              given = (node.parameters&.optionals.to_a + node.parameters&.keywords.to_a).find { _1.name.to_s == claim.parameter.to_s && _1.respond_to?(:value) } #: untyped
              if given && given.value.location.start_line == line
                around = node
                found << given.value
              end
            end
          end
        end #: ^(untyped, Prism::Node) -> void
        if claim.kind == "argument"
          argument_sites(tree, line).each { |node, body| visit.call(node, body) }
        else
          walk(tree, tree, &visit)
        end
        [found, around]
      end

      # @rbs node: Prism::CallNode
      # @rbs claim: HandLines::Claim
      #: (Prism::CallNode, HandLines::Claim) -> Prism::Node?
      def argument(node, claim)
        given = node.arguments&.arguments || []
        if claim.number
          one = given[claim.number || 0]
          return one unless one.is_a?(Prism::KeywordHashNode)
        end
        hash = given.grep(Prism::KeywordHashNode).first #: untyped
        return if hash.nil?
        elements = hash.elements #: Array[untyped]

        pair = elements.find { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && _1.key.unescaped == claim.parameter.to_s }
        value = pair&.value || elements.find { _1.is_a?(Prism::AssocSplatNode) }
        value.is_a?(Prism::ImplicitNode) ? value.value : value
      end

      # The nodes a body may end with.
      # @rbs node: untyped
      #: (untyped) -> Array[Prism::Node]
      def ends(node)
        case node
        when nil then []
        when Prism::StatementsNode then ends(node.body.last)
        when Prism::ParenthesesNode then ends(node.body)
        when Prism::ElseNode, Prism::WhenNode, Prism::InNode then ends(node.statements)
        when Prism::IfNode, Prism::UnlessNode
          [node.statements, node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause].flat_map { ends(_1) }
        when Prism::CaseNode, Prism::CaseMatchNode then node.conditions.flat_map { ends(_1.statements) } + ends(node.else_clause&.statements)
        when Prism::BeginNode
          rescues = [] #: Array[Prism::Node]
          clause = node.rescue_clause #: untyped
          while clause
            rescues.concat(ends(clause.statements))
            clause = clause.subsequent
          end
          (node.else_clause ? ends(node.else_clause.statements) : ends(node.statements)) + rescues
        when Prism::ReturnNode then []
        when Prism::AndNode, Prism::OrNode then ends(node.left) + ends(node.right)
        else [node]
        end
      end

      # @rbs node: untyped
      # @rbs path: String
      # @rbs body: Prism::Node
      # @rbs on: Array[String]
      #: (untyped, String, Prism::Node, Array[String]) -> Array[[String?, String]]
      def follow(node, path, body, on)
        return [] if node.nil?

        at = "#{path}:#{node.location.start_line}"
        case node
        when Prism::CallNode then call(node, path, body, on)
        when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode then local(node, path, body, on)
        when Prism::InstanceVariableReadNode then leaf(at, "`#{node.name}` has no type")
        when Prism::ConstantReadNode, Prism::ConstantPathNode then leaf(at, "the constant `#{node.slice}` has no type")
        when Prism::IndexOrWriteNode
          leaf(at, "check both the previous entry of `#{short(node.receiver)}` and the fallback `#{short(node.value)}`") + follow(node.value, path, body, on)
        when Prism::NumberedReferenceReadNode
          leaf(at, "check capture `#{node.slice}` of the last match, including nil for a missing group")
        when Prism::SuperNode, Prism::ForwardingSuperNode then leaf(at, "what `super` gives has no type")
        when Prism::YieldNode then leaf(at, "what the block gives has no type")
        when Prism::ArrayNode then node.elements.flat_map { follow(_1, path, body, on) }
        when Prism::HashNode, Prism::KeywordHashNode then node.elements.flat_map { |one| one.is_a?(Prism::AssocNode) ? follow(one.value, path, body, on) : leaf(at, "a splat in `#{short(node)}` has no type") }
        when Prism::SplatNode then follow(node.expression, path, body, on)
        when Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode
          leaf(at, "check the previous value of `#{node.name}` when truthy and the fallback `#{short(node.value)}` otherwise") + follow(node.value, path, body, on)
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ImplicitNode then follow(node.value, path, body, on)
        when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::BeginNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::AndNode, Prism::OrNode
          ends(node).flat_map { follow(_1, path, body, on) }
        when Prism::SelfNode, Prism::RangeNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedRegularExpressionNode, Prism::XStringNode then []
        when ->(one) { HandLines::Seen::PLAIN.any? { |kind| kind === one } } then []
        else leaf(at, "`#{short(node)}` (#{node.class.name.to_s.split("::").last}) is not followed")
        end
      end

      # @rbs node: Prism::CallNode
      # @rbs path: String
      # @rbs body: Prism::Node
      # @rbs on: Array[String]
      #: (Prism::CallNode, String, Prism::Node, Array[String]) -> Array[[String?, String]]
      def call(node, path, body, on)
        return [] if node.receiver.nil? && %i[raise fail].include?(node.name)

        line = (node.message_loc || node.location).start_line
        at = "#{path}:#{line}"
        # A checker may name a call over several lines by its first one.
        rows = [line, node.location.start_line, node.location.end_line].uniq.map { @calls.fetch([path, _1, node.name.to_s], []) }.find(&:any?) || [] #: Array[Parameters::Call]
        return leaf(at, "the checker says nothing of the call `#{short(node)}`") if rows.empty?

        open = rows.select { _1.gives.nil? || _1.gives.to_s.match?(/\buntyped\b/) }
        return [] if open.empty?

        open.flat_map do |row|
          if row.reached.empty?
            behind = node.receiver ? follow(node.receiver, path, body, on) : [] #: Array[[String?, String]]
            next behind unless behind.empty?

            next leaf(at, "`#{short(node)}`: the checker settles no method for #{row.receiver_type ? "`#{row.name}` on `#{row.receiver_type}`" : "`#{row.name}`"}")
          end
          leaf(at, "`#{short(node)}`: #{row.reached.first(2).join(" or ")} gives `#{row.gives || "one of several types"}`")
        end.uniq
      end

      # @rbs node: untyped
      # @rbs path: String
      # @rbs body: Prism::Node
      # @rbs on: Array[String]
      #: (untyped, String, Prism::Node, Array[String]) -> Array[[String?, String]]
      def local(node, path, body, on)
        name = node.respond_to?(:name) ? node.name.to_s : "it"
        at = "#{path}:#{node.location.start_line}"
        return [] if on.include?(name)

        found = [] #: Array[[String?, String]]
        written = false
        walk(body, body) do |each, _|
          if each.class.name.to_s.match?(/LocalVariable\w*WriteNode/) && each.name.to_s == name
            written = true
            found.concat(follow(each.value, path, body, on + [name]))
          elsif each.is_a?(Prism::LocalVariableTargetNode) && each.name.to_s == name
            written = true
            found << [at, "`#{name}` is written by a multiple write or a pattern"]
          elsif each.is_a?(Prism::BlockNode) && each.locals.map(&:to_s).include?(name) && block_parameter?(each, name)
            written = true
            found << ["#{path}:#{each.location.start_line}", "the block's parameter `#{name}` has no type"]
          end
        end
        if body.is_a?(Prism::DefNode) && body.locals.map(&:to_s).include?(name) && body.parameters && parameter?(body.parameters, name)
          found << ["#{path}:#{body.location.start_line}", "the parameter `#{name}` of `#{body.name}` has no type"]
        elsif !written
          found << [at, "the local `#{name}` has no type"]
        end
        found
      end

      # @rbs at: String
      # @rbs what: String
      #: (String, String) -> Array[[String?, String]]
      def leaf(at, what) = [[at, what]]

      # @rbs block: Prism::BlockNode
      # @rbs name: String
      #: (Prism::BlockNode, String) -> bool
      def block_parameter?(block, name) = block.parameters.nil? ? false : !block.parameters.is_a?(Prism::BlockParametersNode) || parameter?(block.parameters, name)

      # @rbs node: Prism::Node
      # @rbs name: String
      #: (Prism::Node, String) -> bool
      def parameter?(node, name)
        nodes = [node] #: Array[untyped]
        nodes.any? do |each|
          nodes.concat(each.compact_child_nodes)
          each.class.name.to_s.include?("Parameter") && each.respond_to?(:name) && each.name.to_s == name
        end
      end

      # Each node with the nearest def around it.
      # @rbs node: Prism::Node
      # @rbs body: Prism::Node
      # @rbs &found: (untyped, Prism::Node) -> void
      #: (Prism::Node, Prism::Node) { (untyped, Prism::Node) -> void } -> void
      def walk(node, body, &found)
        found.call(node, body)
        node.compact_child_nodes.each { walk(_1, node.is_a?(Prism::DefNode) ? node : body, &found) }
      end

      # @rbs node: untyped
      #: (untyped) -> String
      def short(node)
        text = node.slice.scrub.gsub(/\s+/, " ")
        text.size > 70 ? "#{text[0, 67]}..." : text
      end
    end
  end
end
