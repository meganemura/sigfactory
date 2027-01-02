# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "json"
require "fileutils"
require "open3"
require "set"
require "tempfile"
require "tmpdir"
require_relative "project"
require_relative "ends/format_arms"
require_relative "checker/kept_refusals"
require_relative "checker/asked_defs"
require_relative "assigned"
require_relative "declarations"
require_relative "checker/declared_overloads"
require_relative "checker/nil_arguments"
require_relative "trees"
require_relative "value_coverage"

module Sigfactory
  # A project that scarp type checks: a checker that reports what Steep
  # reports, many times sooner. It answers what Project answers. The
  # Steepfile and the syntax (which node is a query, what a variable is,
  # where a key sits) are read as Project reads them; every diagnostic and
  # every type comes from the document `scarp check --format=json --calls`
  # prints. This file is the one place that knows that document.
  class ScarpProject < Project
    # @rbs!
    #   type reports = Hash[[String, String, String, Array[String]], String]
    #   self.@available: bool
    #   self.@results_supported: bool
    #   self.@exact_joins_supported: bool
    #   self.@skipping_supported: bool
    #   self.@with_fixes_supported: bool
    #   self.@untyped_answers_supported: bool

    # @rbs @scope_writes: Hash[untyped, Hash[Symbol, Array[untyped]]]
    # @rbs @trees: Hash[String, [untyped, Hash[untyped, untyped]]]
    # The project of Steep that says what other overloads give. It keeps the
    # signatures it read, since most of them stay the same between two checks.
    # @rbs @asked: Project?
    # @rbs @node_index: [untyped, Hash[untyped, untyped], Hash[[String, Integer?], Array[untyped]], Hash[untyped, Array[untyped]]]?
    # @rbs @parsed: Hash[String, [String, [untyped, Hash[untyped, untyped]]]]
    # @rbs @files: Hash[String, Hash[String, untyped]]?
    # @rbs @with_results: bool
    # @rbs @with_signatures: bool
    # @rbs @with_hints: bool
    # @rbs @last_run: [Hash[String, Hash[String, untyped]], Hash[String, [untyped, Hash[untyped, untyped]]], String?, bool, bool, bool]?
    # @rbs @extensions: Array[String]?
    # @rbs @extended: bool
    # @rbs @checked_key: String?
    # @rbs @refusals: KeptRefusals
    # @rbs @overloads_key: String?

    REPORT_BYTES = 32 * 1024 * 1024 #: Integer

    # Only the two reads of the working copy within one comparison share
    # reports. The merge base is read in a separate workspace.
    attr_writer :round_checks #: reports?

    # Tells sigfactory which checker to use whatever is installed: "steep" or
    # "scarp".
    CHECKER = "SIGFACTORY_CHECKER" #: String

    # The arguments that may give any number of values.
    SPREADS = %w[splat forwarded_args forwarded_restarg forwarded_kwrestarg].freeze #: Array[String]

    # The nodes under which the checker keeps a call with a block of its own.
    BLOCK_CALLS = %w[block numblock itblock].freeze #: Array[String]

    UNTYPED_ANSWERS = "--untyped-answers" #: String

    # scarp stopped before it checked anything, with what it printed.
    class Failed < StandardError; end

    # The user asked for an extension outside the supported set.
    class UnknownFlag < ArgumentError; end

    # The installed scarp binary does not support a flag sigfactory asked for.
    class Unsupported < StandardError; end

    # @rbs root: String
    # @rbs refusals: String?
    #: (String, ?refusals: String?) -> void
    def initialize(root, refusals: nil)
      super(root)
      @refusals = KeptRefusals.new(refusals)
      @parsed = {}
    end

    # Whether scarp can check a project here: its gem is installed with the
    # binary of this platform. The gem is no dependency of sigfactory, because
    # it has a binary for some platforms only.
    #: () -> bool
    def self.available?
      return @available if defined?(@available)

      @available = ENV[CHECKER] != "steep" && executable?
    end

    #: () -> bool
    def self.executable?
      require "scarp"
      File.executable?(Scarp.executable)
    rescue LoadError, Scarp::Error
      raise if ENV[CHECKER] == "scarp"

      false
    end

    # Whether the installed scarp binary prints results as the rounds read
    # them: with the facts that say where a value's type holds for part of
    # its values (`chosen_by_untyped`, `untyped_branch`), in `returns`. The
    # first scarp with --results printed `return_types` without them, and
    # its usage line reads the same, so this asks scarp to check a file.
    #: () -> bool
    def self.results_supported?
      return @results_supported if defined?(@results_supported)
      return @results_supported = false unless executable?

      @results_supported = Dir.mktmpdir("sigfactory-results") do |dir|
        File.write(File.join(dir, "Steepfile"), %(target :probe do\n  check "probe.rb"\n  signature "probe.rbs"\nend\n))
        File.write(File.join(dir, "probe.rb"), "class Probe\n  def value = 1\nend\n")
        File.write(File.join(dir, "probe.rbs"), "class Probe\n  def value: () -> untyped\nend\n")
        out, = Open3.capture3(Scarp.command_env, Scarp.executable, "check", "--format=json", "--results", chdir: dir)
        file = JSON.parse(out).fetch("files").find { _1["path"] == "probe.rb" }
        file&.fetch("results", nil)&.first&.key?("returns") || false
      rescue JSON::ParserError, KeyError
        false
      end
    end

    # Whether the installed scarp binary knows `--with-fixes`, the one flag
    # that turns on scarp's fixes of where Steep is unsound, such as reading
    # a method a signature extends with `| ...` as all of its overloads when
    # it marks a result chosen_by_untyped (Steep keeps the added overload's
    # type, as bigdecimal's Float#+ gives BigDecimal). sigfactory always asks
    # for the fixes, and a fix stays harmless once Steep makes it. Its usage
    # line names the flag, and scarp prints that line for an argument it
    # does not know.
    #: () -> bool
    def self.with_fixes_supported?
      return @with_fixes_supported if defined?(@with_fixes_supported)

      @with_fixes_supported = flags.include?("--with-fixes")
    end

    # Whether the installed scarp binary knows `--exact-joins`, which joins
    # types as SteepJoins does. Body inference asks for it, a check never.
    #: () -> bool
    def self.exact_joins_supported?
      return @exact_joins_supported if defined?(@exact_joins_supported)

      @exact_joins_supported = flags.include?("--exact-joins")
    end

    # Whether the installed scarp binary knows `--untyped-answers`, which
    # types calls on an untyped receiver as SteepJoins does. Body inference
    # goes without those types where it does not.
    #: () -> bool
    def self.untyped_answers_supported?
      return @untyped_answers_supported if defined?(@untyped_answers_supported)

      @untyped_answers_supported = flags.include?(UNTYPED_ANSWERS)
    end

    # The flags of scarp that go beyond Steep, and that sigfactory passes only
    # where SIGFACTORY_SCARP_FLAGS asks for them: `all` for each one of these
    # that the installed scarp knows, or a list with commas. The measurements
    # set `all`, so they show what the flags are worth before a user gets
    # one. A flag that scarp does not know is an error, since the run would be
    # counted as one with the flag. Only what `sigfactory check` reports
    # reads them (#extended): the rounds, and all else that decides a type,
    # take no answer for true that stands on one of these flags.
    EXTENSIONS = %w[--split-arguments --narrow-ivars --narrow-values --untyped-answers --past-nil --pattern-writes].freeze #: Array[String]

    # @rbs value: String?
    #: (?String?) -> Array[String]
    def self.extensions(value = ENV["SIGFACTORY_SCARP_FLAGS"])
      # Flag names are ASCII. A malformed byte in the environment must not
      # make String#split raise before the CLI can report the bad name.
      asked = value.to_s.b.split(",")
      return [] if asked.empty?

      usage = flags
      known = EXTENSIONS.select { usage.include?(_1) }
      return known if asked == ["all"]

      unknown = (asked - known).map { !_1.ascii_only? || _1.match?(/[[:cntrl:]]/) ? _1.dump : _1 }
      raise UnknownFlag, "SIGFACTORY_SCARP_FLAGS names #{unknown.join(", ")}, which this scarp does not know; it knows #{known.empty? ? "none" : known.join(", ")}" unless unknown.empty?

      asked
    end

    # Whether the installed scarp binary can leave out the check of the
    # signature files, as Steep's `--validate=skip` does.
    #: () -> bool
    def self.skipping_supported?
      return @skipping_supported if defined?(@skipping_supported)

      @skipping_supported = flags.include?("--validate=")
    end

    # The usage line of the installed scarp binary, which names its flags.
    #: () -> String
    def self.flags
      return "" unless executable?

      _, err, = Open3.capture3(Scarp.command_env, Scarp.executable, "check", "--sigfactory-probe")
      err
    end

    # Whether a local's type holds elements a stored value can widen: a
    # class with type arguments, a tuple, or a record, alone or in a union,
    # as scarp prints it. Project#holds_elements? reads Steep's types.
    # @rbs type: String
    #: (String) -> bool
    def self.holds_elements?(type)
      type.include?("[") || type.include?("{")
    end

    # The writes, of those at the places given, whose local a call later in
    # the same def hands a value the checker did not type, as `h["v"] = x`:
    # the method may keep it in the object the local holds, and the local
    # keeps its type. Project#lost_branch? finds the same with Steep's
    # typing; here the calls come from scarp's document, matched by line
    # and name to a call whose receiver is the local.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs places: Set[[Integer, Integer]]
    #: (String, Array[Parameters::Call], Set[[Integer, Integer]]) -> Set[[Integer, Integer]]
    def self.handed_writes(text, calls, places)
      found = Set.new #: Set[[Integer, Integer]]
      untyped = calls.select { _1.receiver == "lvar" && (_1.arguments.any? { |_node, type| type == "untyped" } || _1.keywords.value?("untyped")) }
                     .to_set { [_1.line, _1.name] }
      return found if untyped.empty?

      result = Trees.of(text)
      return found unless result.success?

      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && node.body

        handed = [] #: Array[Symbol]
        writes = [] #: Array[[Symbol, Integer, Integer]]
        inner = [node.body] #: Array[Prism::Node]
        while (child = inner.pop)
          next if child.is_a?(Prism::DefNode) || child.is_a?(Prism::ClassNode) || child.is_a?(Prism::ModuleNode) || child.is_a?(Prism::SingletonClassNode)

          inner.concat(child.compact_child_nodes)
          case child
          when Prism::LocalVariableWriteNode
            writes << [child.name, child.name_loc.start_line, child.name_loc.start_character_column]
          when Prism::CallNode
            receiver = child.receiver
            handed << receiver.name if receiver.is_a?(Prism::LocalVariableReadNode) && untyped.include?([child.location.start_line, child.name.to_s])
          end
        end
        writes.each { |name, line, column| found << [line, column] if handed.include?(name) && places.include?([line, column]) }
      end
      found
    end

    # The calls, with untyped for each argument and keyword value written as
    # a hash literal that holds a value other than a literal. Steep's
    # type of such a literal leaves out an untyped element (Project#lossy_hash?
    # reads the elements in Steep's typing), and scarp's document gives the
    # literal's type alone, so only a literal of literals is sure to hold
    # nothing the checker did not type. A call that hands on a keyword rest
    # with no name says so too, since the document leaves that out.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.unread_hashes(text, calls)
      return calls unless text.include?("{") || text.include?("=>") || text.include?(":") || text.include?("**")

      result = Trees.of(text)
      return calls unless result.success?

      # Only syntax is shared. The calls and their types belong to this check.
      lossy, handing = Trees.once(result.value, :unread_hashes) do
        # Per line and name, the positions of the positional arguments and the
        # keywords that such a literal gives.
        lossy = {} #: Hash[[Integer, String], [Set[Integer], Set[String]]]
        # The calls that hand on a `**` with no name, which the document leaves
        # out: it shows `k.new(**)` as a call with no argument.
        handing = Set.new #: Set[[Integer, String]]
        queue = [result.value] #: Array[Prism::Node]
        while (node = queue.pop)
          queue.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)

          positional = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::BlockArgumentNode) }
          positional.each_with_index do |argument, index|
            if argument.is_a?(Prism::KeywordHashNode)
              argument.elements.each do |element|
                handing << [node.location.start_line, node.name.to_s] if element.is_a?(Prism::AssocSplatNode) && element.value.nil?
                next unless element.is_a?(Prism::AssocNode) && element.key.is_a?(Prism::SymbolNode)

                next unless element.value.is_a?(Prism::HashNode) && !literal?(element.value)

                _, names = lossy[[node.location.start_line, node.name.to_s]] ||= [Set.new, Set.new]
                names << element.key.unescaped
              end
            elsif argument.is_a?(Prism::HashNode) && !literal?(argument)
              positions, = lossy[[node.location.start_line, node.name.to_s]] ||= [Set.new, Set.new]
              positions << index
            end
          end
        end
        [lossy, handing] #: [Hash[[Integer, String], [Set[Integer], Set[String]]], Set[[Integer, String]]]
      end
      return calls if lossy.empty? && handing.empty?

      calls.map do |call|
        call = call.with(spread: call.spread || "forwarded arguments") if handing.include?([call.line, call.name])
        found = lossy.fetch([call.line, call.name], nil) or next call
        at, named = found

        call.with(arguments: call.arguments.each_with_index.map { |(node, type), index| at.include?(index) ? [node, "untyped"] : [node, type] },
                  keywords: call.keywords.to_h { |name, type| [name, named.include?(name) ? "untyped" : type] })
      end
    end

    # Whether a value is written out of literals alone.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.literal?(node)
      case node
      when Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then true
      when Prism::ArrayNode then node.elements.all? { literal?(_1) }
      when Prism::HashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && literal?(_1.key) && literal?(_1.value) }
      else false
      end
    end

    # The type a value of scarp's results stands for: untyped where scarp
    # says that the type holds for part of the value's values alone. Steep's
    # Project leaves the same values untyped (Project#value_type).
    # @rbs entry: Hash[String, untyped]
    # @rbs type: String
    #: (Hash[String, untyped], String) -> String
    def self.exact(entry, type)
      entry["chosen_by_untyped"] || entry["untyped_branch"] ? "untyped" : type
    end

    # @rbs file: Hash[String, untyped]
    # @rbs inputs: Hash[[Integer, String, bool], String?]
    # @rbs unknown: Set[[Integer, String, bool]]
    # @rbs body_texts: Hash[[Integer, String, bool], String?]
    # @rbs built: Set[[Integer, String, bool]]
    #: (Hash[String, untyped], ?inputs: Hash[[Integer, String, bool], String?], ?unknown: Set[[Integer, String, bool]], ?body_texts: Hash[[Integer, String, bool], String?], ?built: Set[[Integer, String, bool]]) -> Array[Results::Result]
    def self.results_from(file, inputs: {}, unknown: Set.new, body_texts: {}, built: Set.new)
      path = file.fetch("path")
      (file["results"] || []).map do |entry|
        line = entry.dig("start", "line")
        name = entry.fetch("method_name")
        singleton = entry.fetch("singleton")
        key = [line, name, singleton] #: [Integer, String, bool]
        body = unknown.include?(key) ? "untyped" : exact(entry, entry.fetch("body_type"))
        Results::Result.new(
          path: path, line: line, owner: entry["class_name"],
          name: name, singleton: singleton,
          body: body, body_text: body_texts[key], input: body == "untyped" ? inputs[key] : nil,
          returns: entry.fetch("returns").map { exact(_1, _1.fetch("type")) },
          built: built.include?([line, name, singleton])
        )
      end
    end

    # @rbs file: Hash[String, untyped]
    # @rbs built: Set[[Integer, String]]
    # @rbs inputs: Hash[[Integer, Integer], String]
    #: (Hash[String, untyped], ?built: Set[[Integer, String]], ?inputs: Hash[[Integer, Integer], String]) -> Array[Results::Assignment]
    def self.assignments_from(file, built: Set.new, inputs: {})
      path = file.fetch("path")
      (file["assignments"] || []).map do |entry|
        line = entry.dig("start", "line")
        name = entry.fetch("name")
        Results::Assignment.new(
          path: path, line: line, owner: entry["class_name"],
          name: name, type: exact(entry, entry.fetch("type")),
          within: entry["method_name"], singleton: entry.fetch("singleton"),
          input: inputs[[line, entry.dig("start", "column")]], built: built.include?([line, name])
        )
      end
    end

    # The methods that calls reach, as Project#reached_at gives them. An older
    # scarp names no method for a call it refused, but the class of the
    # receiver: a method of its own by that name is the one the call reaches,
    # and LentNils finds no type where the class has none.
    # @rbs calls: Array[Hash[String, untyped]]
    #: (Array[Hash[String, untyped]]) -> Hash[[Integer, Integer, String], Array[String]]
    def self.reached(calls)
      found = {} #: Hash[[Integer, Integer, String], Array[String]]
      calls.each do |entry|
        name = entry.fetch("method_name") #: String
        names = entry["method_decls"] || [] #: Array[String]
        owner = entry["receiver_type"].to_s.match(/\A(?:(::[\w:]+)|singleton\((::[\w:]+)\))\z/) if names.empty?
        names = [owner[1] ? "#{owner[1]}##{name}" : "#{owner[2]}.#{name}"] if owner
        (found[[entry.dig("start", "line"), entry.dig("start", "column"), name]] ||= []).concat(names.empty? ? [""] : names)
      end
      found
    end

    # The calls of a file of the document, as Parameters reads them. A
    # call scarp builds for the checker's own use is no call of the code.
    # @rbs file: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[Parameters::Call]
    def self.calls_from(file)
      path = file.fetch("path")
      (file["calls"] || []).reject { _1["built"] }.sort_by { [_1.dig("start", "line"), _1.dig("start", "column"), _1.dig("end", "line"), _1.dig("end", "column")] }.map do |entry|
        # Such a call reached its method, so what may stand in the method's
        # place counts for it as for a call the checker took.
        kind = entry["nil_refused"] ? "typed" : entry["kind"] || "unknown"
        arguments = [] #: Array[[String, String]]
        spread = nil #: String?
        (entry["arguments"] || []).each do |argument|
          node = argument.fetch("node")
          case node
          when "splat" then spread ||= "a splat"
          when "forwarded_args", "forwarded_restarg", "forwarded_kwrestarg" then spread ||= "forwarded arguments"
          # A hash literal leaves an untyped element out of its type, and
          # the document does not say whether one is (Project#lossy_hash?).
          when "hash" then arguments << [node, "untyped"]
          else arguments << [node, argument["type"] || "untyped"]
          end
        end
        spread ||= "a keyword splat" unless (entry["keyword_splats"] || []).empty?
        receiver = entry["receiver"]
        Parameters::Call.new(
          path: path, line: entry.dig("start", "line"), name: entry.fetch("method_name"), kind: kind,
          receiver: receiver && receiver["node"], receiver_type: receiver && entry["receiver_type"],
          reached: kind == "typed" ? Parameters.answered((entry["method_decls"] || []).uniq.sort, entry.fetch("method_name"), entry["receiver_type"]) : [],
          arguments: arguments, keywords: (entry["keywords"] || {}).transform_values { _1 || "untyped" }, spread: spread, placed: nil,
          gives: %w[typed untyped].include?(kind) ? entry["return_type"] : nil,
          beside: nil
        )
      end
    end

    # @rbs paths: Array[String]
    # @rbs untyped: bool
    # @rbs every: bool
    # @rbs hints: bool
    #: (?Array[String], ?untyped: bool, ?every: bool, ?hints: bool) -> Array[[Diagnostic, (Call | Read)?]]
    def diagnostics(paths = [], untyped: false, every: false, hints: false)
      selected = paths.to_set
      # sigfactory builds the project before it writes the signatures a check
      # reads, so each check reads the files again. With --results, scarp
      # marks locals and assignments whose type came from an untyped overload
      # choice (`chosen_by_untyped`), so sigfactory does not report a column
      # mismatch on them.
      files = check(results: self.class.results_supported?, signatures: !@exact_joins || paths.empty? || paths.any? { _1.end_with?(".rbs") })
      # Temporary readings only tell us which refusals remain. They never
      # ask Steep, so do not prepare a second check for them.
      ask = !every && @told_at.empty? && @in_place.empty?
      asked = {} #: Hash[String, String]
      silent = paths.empty? ? only_read : Set.new #: Set[String]
      found = [] #: Array[[Diagnostic, (Call | Read)?]]
      files.keys.sort.each do |path|
        next unless paths.empty? ? !silent.include?(path) : selected.include?(path)

        file = files.fetch(path)
        if file["kind"] == "signature"
          found.concat(signature_diagnostics(file))
        else
          if ask
            lines = lines_of_choice(file)
            asked[path] = AskedDefs.only(source(path), lines) unless lines.empty?
          end
          found.concat(source_diagnostics(file, untyped: untyped, hints: hints))
        end
      end
      unless asked.empty?
        refused = refusals_by_choice(asked, files.keys)
        found.reject! { |row, _| refused[row.path]&.include?([row.line, row.column, row.id]) }
      end
      in_templates(every ? found : without_procs(found))
    end

    # The document of the files as they are is kept for the next question.
    # @rbs places: Hash[String, Array[ReaderTests::Place]]
    # @rbs in_place: Hash[String, String]
    # @rbs &block: () -> T
    #: [T] (Hash[String, Array[ReaderTests::Place]], ?in_place: Hash[String, String]) { () -> T } -> T
    def telling(places, in_place: {}, &block)
      files = @files
      key = @checked_key
      with_results = @with_results
      with_signatures = @with_signatures
      with_hints = @with_hints
      trees = @trees
      begin
        super
      ensure
        @files = files
        @checked_key = key
        @with_results = with_results
        @with_signatures = with_signatures
        @with_hints = with_hints
        @trees = trees
      end
    end

    # @rbs paths: Array[String]
    # @rbs roots: bool
    #: (?Array[String], ?roots: bool) -> Array[Query]
    def queries(paths = [], roots: false)
      selected = paths.to_set
      files = @files || check
      files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && (paths.empty? || selected.include?(path))

        root, parents = tree(path)
        next [] unless root

        calls = [root, *parents.keys].select { roots ? %i[send csend].include?(_1.type) : query?(_1) }.sort_by do |call|
          location = call.location.selector || call.location.expression
          [location.line, location.column]
        end
        calls.filter_map { query_of(file, _1, parents) }
      end.map { in_template(_1) }
    end

    # @rbs paths: Array[String]
    # replaced says whether the app may give a method of a name another
    # body, where the app holds the `respond_to` that FormatArms reads, else
    # nil.
    # @rbs literal_exits: Set[String]?
    # @rbs replaced: (^(Symbol) -> bool)?
    #: (?Array[String], ?literal_exits: Set[String]?, ?replaced: (^(Symbol) -> bool)?) -> Array[Results::Result]
    def results(paths = [], literal_exits: nil, replaced: nil)
      selected = paths.to_set
      files = files_with_results
      files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && (paths.empty? || selected.include?(path))
        # A template's method is no method of the app.
        next [] if @templates.key?(path)

        root, parents = tree(path)
        texts, inputs, unknown = body_ends_in(file, root, parents)
        rows = self.class.results_from(file, inputs: inputs, unknown: unknown, body_texts: texts, built: built_ends_in(root, parents))
        if root
          rows = with_creation_exits(file, rows, parents, unknown)
          original = rows
          rows = with_literal_exits(file, rows, root, parents, unknown)
          if literal_exits
            # A hold is keyed by line. A second def there must not share
            # the proof of the independent terminal literal.
            counts = original.map(&:line).tally
            rows.each_with_index do |row, i|
              next if row.body == original.fetch(i).body || counts[row.line] != 1

              literal_exits << "#{row.path}:#{row.line}"
            end
          end
        end
        rows = with_unsaid_returns(without_loose_splats(file, rows, root, parents), root) if root
        root && replaced ? with_format_arms(file, rows, root, parents, replaced) : rows
      end
    end

    # The types scarp printed for the exits of the defs at the given places
    # (Project#printed_exits).
    # @rbs places: Set[[String, Integer, String]]
    #: (Set[[String, Integer, String]]) -> Hash[[String, Integer, String], Array[String]]
    def printed_exits(places)
      found = {} #: Hash[[String, Integer, String], Array[String]]
      files = files_with_results
      places.map(&:first).uniq.each do |path|
        file = files[path] or next
        next unless file["kind"] == "ruby" && file["status"] == "typed"

        (file["results"] || []).each do |entry|
          place = [path, entry.dig("start", "line"), entry.fetch("method_name")] #: [String, Integer, String]
          found[place] = [entry.fetch("body_type"), *entry.fetch("returns").map { _1.fetch("type") }] if places.include?(place)
        end
      end
      found
    end

    # The value of the block of each call with no receiver whose name is
    # among names, as Project#block_results gives it, from the blocks
    # scarp's results list (`blocks`, the type of the value each block
    # ends with, at the place its call starts). A scarp that lists none
    # gives none, and the caller leaves those methods untyped.
    # @rbs paths: Array[String]
    # @rbs names: Array[String]
    #: (Array[String], Array[String]) -> Array[Results::Result]
    def block_results(paths, names)
      selected = paths.to_set
      files = files_with_results
      files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && selected.include?(path) && file["blocks"]
        next [] if @templates.key?(path)

        root, parents = tree(path)
        next [] unless root

        types = file.fetch("blocks").group_by { [_1.dig("start", "line"), _1.dig("start", "column"), _1["call_name"]] }
        ends = body_ends(file, parents)
        none = [] #: Array[Hash[String, untyped]]
        found = [] #: Array[Results::Result]
        [root, *parents.keys].each do |node|
          next unless node.type == :block

          call = node.children[0]
          next unless call.type == :send && call.children[0].nil? && names.include?(name = call.children[1].to_s)

          entries = types.fetch([call.location.line, call.location.column, name], none)
          next unless entries.one?

          entry = entries.fetch(0)
          body = node.children[2]
          partial, input = ends.call(body)
          type = partial ? "untyped" : self.class.exact(entry, entry.fetch("body_type"))
          found << Results::Result.new(
            path: path, line: call.location.line, owner: nil, name: name, singleton: false,
            body: type, body_text: body_text_of(body), input: type == "untyped" ? input : nil,
            returns: [], built: ends_built?(body)
          )
        end
        found.sort_by(&:line)
      end
    end

    # A def that makes a call with a splatted value scarp does not know in
    # full keeps no result type. scarp marks a result chosen by an untyped
    # argument where the splatted value itself is untyped, and where a
    # keyword splat's record or union holds untyped, but not where a
    # positional splat's tuple (`*[untyped]`) does, and its member then
    # fits whichever overload scarp took. The document does not say which
    # overloads the call reached could disagree, so every typed call
    # counts, and a splat counts as known only where Project.known_splat?
    # would say so of its printed type: no untyped anywhere in it.
    #
    # A keyword splat of a plain call does not count: since `--with-fixes`
    # scarp weighs every such call against the overloads itself, whatever
    # the splat's type, and marks the result where they disagree. It weighs
    # no `super` before 0.4.2, so one there still counts.
    # @rbs file: Hash[String, untyped]
    # @rbs rows: Array[Results::Result]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], Array[Results::Result], untyped, Hash[untyped, untyped]) -> Array[Results::Result]
    def without_loose_splats(file, rows, root, parents)
      weighed = Set.new #: Set[[Integer, Integer, String]]
      if self.class.exact_joins_supported? # the first flag after scarp began to weigh them
        [root, *parents.keys].each { weighed << [_1.location.line, _1.location.column, _1.children[1].to_s] if %i[send csend].include?(_1.type) }
      end
      loose = (file["calls"] || []).filter_map do |entry|
        next unless entry["kind"] == "typed" && entry["return_type"] != "untyped"

        splats = (entry["arguments"] || []).select { _1["node"] == "splat" }.map { _1["type"] }
        splats += entry["keyword_splats"] || [] unless weighed.include?([entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("method_name")])
        # An untyped splat scarp weighs itself, against the overloads.
        next unless splats.any? { |type| type != "untyped" && !self.class.known_splat_text?(type) }

        [entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("method_name")]
      end
      return rows if loose.empty?

      defs = [root, *parents.keys].select { %i[def defs].include?(_1.type) }
      held = {} #: Hash[[Integer, String, bool], String]
      loose.each do |line, column, name|
        inner = defs.select { |node| holds_place?(node, line, column) }.min_by { _1.location.expression.size }
        next unless inner

        singleton = inner.type == :defs
        held[[inner.location.line, (singleton ? inner.children[1] : inner.children[0]).to_s, singleton]] ||= "splat passed to `#{name}`"
      end
      rows.map do |row|
        input = held[[row.line, row.name, row.singleton]] or next row

        row.with(body: "untyped", input: input, returns: row.returns.map { "untyped" })
      end
    end

    # Whether a splat's type as scarp prints it holds no untyped and is an
    # Array, a Hash, a record, a tuple, nil, or a union of them.
    # @rbs type: String?
    #: (String?) -> bool
    def self.known_splat_text?(type)
      return false if type.nil? || type.match?(/\buntyped\b/)

      top_arms(type).all? { |arm| arm == "nil" || arm.match?(/\A::(Array|Hash)(\[|\z)/) || arm.start_with?("{", "[") }
    end

    # The arms of a union as scarp prints it, split only outside brackets,
    # braces, and parentheses, so `::Hash[::Symbol, (::A | ::B)]` is one
    # arm. A union wrapped in parentheses whole is read inside them.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.top_arms(type)
      arms = [] #: Array[String]
      depth = 0
      start = 0
      type.each_char.with_index do |char, index|
        if "([{".include?(char) then depth += 1
        elsif ")]}".include?(char) then depth -= 1
        elsif depth.zero? && type[index - 1, 3] == " | "
          arms << type[start...(index - 1)].to_s
          start = index + 2
        end
      end
      arms << type[start..].to_s
      return top_arms(type[1...-1].to_s) if arms.one? && type.start_with?("(") && type.end_with?(")")

      arms
    end

    # @rbs node: untyped
    # @rbs line: Integer
    # @rbs column: Integer
    #: (untyped, Integer, Integer) -> bool
    def holds_place?(node, line, column)
      expression = node.location.expression
      after_start = line > expression.line || (line == expression.line && column >= expression.column)
      before_end = line < expression.last_line || (line == expression.last_line && column <= expression.last_column)
      after_start && before_end
    end

    # A guard can select an overload on an untyped argument without
    # choosing the successful result. Keep a factory's own model only
    # when every overload creates that model and every other exit raises.
    # @rbs file: Hash[String, untyped]
    # @rbs rows: Array[Results::Result]
    # @rbs parents: Hash[untyped, untyped]
    # @rbs unknown: Set[[Integer, String, bool]]
    #: (Hash[String, untyped], Array[Results::Result], Hash[untyped, untyped], Set[[Integer, String, bool]]) -> Array[Results::Result]
    def with_creation_exits(file, rows, parents, unknown)
      rows.each_with_index.map do |row, i|
        next row unless row.singleton && row.owner && row.body == "untyped" && row.returns.empty? && !row.built
        next row if unknown.include?([row.line, row.name, true])
        entry = file.fetch("results").fetch(i)
        type = "(#{row.owner} & #{row.owner}::_Unsaved)"
        next row unless entry["body_type"] == type && entry["chosen_by_untyped"] && !entry["untyped_branch"]

        defs = parents.keys.select { %i[def defs].include?(_1.type) && _1.location.line == row.line }
        next row unless defs.size == 1
        definition = defs.first
        next row if definition.type == :defs && definition.children.first.type != :self
        next row unless definition.children[-3].to_s == row.name

        body = definition.children.last
        next row unless body
        pending = [body] #: Array[untyped]
        pending.each { |node| pending.concat(node.children.grep(::Parser::AST::Node)) }
        next row if pending.any? { |node| %i[block numblock itblock ensure retry redo break next return yield super zsuper def defs class module sclass].include?(node.type) }

        exits = creation_exits(body)
        next row unless exits.size == 1
        call = exits.first
        next row unless call && call.type == :send && call.children[0].nil? && call.children[1] == :create!
        attributes = call.children[2]
        next row unless call.children.size == 3 && %i[hash kwargs].include?(attributes.type) && attributes.children.all? { _1.type == :pair && _1.children.first.type == :sym }
        name = "#{row.owner}.create!"
        at = call.location.expression
        found = file.fetch("calls").select do |one|
          one["method_name"] == "create!" && one.dig("start", "line") == at.line && one.dig("start", "column") == at.column
        end
        next row unless found.size == 1 && found.first["kind"] == "typed" && found.first["method_decls"] == [name] && found.first["return_type"] == type

        choices = declared_overloads.of(name)
        next row unless choices && choices.map(&:returns).uniq == [type[1...-1]]

        row.with(body: type)
      end
    end

    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def creation_exits(node)
      case node&.type
      when :begin then creation_exits(node.children.last)
      when :if then node.children.drop(1).flat_map { creation_exits(_1) }
      when :rescue
        return [nil] if node.children.last
        creation_exits(node.children.first) + node.children[1...-1].flat_map { creation_exits(_1.children.last) }
      when :send then node.children[1] == :raise && raise_ends?(node) ? [] : [node]
      else [node]
      end
    end

    # An independent terminal literal survives an earlier overload choice, and
    # so do the literals of one class that every branch at the end gives.
    # @rbs file: Hash[String, untyped]
    # @rbs rows: Array[Results::Result]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs unknown: Set[[Integer, String, bool]]
    #: (Hash[String, untyped], Array[Results::Result], untyped, Hash[untyped, untyped], Set[[Integer, String, bool]]) -> Array[Results::Result]
    def with_literal_exits(file, rows, root, parents, unknown)
      nodes = [root, *parents.keys].select { _1.type == :def }.group_by { [_1.location.line, _1.children.first.to_s] }
      rows.each_with_index.map do |row, i|
        next row unless row.body == "untyped" && !row.built && !row.singleton && row.owner && row.returns.empty?
        next row if unknown.include?([row.line, row.name, false])
        entry = file.fetch("results").fetch(i)
        next row unless entry["chosen_by_untyped"] && !entry["untyped_branch"]
        definitions = nodes[[row.line, row.name]]
        next row unless definitions && definitions.one?

        body = definitions.first.children.last
        next row unless body

        pending = [body] #: Array[untyped]
        pending.each { |node| pending.concat(node.children.grep(::Parser::AST::Node)) }
        next row if pending.any? { |node| %i[block numblock itblock rescue ensure retry redo break next return yield super zsuper def defs class module sclass].include?(node.type) }

        types = terminal_values(body).map { _1 && LITERALS[_1.type] }.uniq
        # Not one?, which passes over the nil of a branch that is no literal.
        next row unless types.size == 1 && types.first && entry["body_type"] == types.first

        row.with(body: types.first)
      end
    end

    LITERALS = { str: "::String", dstr: "::String", int: "::Integer", sym: "::Symbol", float: "::Float" }.freeze #: Hash[Symbol, String]

    # The nodes a body may end with, one for each branch at its end, and nil
    # for a branch that the text leaves out, which gives nil.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def terminal_values(node)
      case node&.type
      when :begin then terminal_values(node.children.last)
      when :if then node.children.drop(1).flat_map { terminal_values(_1) }
      when :case then [*node.children[1..-2].map { _1.children.last }, node.children.last].flat_map { terminal_values(_1) }
      else [node]
      end
    end

    # A def that ends with a respond_to block takes the union of its arms
    # (FormatArms).
    # @rbs file: Hash[String, untyped]
    # @rbs rows: Array[Results::Result]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs replaced: ^(Symbol) -> bool
    #: (Hash[String, untyped], Array[Results::Result], untyped, Hash[untyped, untyped], ^(Symbol) -> bool) -> Array[Results::Result]
    def with_format_arms(file, rows, root, parents, replaced)
      calls = {} #: Hash[[Integer, Integer, Integer, Integer], [String, Array[String]]]
      (file["calls"] || []).each do |entry|
        key = [entry.dig("start", "line"), entry.dig("start", "column"), entry.dig("end", "line"), entry.dig("end", "column")] #: [Integer, Integer, Integer, Integer]
        # Where an argument is untyped, scarp may take one overload of
        # several, and the calls do not say so.
        given = [*entry["arguments"]&.map { _1["type"] }, *entry["keywords"]&.values, *entry["keyword_splats"]] #: Array[String?]
        type = given.any? { _1.nil? || _1.include?("untyped") } ? "untyped" : entry["return_type"].to_s
        calls[key] = [type, (entry["method_decls"] || []).uniq]
      end
      defs = {} #: Hash[[Integer, String], untyped]
      [root, *parents.keys].each do |node|
        next unless %i[def defs].include?(node.type)

        defs[[node.location.line, node.children[node.type == :def ? 0 : 1].to_s]] = node
      end
      rows.map do |row|
        node = defs[[row.line, row.name]]
        next row unless row.body == "untyped" && node

        type = FormatArms.type(node.children.last, ->(key) { calls[key] }, replaced)
        type ? row.with(body: type, input: nil) : row
      end
    end

    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Results::Assignment]
    def assignments(paths = [])
      selected = paths.to_set
      files = files_with_results
      files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && (paths.empty? || selected.include?(path))
        next [] if @templates.key?(path)

        root, parents = tree(path)
        file = with_compound_writes(file, root, parents) if root
        self.class.assignments_from(file, built: built_writes_in(root, parents), inputs: write_inputs(file, root, parents))
      end
    end

    # The writes of locals, from the document's `locals`, which a scarp
    # that does not report them leaves out: Reassigned then keeps every
    # such local's def untyped.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Reassigned::LocalWrite]
    def local_writes(paths = [])
      selected = paths.to_set
      files = files_with_results
      files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && (paths.empty? || selected.include?(path))

        @templates.key?(path) && !@pages_as_files ? [] : local_writes_in(path, file)
      end
    end

    #: () -> Array[Reassigned::LocalWrite]
    def template_local_writes
      files = files_with_results
      @templates.keys.flat_map do |path|
        file = files[path]
        file && file["kind"] == "ruby" && file["status"] == "typed" ? local_writes_in(path, file) : []
      end
    end

    # The writes of locals in one file of scarp's document.
    # @rbs path: String
    # @rbs file: Hash[String, untyped]
    #: (String, Hash[String, untyped]) -> Array[Reassigned::LocalWrite]
    def local_writes_in(path, file)
      entries = file["locals"] || []
      containers = entries.select { self.class.holds_elements?(_1.fetch("type")) }.map { [_1.dig("start", "line"), _1.dig("start", "column")] }
      mark_nil_refused(file)
      handed = containers.empty? ? Set.new : self.class.handed_writes(own_text(path), self.class.calls_from(file), containers.to_set)
      entries.map do |entry|
        place = [entry.dig("start", "line"), entry.dig("start", "column")]
        Reassigned::LocalWrite.new(path: path, line: place[0], column: place[1],
                                   name: entry.fetch("name"), type: self.class.exact(entry, entry.fetch("type")),
                                   loose: self.class.exact(entry, entry.fetch("type")) != entry.fetch("type") || handed.include?(place))
      end
    end

    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Parameters::Call]
    def calls(paths = [])
      selected = paths.to_set
      files = @files || check
      found = files.keys.sort.flat_map do |path|
        file = files.fetch(path)
        next [] unless file["kind"] == "ruby" && file["status"] == "typed" && (paths.empty? || selected.include?(path))

        @templates.key?(path) && !@pages_as_files ? [] : calls_in(path, file)
      end #: Array[Parameters::Call]
      Interfaces.unsettled(found)
    end

    #: () -> Array[Parameters::Call]
    def template_calls
      files = @files || check
      found = @templates.keys.flat_map do |path|
        file = files[path]
        file && file["kind"] == "ruby" && file["status"] == "typed" ? calls_in(path, file) : []
      end
      Interfaces.unsettled(found)
    end

    # The calls of one file of scarp's document.
    # @rbs path: String
    # @rbs file: Hash[String, untyped]
    #: (String, Hash[String, untyped]) -> Array[Parameters::Call]
    def calls_in(path, file)
      mark_nil_refused(file)
      calls = self.class.unread_hashes(own_text(path), self.class.calls_from(file))
      # Neither overload choices nor loop sources can change an argument
      # when the document has none. Include calls built by the checker,
      # since they can share a line and a name with a call in the source.
      return calls if (file["calls"] || []).all? { (_1["arguments"] || []).empty? && (_1["keywords"] || {}).empty? }

      # A typed result selected with an unknown input cannot certify
      # another argument. The document lacks the overloads, so the
      # signatures say whether the call can reach two that differ.
      uncertain = (file["calls"] || []).select do |entry|
        next false unless entry["kind"] == "typed" && entry["return_type"] != "untyped"
        # The type of a hash literal leaves an untyped element out.
        given = (entry["arguments"] || []).map { _1["node"] == "hash" ? "untyped" : _1["type"] || "untyped" }
        given.concat((entry["keywords"] || {}).values.map { _1.nil? || _1.start_with?("{", "::Hash[") ? "untyped" : _1 })
        given.any? { _1.include?("untyped") }
      end
      # Without a possible choice, only a loop, break or keyword splat
      # can make hold_loop_arguments change a call. Check the parser's
      # input so a match in a comment merely costs a parse.
      return calls if uncertain.empty? && !tree_text(path).match?(/while|until|for|break|\*\*/)

      root, parents = tree(path)
      return calls unless root

      choices = Set.new #: Set[[Integer, String]]
      uncertain.each do |entry|
        next if declared_overloads.agree?(entry["method_decls"] || [], shapes_of(entry))

        choices << [entry.dig("start", "line"), entry.fetch("method_name")]
      end
      calls = calls.map { choices.include?([_1.line, _1.name]) ? _1.with(gives: nil) : _1 } unless choices.empty?
      hold_loop_arguments(calls, root, parents, choices)
    end

    # The ways a call of the document may be read by Overloads: with its
    # block where the document shows one, else with and without.
    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[Overloads::Call]
    def shapes_of(entry)
      nodes = (entry["arguments"] || []).map { _1["node"] }
      spread, single = nodes.partition { SPREADS.include?(_1) }
      blocks = entry.key?("block_pass") || BLOCK_CALLS.include?(entry["node"]) ? [true] : [true, false]
      loose = loose_arguments(entry)
      blocks.map do |block|
        Overloads::Call.new(positionals: single.size, splat: !spread.empty?, keywords: (entry["keywords"] || {}).keys,
                            keyword_splat: !(entry["keyword_splats"] || []).empty?, block: block, loose: loose)
      end
    end

    # What the signatures of this check say of the overloads of a method.
    #: () -> DeclaredOverloads
    def declared_overloads
      kept = @overloads
      return kept if kept && @overloads_key == @checked_key

      @overloads_key = @checked_key
      (@overloads ||= DeclaredOverloads.new).read(library_texts.merge(signature_files.to_h { [_1, Inputs.text(File.join(@root, _1))] }))
    end

    # A typed file can still contain a section where the checker stopped.
    #: (Array[String]) -> Array[String]
    def unchecked_sources(paths)
      files = @files || {}
      paths.reject do |path|
        file = files[path]
        file && file["kind"] == "ruby" && file["status"] == "typed" &&
          file.fetch("unchecked").none? { _1["reason"] == "unexpected_error" } &&
          file.fetch("diagnostics").none? { _1["code"] == UNEXPECTED }
      end
    end

    # The files of scarp's document, which is the calls JSON a rename tool
    # reads, templates included: path, kind, status, calls, and
    # diagnostics. A file scarp does not read has the status unread.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[Hash[String, untyped]]
    def call_files(paths)
      files = @files || check
      paths.map do |path|
        file = files[path] or next({ "path" => path, "kind" => "ruby", "status" => "unread" })

        row = file.slice("path", "kind", "status", "calls", "diagnostics")
        row["calls"] = original_test_calls(path, row["calls"]) if row["calls"]
        row
      end
    end

    # @rbs paths: Array[String]
    #: (Array[String]) -> Set[[String, Integer, Integer, String]]
    def true_calls(paths)
      selected = paths.to_set
      found = Set.new #: Set[[String, Integer, Integer, String]]
      (@files || check).each do |path, file|
        next unless file["kind"] == "ruby" && file["status"] == "typed" && selected.include?(path)

        (file["calls"] || []).each do |entry|
          next if entry["built"] || entry["receiver"] || entry["kind"] != "typed" || !Results.always_true?(entry["return_type"])
          next if (entry["arguments"] || []).any? { (_1["type"] || "untyped") == "untyped" } || (entry["keywords"] || {}).values.any? { (_1 || "untyped") == "untyped" }
          next unless (entry["keyword_splats"] || []).empty?

          found << [path, entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("method_name")]
        end
      end
      found
    end

    # Every place of the files that gives a value, with its type. An untyped
    # branch counts here as it does in the rounds (`--exact-joins`), so this
    # is a run of its own. The flags that go beyond Steep stay out: a number
    # that hung on them would say something else on another machine. scarp
    # reads the texts that a check reads, in which `[count, 0].max` stands as
    # an index (PickedValues), so such a line has one literal more.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Hash[String, Array[ValueCoverage::Place]?]?
    def values(paths)
      return unless self.class.flags.include?("--values") && self.class.exact_joins_supported?

      changed, = checked_inputs
      args = %w[check --format=json --values --exact-joins]
      args << "--validate=skip" if self.class.skipping_supported?
      args << "--with-fixes" if self.class.with_fixes_supported?
      read = JSON.parse(check_text(changed, args)).fetch("files").to_h { [_1.fetch("path"), _1["values"]] } #: Hash[String, Array[Hash[String, untyped]]?]
      paths.to_h { |path| [path, read[path]&.map { ValueCoverage::Place.new(kind: _1.fetch("kind"), state: _1.fetch("state"), type: _1["type"]) }] }
    end

    # This project where scarp prints results with the facts the rounds
    # read and joins types as they need (SteepJoins), else a Steep project
    # that reads the files as this one does. Without either a result can be
    # close, and sigfactory writes a type exact or not at all.
    #: () -> Project
    def answering_results = self.class.results_supported? && self.class.exact_joins_supported? ? self : Project.new(@root).read_as(self)

    # scarp answers for a file it reads or says it does not read it, so no
    # file is left without an answer as one that Steep raised on is.
    #: () -> Hash[String, String]
    def failed = {}

    # From here on scarp runs with the flags of SIGFACTORY_SCARP_FLAGS.
    #: () -> void
    def extended
      return if @extended

      @extended = true
      reread
    end

    # The command reads the whole folder on each run.
    # @rbs _paths: Array[String]
    #: (Array[String]) -> void
    def reread_signatures(_paths) = reread

    # The next answer asks scarp again, since the signatures may have
    # changed. Where nothing did, which the key of the inputs says, the
    # document of the last run answers.
    #: () -> void
    def reread
      files = @files
      @last_run = [files, @trees, @checked_key, @with_results, @with_signatures, @with_hints] if files
      @files = nil
    end

    private

    # @rbs n: untyped
    # @rbs calls: untyped
    # @rbs bottom: bool
    #: (untyped, untyped, bool) -> bool
    def partial_send?(n, calls, bottom)
      call = %i[block numblock itblock].include?(n.type) ? n.children.first : n
      return !bottom unless %i[send csend].include?(call.type)

      # Calls with blocks can span either the send or the block.
      # No matching evidence, or one refused alternative, keeps the hold.
      entries = [range_of(call), range_of(n)].uniq.flat_map { calls[[_1, call.children[1].to_s]] || [] }
      # Kernel#raise never returns, so its bot hides no value (RAISING).
      return entries.any? { _1["return_type"] == "bot" && !raising_entry?(_1) } if bottom
      # Where raise is Ruby's own (raise_ends), an exit that reached only
      # Kernel#raise or fail gives no value (Project#partial_call?).
      return false if !entries.empty? && raise_ends?(call) && entries.all? { _1["return_type"] == "bot" && raising_entry?(_1) }

      entries.empty? || entries.any? { |entry|
        (entry["kind"] != "typed" && !(entry["kind"] == "untyped" && @untyped_answers.key?(call.children[1].to_s)) && !entry["nil_refused"]) || !entry["return_type"] || %w[bot untyped].include?(entry["return_type"])
      }
    end

    # Marks the refused calls that still give what their method declares
    # (NilArguments). A call with another diagnostic anywhere in it keeps its
    # doubt.
    # @rbs file: Hash[String, untyped]
    #: (Hash[String, untyped]) -> void
    def mark_nil_refused(file)
      return if file["nil_refused_marked"]

      file["nil_refused_marked"] = true
      refused = (file["calls"] || []).select { _1["kind"] == "error" && !["untyped", "bot", nil].include?(_1["return_type"]) }
      refused.each do |entry|
        first, last = range_in(entry).each_slice(2).to_a
        found = (file["diagnostics"] || []).select do |row|
          from, to = range_in(row).each_slice(2).to_a
          (first <=> from).to_i <= 0 && (to <=> last).to_i <= 0
        end
        next if found.empty? || !found.all? { _1["code"] == NilArguments::ID && (type = NilArguments.refused_type(_1["header"].to_s)) && NilArguments.plain?(type) }

        names = entry["method_decls"] || [] #: Array[String]
        entry["nil_refused"] = !names.empty? && names.all? do |name|
          overloads = declared_overloads.of(name)
          overloads && NilArguments.settled?(name[/[^#.]+\z/].to_s, overloads, shapes_of(entry)) && declared_overloads.files_of(name).all? { NilArguments.rubys?(_1) }
        end
      end
    end

    # Whether scarp typed the call untyped, by every entry at its place.
    # @rbs n: untyped
    # @rbs calls: untyped
    #: (untyped, untyped) -> bool
    def untyped_send?(n, calls)
      entries = calls[[range_of(n), n.children[1].to_s]] || []
      !entries.empty? && entries.all? { _1["return_type"] == "untyped" }
    end

    # Whether a call entry reached only Kernel#raise or fail (Project::RAISING).
    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> bool
    def raising_entry?(entry)
      decls = entry.fetch("method_decls", nil) || [] #: Array[String]
      !decls.empty? && decls.all? { Project::RAISING.include?(_1) }
    end

    # scarp gives one row for each `return` it reads and says nothing of one
    # in a form that it takes as untyped, as in a branch of `case ... in`.
    # So a def that holds more of them gives an untyped value too.
    # @rbs rows: Array[Results::Result]
    # @rbs root: untyped
    #: (Array[Results::Result], untyped) -> Array[Results::Result]
    def with_unsaid_returns(rows, root)
      counts = Hash.new(0) #: Hash[[Integer, String, bool], Integer]
      nodes = [[root, nil]] #: Array[[untyped, [Integer, String, bool]?]]
      nodes.each do |node, place|
        case node.type
        when :def then place = [node.location.line, node.children[0].to_s, false]
        when :defs then place = [node.location.line, node.children[1].to_s, true]
        when :class, :module, :sclass then place = nil
        when :block, :numblock, :itblock
          call = node.children.first
          place = nil if call.type == :lambda || (call.type == :send && call.children[0].nil? && call.children[1] == :lambda)
        when :return then counts[place] += 1 if place
        end
        inner = place #: [Integer, String, bool]?
        node.children.each { nodes << [_1, inner] if _1.is_a?(Parser::AST::Node) }
      end
      rows.map { |row| counts[[row.line, row.name, row.singleton]] > row.returns.size ? row.with(returns: [*row.returns, "untyped"]) : row }
    end

    # The write entry of ||= or &&= describes the target, so its flags
    # can omit a lost branch on the RHS. Match only that write's position.
    # @rbs file: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Hash[String, untyped]
    def with_compound_writes(file, root, parents)
      mark_nil_refused(file)
      calls = (file["calls"] || []).reject { _1["built"] }.group_by { [range_in(_1), _1["method_name"]] }
      held = Set.new #: Set[[Integer, Integer, String]]
      [root, *parents.keys].each do |node|
        if node.type == :ivasgn
          if loop_source?(written_value(node, parents[node]), parents)
            held << [node.location.line, node.location.column, node.children.first.to_s]
          end
          next
        end
        next unless %i[or_asgn and_asgn].include?(node.type)
        lhs, rhs = node.children
        next unless lhs.type == :ivasgn

        joined = %i[begin kwbegin if case case_match and or rescue].include?(rhs.type)
        risk = partial_exit?(rhs, ->(part) { partial_send?(part, calls, false) }, joined)
        held << [lhs.location.line, lhs.location.column, lhs.children.first.to_s] if risk
      end
      return file if held.empty?

      file.merge("assignments" => (file["assignments"] || []).map do |entry|
        key = [entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("name")]
        held.include?(key) ? entry.merge("untyped_branch" => true) : entry
      end)
    end

    # Maps each def in the parsed tree to the one-line source of its body's
    # last expression, keyed by [line, name, singleton].
    # A final write is also the result. A lost branch can be marked
    # on the write alone, so match its exact place, even on a shared line.
    # @rbs file: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, untyped) -> [Hash[[Integer, String, bool], String?], Hash[[Integer, String, bool], String?], Set[[Integer, String, bool]]]
    def body_ends_in(file, root, parents)
      inputs = {} #: Hash[[Integer, String, bool], String?]
      texts = {} #: Hash[[Integer, String, bool], String?]
      unknown = Set.new #: Set[[Integer, String, bool]]
      return [texts, inputs, unknown] unless root

      ends = body_ends(file, parents)
      [root, *parents.keys].each do |node|
        next unless %i[def defs].include?(node.type)

        name = (node.type == :def ? node.children[0] : node.children[1]).to_s
        body = node.type == :def ? node.children[2] : node.children[3]
        singleton = node.type == :defs || in_sclass?(node, parents)
        key = [node.location.line, name, singleton] #: [Integer, String, bool]
        # Two classes on one line can share a key. Neither body is evidence for the other.
        texts[key] = texts.key?(key) ? nil : body_text_of(body)
        partial, input = ends.call(body)
        unknown << key if partial
        inputs[key] = input
      end
      [texts, inputs, unknown]
    end

    # What a body's end says beyond scarp's type: whether part of the value
    # it ends with is unknown, and the input that made it so, as
    # body_ends_in reads it for a def and block_results for a block.
    # @rbs file: Hash[String, untyped]
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], Hash[untyped, untyped]) -> ^(untyped) -> [bool, String?]
    def body_ends(file, parents)
      partial_writes = Set.new #: Set[[Integer, Integer, String]]
      written = (file["locals"] || []).to_h { [[_1.dig("start", "line"), _1.dig("start", "column"), _1.fetch("name")], _1.fetch("type").to_s] } #: Hash[[Integer, Integer, String], String]
      (file["locals"] || []).each do |entry|
        next unless entry["untyped_branch"] || entry["chosen_by_untyped"]

        partial_writes << [entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("name")]
      end
      mark_nil_refused(file)
      calls = (file["calls"] || []).reject { _1["built"] }.group_by { [range_in(_1), _1["method_name"]] }
      writes = Set.new #: Set[[Integer, Integer, String]]
      (file["assignments"] || []).each do |entry|
        next unless self.class.exact(entry, entry.fetch("type")) == "untyped"

        writes << [entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("name")]
      end
      lambda do |body|
        partial = partial_result?(body, parents, ->(n, bottom) {
          # A scarp that types `x ||= y` as `x = y` lists no such write.
          if %i[or_asgn and_asgn].include?(n.type)
            place = [n.location.line, n.location.column, n.children.first.children.first.to_s] #: [Integer, Integer, String]
            next partial_writes.include?(place) || !Reassigned.single?(written.fetch(place, "untyped"))
          end
          if n.type == :lvasgn
            next partial_writes.include?([n.location.line, n.location.column, n.children.first.to_s])
          end
          partial_send?(n, calls, bottom)
        }, ->(n) { untyped_send?(n, calls) })
        input = unknown_input(body, ->(part) {
          call = %i[send csend].include?(part.type) ? part : part.children.first
          entry = entry_of(file, call)
          [entry&.fetch("return_type", nil) == "untyped", entry&.fetch("receiver_type", nil) == "untyped"]
        })
        last = body
        last = last.children.last while last && %i[begin kwbegin].include?(last.type)
        partial ||= !!last && last.type == :ivasgn && writes.include?([last.location.line, last.location.column, last.children[0].to_s])
        [partial, input]
      end
    end

    # The defs in the parsed tree whose body ends with, or returns, a hash
    # the code builds with its keys written out, keyed as body_ends_in.
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> Set[[Integer, String, bool]]
    def built_ends_in(root, parents)
      found = Set.new #: Set[[Integer, String, bool]]
      return found unless root

      [root, *parents.keys].each do |node|
        next unless %i[def defs].include?(node.type)

        name = (node.type == :def ? node.children[0] : node.children[1]).to_s
        body = node.type == :def ? node.children[2] : node.children[3]
        found << [node.location.line, name, node.type == :defs || in_sclass?(node, parents)] if ends_built?(body)
      end
      found
    end

    # Match columns too: the same line can write a variable twice.
    # @rbs file: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Hash[[Integer, Integer], String]
    def write_inputs(file, root, parents)
      inputs = {} #: Hash[[Integer, Integer], String]
      return inputs unless root

      wanted = (file["assignments"] || []).filter_map do |entry|
        [entry.dig("start", "line"), entry.dig("start", "column")] if self.class.exact(entry, entry.fetch("type")) == "untyped"
      end.to_set
      return inputs if wanted.empty?

      [root, *parents.keys].each do |node|
        next unless node.type == :ivasgn && wanted.include?(place(node))

        value = written_value(node, parents[node])
        input = unknown_write_input(value) do |part, call, index|
          if call
            entry = entry_of(file, call)
            (index ? entry&.dig("arguments", index, "type") : entry&.fetch("receiver_type", nil)) == "untyped"
          else
            %i[send csend].include?(part.type) && entry_of(file, part)&.fetch("return_type", nil) == "untyped"
          end
        end
        inputs[place(node)] = input if input
      end
      inputs
    end

    # The writes of instance variables in the parsed tree whose value is a
    # hash the code builds with its keys written out, by line and name.
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> Set[[Integer, String]]
    def built_writes_in(root, parents)
      found = Set.new #: Set[[Integer, String]]
      return found unless root

      [root, *parents.keys].each do |node|
        case node.type
        when :ivasgn
          found << [node.location.line, node.children[0].to_s] if built_hash?(node.children[1])
        when :or_asgn, :and_asgn
          lhs = node.children[0]
          found << [lhs.location.line, lhs.children[0].to_s] if lhs.is_a?(::Parser::AST::Node) && lhs.type == :ivasgn && built_hash?(node.children[1])
        end
      end
      found
    end

    #: () -> Hash[String, Hash[String, untyped]]
    def files_with_results
      files = @files
      return files if files && @with_results
      raise Unsupported, "scarp does not print results with the facts sigfactory reads" unless self.class.results_supported?

      check(results: true)
    end

    # Runs scarp on the app and returns each file of its document by path.
    # The document goes through a file: with every call it is large, and a
    # file needs no reader while scarp writes. A round asks for results,
    # diagnostics, and results again with nothing written between, and each
    # run of scarp took seconds on a large app, so a run whose inputs are
    # the ones of the last run gives that run's document again. A document
    # with results holds the diagnostics too.
    #
    # The rounds read the Ruby files alone, and what scarp says of those is
    # the same with the check of the signature files and without. That check
    # took half of a run on an app with 1,400 of them, so while the rounds
    # read bodies (exact_joins) a run leaves it out.
    # @rbs results: bool
    # @rbs signatures: bool
    #: (?results: bool, ?signatures: bool) -> Hash[String, Hash[String, untyped]]
    def check(results: false, signatures: !@exact_joins)
      changed, key = checked_inputs
      files = @files
      signatures ||= !self.class.skipping_supported?
      # The document holds no hint that nobody asked for.
      hints = @missed_nils
      return files if files && key == @checked_key && (@with_results || !results) && (@with_signatures || !signatures) && (@with_hints || !hints)

      if (last = @last_run) && last[2] == key && (last[3] || !results) && (last[4] || !signatures) && (last[5] || !hints)
        @files, @trees, @checked_key, @with_results, @with_signatures, @with_hints = last
        return last.first
      end

      # A document of a large app takes much memory, and this one is past:
      # the next one is read with no other beside it.
      last = files = @last_run = @files = nil
      @trees = {} #: Hash[String, [untyped, Hash[untyped, untyped]]]
      args = ["check", "--format=json", "--calls"]
      args << "--results" if results
      args << "--validate=skip" unless signatures
      args << "--severity-level=hint" if hints
      args << "--with-fixes" if self.class.with_fixes_supported?
      exts = @extensions ||= self.class.extensions
      args.concat(exts - [UNTYPED_ANSWERS]) if @extended && !@exact_joins
      args << "--exact-joins" if @exact_joins && self.class.exact_joins_supported?
      if !@untyped_answers.empty? && self.class.untyped_answers_supported? && (@exact_joins || (@extended && exts.include?(UNTYPED_ANSWERS)))
        args << "#{UNTYPED_ANSWERS}=#{@untyped_answers.map { |name, type| "#{name}:#{type}" }.join(",")}"
      end
      # The rounds for handwritten types can ask the same question again.
      # Match the source and signature digest, Steepfile and checker flags.
      # Keep the raw text because marking changes the parsed document.
      reports = @round_checks
      if reports && @exact_joins && results && !signatures
        query = [@root, key, @steepfile, args] #: [String, String, String, Array[String]]
        raw = reports.delete(query) || check_text(changed, args)
        reports[query] = raw
        reports.shift while reports.values.sum(&:bytesize) > REPORT_BYTES
      else
        raw = check_text(changed, args)
      end
      document = JSON.parse(raw)
      @with_results = results
      @with_signatures = signatures
      @with_hints = hints
      @checked_key = key
      @files = read = document.fetch("files").to_h { [_1.fetch("path"), _1] } #: Hash[String, Hash[String, untyped]]
      read.each do |path, file|
        next unless file["kind"] == "ruby" && file["status"] == "typed"

        unnamed = name_computed_keys(path, file)
        mark_none_passed(path, file, unnamed) if results
      end
      read
    end

    #: (Hash[String, String], Array[String]) -> String
    def check_text(changed, args)
      Tempfile.create(["sigfactory", ".json"]) do |output|
        output.close
        _, err, status = in_checked_root(changed) { |dir| Open3.capture3(Scarp.command_env, Scarp.executable, *args, "--output=#{output.path}", chdir: dir) }
        unless [0, 1].include?(status.exitstatus)
          # scarp names a duplicated declaration in its own words; Steep's
          # loader names the libraries, as the Steep project says them.
          conflict = library_conflict if err.include?("DuplicatedDeclaration")
          raise LibraryConflict, conflict if conflict
          raise Failed, err.empty? ? "scarp check failed (#{status})" : err.chomp
        end

        File.read(output.path, encoding: "UTF-8")
      end
    end

    # What a write of a variable is in the parser's tree.
    WRITES = %i[ivasgn lvasgn optarg kwoptarg op_asgn or_asgn and_asgn masgn].freeze #: Array[Symbol]

    # The document leaves out a keyword whose name is no symbol written there,
    # as in `put(key => 1)`, and says nothing of it, so the call would read as
    # one without. It gets a splat of keywords, since the key may be any of
    # them. Gives the calls that had one.
    # @rbs path: String
    # @rbs file: Hash[String, untyped]
    #: (String, Hash[String, untyped]) -> Set[Hash[String, untyped]]
    def name_computed_keys(path, file)
      found = Set.new.compare_by_identity #: Set[Hash[String, untyped]]
      return found unless tree_text(path).match?(/=>|["']:/)

      root, parents = tree(path)
      return found unless root

      places = [root, *parents.keys].filter_map do |node| #$ [Integer, Integer]
        next unless node.type == :kwargs && node.children.any? { _1.type == :pair && _1.children[0].type != :sym }

        call = parents.fetch(node)
        [call.location.line, call.location.column]
      end.to_set #: Set[[Integer, Integer]]
      return found if places.empty?

      (file["calls"] || []).each do |entry|
        next unless places.include?([entry.dig("start", "line"), entry.dig("start", "column")])

        entry["keyword_splats"] = [*entry["keyword_splats"], "untyped"]
        found << entry
      end
      found
    end

    # Marks each value of the document that holds a call whose last arguments
    # may be nil and count as none, as `[3, 1].max(x)`: scarp weighs the
    # overloads that take the arguments as they stand, and not the ones that
    # take fewer. The mark is scarp's own, of a value whose type one overload
    # of several gave. A call with a keyword that the document left out
    # (unnamed) was weighed without it, so its value stands only where every
    # overload gives one type.
    # @rbs path: String
    # @rbs file: Hash[String, untyped]
    # @rbs unnamed: Set[Hash[String, untyped]]
    #: (String, Hash[String, untyped], Set[Hash[String, untyped]]) -> void
    def mark_none_passed(path, file, unnamed)
      places = (file["calls"] || []).filter_map do |entry| #$ [Integer, Integer]
        next unless entry["kind"] == "typed" && entry["return_type"] != "untyped"

        if unnamed.include?(entry)
          next if declared_overloads.returns(entry["method_decls"] || [], shapes_of(entry))&.size == 1
        else
          next unless loose_arguments(entry).positive?
          next if declared_overloads.agree?(entry["method_decls"] || [], shapes_of(entry))
        end

        [entry.dig("start", "line").to_i, entry.dig("start", "column").to_i]
      end
      return if places.empty?

      root, parents = tree(path)
      nodes = root ? [root, *parents.keys].select { _1.location.expression }.group_by { [_1.location.line, _1.location.column] } : {} #: Hash[[Integer, Integer], Array[untyped]]
      { "results" => %i[def defs], "blocks" => %i[block numblock itblock], "assignments" => WRITES, "locals" => WRITES }.each do |list, kinds|
        (file[list] || []).each do |entry|
          around = nodes.fetch([entry.dig("start", "line"), entry.dig("start", "column")], []).select { kinds.include?(_1.type) }.max_by { _1.location.expression.size }
          around = parents[around] while around && parents[around] && %i[mlhs masgn].include?(parents[around].type)
          next if around && places.none? { |line, column| holds_place?(around, line, column) }

          [entry, *entry["returns"]].each { _1["chosen_by_untyped"] = true }
        end
      end
    end

    # How many of a call's positional arguments at the end have no known type,
    # so that each may be nil.
    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Integer
    def loose_arguments(entry)
      (entry["arguments"] || []).reverse.take_while { !SPREADS.include?(_1["node"]) && Results.arms(_1["type"] || "untyped").include?("untyped") }.size
    end

    # The Ruby files scarp is to read other than they are on disk, and a
    # digest of everything a run reads that a run of sigfactory can change:
    # each checked text as the checker reads it, and each signature file.
    #: () -> [Hash[String, String], String]
    def checked_inputs
      digest = Digest::SHA256.new
      digest << "exact joins\0" if @exact_joins
      digest << "extended\0" if @extended
      digest << "answers\0" << @untyped_answers.to_a.join("\0") << "\0"
      changed = {} #: Hash[String, String]
      # Walk the tree once for both Ruby and Rake. Sort only the paths
      # that enter the digest, after adding any explicit edits below.
      files = [] #: Array[String]
      Dir.glob("**/*", base: @root, sort: false) do |path|
        files << path if path.end_with?(".rb") || RakeFiles.file?(path)
      end
      # A temporary project can link entire source directories. Globs skip
      # those, but explicit edits still belong to the checked input.
      (files | (@in_place.keys | @said_anew.keys).select { File.file?(File.join(@root, _1)) }).sort.each do |file|
        next unless @steep.targets.any? { _1.possible_source_file?(Pathname(file)) }

        text = source(file)
        digest << file << "\0" << text << "\0"
        changed[file] = text unless text == File.read(File.join(@root, file), encoding: "UTF-8")
      end
      # A template is a file of its own for the checker, at a path no file
      # of the app has.
      @templates.each_value do |template|
        changed[template.checked] = noted_text(template.checked) if @steep.targets.any? { _1.possible_source_file?(Pathname(template.checked)) }
      end
      changed.merge!(@signed)
      # scarp reads the Steepfile of its folder, so the libraries the
      # project reads beyond the ones the file names go there.
      changed["Steepfile"] = @steepfile unless @steepfile == File.read(File.join(@root, "Steepfile"), encoding: "UTF-8")
      changed.merge!(@test_results)
      changed.sort.each { |path, text| digest << path << "\0" << text << "\0" }
      signature_files.each { digest << _1 << "\0" << File.binread(File.join(@root, _1)) << "\0" }
      [changed, digest.hexdigest]
    end

    # Every signature file of the targets, sigfactory's own included.
    #: () -> Array[String]
    def signature_files
      loader = Steep::Services::FileLoader.new(base_dir: Pathname(@root))
      @steep.targets.flat_map do |target|
        [*target.groups, target].flat_map do |group|
          pattern = group.signature_pattern
          next loader.each_path_in_patterns(pattern).map(&:to_s) unless sig_directory?(pattern)

          # Keep paths relative from the start. The files can change every
          # round, so enumerate them again and apply this group's ignores.
          Dir.glob("**/*.rbs", base: File.join(@root, "sig")).filter_map do |name|
            path = "sig/#{name}"
            path if File.file?(File.join(@root, path)) && !pattern.ignore?(Pathname(path))
          end
        end
      end.uniq.sort
    end

    # Yields the folder scarp checks: the app's root, or, when the checker
    # is to read some Ruby files other than they are on disk (`changed`), a
    # folder in its place that links to everything in the root but those
    # files, which it holds as the checker is to read them. scarp reads
    # files from disk only, and reports them by their paths from the
    # folder, which are the same in both.
    # @rbs changed: Hash[String, String]
    # @rbs &block: (String) -> [String, String, Process::Status]
    #: (Hash[String, String]) { (String) -> [String, String, Process::Status] } -> [String, String, Process::Status]
    def in_checked_root(changed, &block)
      return yield @root if changed.empty?

      Dir.mktmpdir("sigfactory-scarp") do |dir|
        mirror(dir, "", changed, changed.keys.flat_map { |path| ancestors(path) }.to_set)
        changed.each do |path, text|
          target = File.join(dir, path)
          # A compiled routes file can have no parent in the app.
          FileUtils.mkdir_p(File.dirname(target))
          File.write(target, text) unless File.exist?(target)
        end
        yield dir
      end
    end

    # @rbs path: String
    #: (String) -> Array[String]
    def ancestors(path)
      parts = path.split("/")
      (1...parts.size).map { parts.take(_1).join("/") }
    end

    # @rbs dir: String
    # @rbs relative: String
    # @rbs changed: Hash[String, String]
    # @rbs folders: Set[String]
    #: (String, String, Hash[String, String], Set[String]) -> void
    def mirror(dir, relative, changed, folders)
      Dir.children(File.join(@root, relative)).each do |entry|
        path = relative.empty? ? entry : "#{relative}/#{entry}"
        target = File.join(dir, path)
        if (text = changed.fetch(path, nil))
          File.write(target, text)
        elsif folders.include?(path)
          Dir.mkdir(target)
          mirror(dir, path, changed, folders)
        else
          File.symlink(File.join(@root, path), target)
        end
      end
    end

    # @rbs path: String
    #: (String) -> String
    def tree_text(path) = @templates.key?(path) ? own_text(path) : with_picks(own_text(path), path)

    # The parser's tree of a file and each node's parent, read once a check,
    # and again only where the text is another than the last one: most files
    # keep theirs through all the rounds.
    # @rbs path: String
    #: (String) -> [untyped, Hash[untyped, untyped]]
    def tree(path)
      @trees[path] ||= begin
        # The calls of scarp's document have the names of the text it read.
        text = tree_text(path)
        read = @parsed[path]
        unless read && read.first == text
          buffer = ::Parser::Source::Buffer.new(path, 1, source: text)
          root = Steep::Source.new_parser.parse(buffer)
          parents = root ? parents_of(root) : {} #: Hash[untyped, untyped]
          read = @parsed[path] = [text, [root, parents]]
        end
        read.last
      end
    end

    # @rbs node: untyped
    #: (untyped) -> [Integer, Integer, Integer, Integer]?
    def range_of(node)
      at = node.location.expression or return nil
      [at.line, at.column, at.last_line, at.last_column]
    end

    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> [Integer, Integer, Integer, Integer]
    def range_in(entry) = [entry.dig("start", "line"), entry.dig("start", "column"), entry.dig("end", "line"), entry.dig("end", "column")]

    # @rbs path: String
    #: (String) -> Hash[[Integer, Integer, String], Array[String]]
    def reached_at(path) = self.class.reached((@files || check)[path]&.fetch("calls", nil) || [])

    # The document's call of a send of the tree, by its range and name. A
    # call Steep builds around the tree's nodes has no send of its own.
    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    #: (Hash[String, untyped], untyped) -> Hash[String, untyped]?
    def entry_of(file, node)
      index = (file["sends"] ||= (file["calls"] || []).reject { _1["built"] }.group_by { [range_in(_1), _1["method_name"]] })
      index[[range_of(node), node.children[1].to_s]]&.first
    end

    # @rbs file: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[[Diagnostic, (Call | Read)?]]
    def signature_diagnostics(file)
      rows = file.fetch("diagnostics").reject { Project.written_deprecation?(file.fetch("path"), _1.fetch("code")) } #: Array[Hash[String, untyped]]
      rows.map { [diagnostic(file, _1, "error"), nil] }
    end

    # @rbs file: Hash[String, untyped]
    # @rbs found: Hash[String, untyped]
    # @rbs severity: String
    #: (Hash[String, untyped], Hash[String, untyped], String) -> Diagnostic
    def diagnostic(file, found, severity)
      Diagnostic.new(path: file.fetch("path"), line: found.dig("start", "line"), column: found.dig("start", "column"), severity: severity,
                     id: found.fetch("code"), message: found.fetch("header"), model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    end

    # @rbs file: Hash[String, untyped]
    # @rbs untyped: bool
    # @rbs hints: bool
    #: (Hash[String, untyped], untyped: bool, ?hints: bool) -> Array[[Diagnostic, (Call | Read)?]]
    def source_diagnostics(file, untyped:, hints: false)
      path = Pathname(file.fetch("path"))
      return [[not_checked_file(path, file.fetch("unchecked")), nil]] unless file["status"] == "typed"
      return [] if !untyped && file.fetch("diagnostics").empty? && file.fetch("unchecked").empty?

      root, parents = tree(file.fetch("path"))
      stopped = file.fetch("unchecked").select { _1["reason"] == "unexpected_error" && _1["start"] }
      found = stopped.map do |code|
        [not_checked(path, code.dig("start", "line"), code.dig("start", "column"), "scarp stopped on this code, so it is not checked: #{code["message"]}"), nil]
      end #: Array[[Diagnostic, (Call | Read)?]]
      file.fetch("diagnostics").each do |reported|
        next unless (hints || SEVERITIES.value?(reported["severity"]) || missed_nil?(reported["code"].to_s, reported["header"].to_s)) && reported["code"] != UNEXPECTED

        row = diagnostic(file, reported, reported["severity"] || "hint")
        if row.id == NO_METHOD
          row = row.with(nil_read: NilReads.key(node_of(reported, root, parents), reported.dig("call", "receiver_type"), parents))
        end
        found << [row, call_under(file, reported, root, parents) || read_under(file, reported, root, parents)]
      end
      found.concat(untyped_calls(file, root, parents).map { [_1, nil] }) if untyped
      Project.by_place(found)
    end

    # A file with no typing: it did not parse, or the check stopped on it.
    # @rbs path: Pathname
    # @rbs unchecked: Array[Hash[String, untyped]]
    #: (Pathname, Array[Hash[String, untyped]]) -> Diagnostic
    def not_checked_file(path, unchecked)
      syntax = unchecked.find { _1["reason"] == "syntax_error" && _1["start"] }
      return not_checked(path, 1, 0, "scarp stopped on this file, so none of it is checked") unless syntax

      not_checked(path, syntax.dig("start", "line"), syntax.dig("start", "column"),
                  "scarp cannot parse this file, so none of it is checked: #{syntax["message"]}")
    end

    # The node a diagnostic sits on. The document gives its range; one on a
    # call is found through the call, because Steep reports some of those at
    # the selector.
    # @rbs reported: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> untyped
    def node_of(reported, root, parents)
      # Keep just the last tree. Parser nodes from different files can be
      # structurally equal. Both identities must match before reusing buckets.
      index = @node_index
      unless index && index[0].equal?(root) && index[1].equal?(parents)
        nodes = [root, *parents.keys]
        calls = nodes.select { %i[send csend].include?(_1.type) }
        # A one-line call can cover a selector only on that line. Keep
        # multiline calls together, including chains with the dot below.
        by_name = calls.group_by do |call|
          at = call.location.expression
          [call.children[1].to_s, at && at.line == at.last_line ? at.line : nil] #: [String, Integer?]
        end
        by_range = nodes.group_by { range_of(_1) }
        index = @node_index = [root, parents, by_name, by_range]
      end
      range = range_in(reported)
      name = reported.dig("call", "method_name")
      if name
        candidates = (index[2][[name, range[0]]] || []) + (index[2][[name, nil]] || [])
        sends = candidates.select do |node|
          around = range_of(node)
          around && covers?(around, range)
        end
        sends.min_by { |node| (range_of(node) || raise).then { [_1[2] - _1[0], _1[3] - _1[1]] } }
      else
        exact = index[3][range] or return nil
        # The innermost of the nodes that share the range.
        exact.find { |node| exact.none? { parents[_1].equal?(node) } }
      end
    end

    # @rbs outer: [Integer, Integer, Integer, Integer]
    # @rbs inner: [Integer, Integer, Integer, Integer]
    #: ([Integer, Integer, Integer, Integer], [Integer, Integer, Integer, Integer]) -> bool
    def covers?(outer, inner)
      (outer.take(2) <=> inner.take(2)).to_i <= 0 && (outer.drop(2) <=> inner.drop(2)).to_i >= 0
    end

    # The read a refused call sits on, as Project#read_of finds it. The
    # document gives the refused call with the type of its receiver, which
    # is what the reader returned.
    # @rbs file: Hash[String, untyped]
    # @rbs reported: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Read?
    def read_under(file, reported, root, parents)
      return nil unless reported["code"] == NO_METHOD && root

      value = reported.dig("call", "receiver_type") or return nil
      node = node_of(reported, root, parents)
      return nil unless node && %i[send csend].include?(node.type)

      reader = node.children[0]
      return nil unless reader && reader.type == :send && reader.children.size == 2

      on = reader.children[0]
      unless on.nil? || on.type == :self
        receiver = entry_of(file, reader)&.fetch("receiver_type", nil) or return nil
      end
      Read.new(reader: reader.children[1].to_s, receiver: receiver&.to_s, value: value.to_s, method: node.children[1].to_s)
    end

    # The registry call an argument diagnostic is about, as Project#call_of
    # finds it.
    # @rbs file: Hash[String, untyped]
    # @rbs reported: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Call?
    def call_under(file, reported, root, parents)
      return nil unless ARGUMENT_DIAGNOSTICS.include?(reported["code"]) && root

      node = node_of(reported, root, parents)
      until node.nil? || call?(node)
        parent = parents[node]
        return nil unless parent && (ARGUMENT_PARTS.include?(parent.type) || call?(parent))
        return nil if call?(parent) && parent.children[0].equal?(node)

        node = parent
      end
      node && call_at(file, node, parents)
    end

    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Call?
    def call_at(file, node, parents)
      entry = entry_of(file, node) or return nil

      Call.new(method: node.children[1].to_s, receiver: receiver_in(entry), arguments: arguments_at(file, node, entry, parents))
    end

    # A call with no receiver reports its receiver as `self`, and the
    # document says what self is there.
    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> String
    def receiver_in(entry)
      receiver = entry["receiver_type"].to_s
      receiver == "self" ? entry["self_type"] || receiver : receiver
    end

    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs entry: Hash[String, untyped]
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[String, untyped], Hash[untyped, untyped]) -> Array[Argument]
    def arguments_at(file, node, entry, parents)
      positional = entry["arguments"] || []
      index = -1
      node.children.drop(2).flat_map do |child|
        next [] if child.type == :block_pass

        index += 1 unless child.type == :kwargs
        case child.type
        when :sym
          [Argument.new(keyword: nil, symbol: child.children[0].to_s, type: "::Symbol", at: place(child), value_at: place(child), inside: [])]
        when :kwargs, :hash
          types = child.type == :kwargs ? entry["keywords"] : positional.dig(index, "entries")
          child.children.filter_map do |pair|
            next unless pair.type == :pair && pair.children[0].type == :sym

            key, value = pair.children
            type = chosen_by_untyped?(file, value, parents) ? "untyped" : ((types || {})[key.children[0].to_s] || "untyped")
            Argument.new(keyword: key.children[0].to_s, symbol: nil, type: type, at: place(key), value_at: place(value), inside: Project.named_in(value))
          end
        else
          type = chosen_by_untyped?(file, child, parents) ? "untyped" : (positional.dig(index, "type") || "untyped")
          [Argument.new(keyword: nil, symbol: nil, type: type, at: place(child), value_at: place(child), inside: Project.named_in(child))]
        end
      end
    end

    # Whether scarp marked the value `chosen_by_untyped` in `locals` or
    # `assignments`, so sigfactory treats it as untyped when writing its
    # own column mismatch sentences.
    # @rbs file: Hash[String, untyped]
    # @rbs value: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> bool
    def chosen_by_untyped?(file, value, parents)
      case value.type
      when :lvar
        marked = (file["locals"] || []).each_with_object(Set.new) do |entry, set|
          next unless entry["chosen_by_untyped"]

          set << [entry.dig("start", "line"), entry.dig("start", "column"), entry.fetch("name")]
        end
        return false if marked.empty?

        name = value.children[0]
        OtherOverloads.writes_in(enclosing_scope(value, parents), name).any? do |write|
          marked.include?([write.location.line, write.location.column, name.to_s])
        end
      when :ivar
        name = value.children[0].to_s
        (file["assignments"] || []).any? { _1["chosen_by_untyped"] && _1["name"] == name }
      else
        false
      end
    end

    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> untyped
    def enclosing_scope(node, parents)
      current = parents[node]
      current = parents[current] while current && !LOCAL_SCOPES.include?(current.type) && parents[current]
      current || node
    end

    # What Steep says of the refusals of each file, by path, from the kept
    # answers where one was given for the same inputs. Steep reads every
    # signature again before it says anything, so it is asked only about
    # the rest, and not at all when there is none.
    # @rbs texts: Hash[String, String]
    # @rbs checked: Array[String]
    #: (Hash[String, String], Array[String]) -> Hash[String, Array[[Integer, Integer, String]]]
    def refusals_by_choice(texts, checked)
      ask = ->(left) { (@asked ||= Project.new(@root)).read_as(self).refused_by_choice(left) } #: ^(Hash[String, String]) -> Hash[String, Array[[Integer, Integer, String]]]
      return ask.(texts) unless @refusals.on?

      around = around_the_texts
      keys = texts.to_h { |path, text| [path, Digest::SHA256.hexdigest([around, @steep.target_for_source_path(Pathname(path))&.name, path, text].join("\0"))] }
      known = keys.filter_map { |path, key| (rows = @refusals.fetch(path, key)) && [path, rows] }.to_h
      left = texts.except(*known.keys)
      return known if left.empty?

      given = ask.(left)
      # Steep read the signatures after the key did. An answer about files
      # that changed between belongs to no key.
      @refusals.keep(given.to_h { |path, rows| [path, [keys.fetch(path), rows]] }, checked) if around == around_the_texts
      known.merge(given)
    end

    # A digest of everything but its text that decides what Steep says of a
    # file: Ruby, Steep, and the gems Steep runs on, each by its folder, which
    # names its version or its commit; sigfactory's own code; the Steepfile as the
    # project reads it; and for each target what the Steepfile gave it, which
    # may follow from more than its text, with every signature file it reads,
    # the app's and the libraries', by path and content. The facts and the
    # contracts reach Steep only through the signatures sigfactory wrote from
    # them and the notes in the text.
    #: () -> String
    def around_the_texts
      digest = Digest::SHA256.new
      digest << RUBY_DESCRIPTION << "\0" << steeps_gems.join("\0") << "\0"
      own = Dir.glob("**/*.rb", base: __dir__).sort.map { File.join(__dir__ || raise, _1) }
      own.each { digest << _1 << "\0" << File.binread(_1) << "\0" }
      digest << steepfile_text << "\0"
      @steep.targets.each do |target|
        # Steep looks up severity by diagnostic class. The same classes can
        # arrive in a different order in the next Ruby process.
        severities = target.code_diagnostics_config.sort_by { |klass, _| klass.to_s }
        digest << target.name.to_s << "\0" << severities.inspect << target.implicitly_returns_nil.inspect << "\0"
        signature_paths.each { digest << _1 << "\0" << File.binread(File.join(@root, _1)) << "\0" if target.possible_signature_file?(Pathname(_1)) }
        Declarations.library_files([target.new_env_loader]).each { |path, content| digest << path.to_s << "\0" << content << "\0" }
      end
      digest.hexdigest
    end

    # The folders of Steep and of every gem it depends on. The other gems of
    # the process say nothing to Steep, and which of them are loaded follows
    # from how the command was started.
    #: () -> Array[String]
    def steeps_gems
      found = {} #: Hash[String, String]
      queue = ["steep"]
      while (name = queue.shift)
        spec = Gem.loaded_specs[name]
        next if spec.nil? || found.key?(name)

        found[name] = spec.full_gem_path
        queue.concat(spec.runtime_dependencies.map(&:name))
      end
      found.values.sort
    end

    # OtherOverloads#block_taken? leaves empty lists to WrappedLists.
    # @rbs file: Hash[String, untyped]
    # @rbs call: untyped
    #: (Hash[String, untyped], untyped) -> bool
    def empty_list_receiver?(file, call)
      return false unless call && %i[send csend].include?(call.type)

      receiver = entry_of(file, call)&.[]("receiver_type")
      receiver == "[]" || receiver == "::Array[bot]"
    end

    # The lines of the file's diagnostics that may come only from the
    # overload the checker took for an untyped argument: a call with an
    # untyped argument is part of what it refused, or of a value of a local
    # in it. Steep then says whether they do, and is asked about no other,
    # so what this leaves out stays reported.
    # @rbs file: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[Integer]
    def lines_of_choice(file)
      return [] unless file["status"] == "typed"

      reported = file.fetch("diagnostics").select { SEVERITIES.value?(_1["severity"]) && OtherOverloads::IDS.include?(_1["code"]) }
      return [] if reported.empty?

      # Structurally equal scopes can have different source locations.
      @scope_writes = {}
      @scope_writes.compare_by_identity
      root, parents = tree(file.fetch("path"))
      blocks = nil #: Hash[[Integer, Integer], untyped]?
      reported.select do |one|
        node = if one["code"] == OtherOverloads::BODY
                 locations = (blocks ||= blocks_by_start(root, parents))
                 locations[[one.dig("start", "line"), one.dig("start", "column")]]
               else
                 node_of(one, root, parents)
               end
        # A method the receiver does not answer is refused for the receiver
        # alone: Steep looks at no argument of the call, and a call on self
        # has no receiver that a choice could have made.
        if one["code"] == NO_METHOD && node && %i[send csend].include?(node.type)
          # The receiver may be the parameter of a block, whose type the
          # call of the block gives.
          block = OtherOverloads.block_of(node.children[0], parents) if node.children[0]&.type == :lvar
          # A block parameter has no other local reading. If the block
          # itself has no other reading either, keep the refusal.
          next false if block && entry_of(file, node)&.[]("receiver_type") == "bot" && empty_list_receiver?(file, block.children[0])

          next true if made_by_choice?(file, node.children[0], parents, Set.new.compare_by_identity, result: true)
          next false unless block

          # With no arguments beside the block, only a different receiver
          # can give the block parameter a different type.
          call = block.children[0]
          if %i[send csend].include?(call.type) && call.children.size == 2
            next made_by_choice?(file, call.children[0], parents, Set.new.compare_by_identity, result: true)
          end
          next made_by_choice?(file, call, parents, Set.new.compare_by_identity)
        end

        if one["code"] == "Ruby::BlockTypeMismatch" && node&.type == :block_pass
          call = parents[node]
          next false if empty_list_receiver?(file, call)

          # For a lone &:name only another reading of the receiver can
          # make the block fit. The symbol cannot choose an overload.
          if node.children.first&.type == :sym && %i[send csend].include?(call&.type) && call.children.size == 3
            next made_by_choice?(file, call.children[0], parents, Set.new.compare_by_identity, result: true)
          end
        end

        next true if one["code"] == UNRESOLVED && node && several_values?(file, node)
        next true if one["code"] == OtherOverloads::UNEXPECTED && node && (parents[node]&.children || []).any? { _1.is_a?(::Parser::AST::Node) && _1.type == :splat }

        # A block body mismatch depends on the value returned by the body.
        if one["code"] == OtherOverloads::BODY
          next node && made_by_choice?(file, node.children[2], parents, Set.new.compare_by_identity, result: true)
        end

        # A value that does not fit sits in the call that takes it.
        node = parents[node] while node && !%i[send csend].include?(node.type) && ARGUMENT_PARTS.include?(parents[node]&.type)
        node = parents[node] if node && %i[send csend].include?(parents[node]&.type)
        node && node.children.any? { made_by_choice?(file, _1, parents, Set.new.compare_by_identity) }
      end.map { _1.dig("start", "line") }.uniq
    end

    # Steep reports a block body from its brace or do. Look up all such
    # diagnostics in one pass over this tree, keeping the first match.
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> Hash[[Integer, Integer], untyped]
    def blocks_by_start(root, parents)
      blocks = {} #: Hash[[Integer, Integer], untyped]
      if root && OtherOverloads::BLOCKS.include?(root.type) && direct_choice?(root.children[2], parents)
        at = root.location.begin
        blocks[[at.line, at.column]] = root
      end
      parents.each_key do |node|
        next unless OtherOverloads::BLOCKS.include?(node.type)

        at = node.location.begin
        blocks[[at.line, at.column]] ||= node
      end
      blocks
    end

    # At the root only follow a direct call such as Basket.cost(Basket.input).
    # A guard inside a receiver or an argument can rule out the alternative
    # overload, even if the last expression looks like an ordinary call.
    # @rbs body: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> bool
    def direct_choice?(body, parents)
      return false unless body&.type == :send && body.children.size == 3

      argument = body.children.last
      return false unless argument.type == :send && argument.children.size == 2

      parents.each_key.all? do |node|
        node.type == :send ? node.children.first&.type == :const : %i[const cbase args].include?(node.type)
      end
    end

    # The name of a type alias, which starts with a small letter.
    TYPE_ALIAS = /\A(?:::)?(?:[A-Z]\w*::)*[a-z_]\w*(?:\[|\z)/ #: Regexp

    # Whether an argument of the call may hold a value of more than one type,
    # as a `String | nil` does: some overload may take each of them. The
    # document does not say what a type alias stands for.
    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    #: (Hash[String, untyped], untyped) -> bool
    def several_values?(file, node)
      node = node.children[0] if OtherOverloads::BLOCKS.include?(node.type)
      %i[send csend].include?(node.type) && (entry_of(file, node)&.[]("arguments") || []).any? { |argument| (type = argument["type"]) && (Results.arms(type).size > 1 || TYPE_ALIAS.match?(type)) }
    end

    # @rbs entry: Hash[String, untyped]
    #: (Hash[String, untyped]) -> bool
    def fixed_return?(entry)
      names = entry["method_decls"] || []
      return false unless entry["kind"] == "typed" && names.size == 1

      overloads = declared_overloads.of(names.first)
      return false unless overloads && !overloads.empty?

      type = overloads.fetch(0).returns
      !type.start_with?(Overloads::GENERIC) && overloads.all? { _1.returns == type }
    end

    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs seen: Set[untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped], Set[untyped], ?result: bool) -> bool
    def made_by_choice?(file, node, parents, seen, result: false)
      return false unless node.is_a?(::Parser::AST::Node) && seen.add?(node)
      return false if LOCAL_SCOPES.include?(node.type)

      # An assignment expression gives the value just assigned, even if
      # the local itself has other writes. Follow only a direct call.
      if result && node.type == :lvasgn && %i[send csend].include?(node.children[1]&.type)
        return made_by_choice?(file, node.children[1], parents, seen, result: true)
      end

      # Parentheses and begin/end around one expression give its result.
      if result && %i[begin kwbegin].include?(node.type) && node.children.size == 1
        return made_by_choice?(file, node.children.first, parents, seen, result: true)
      end

      # In a longer group only the last statement supplies the result.
      # Search earlier statements in full, including writes to shared locals.
      if result && %i[begin kwbegin].include?(node.type)
        return node.children.each_with_index.any? do |child, index|
          direct = index == node.children.size - 1 && %i[send csend].include?(child&.type)
          made_by_choice?(file, child, parents, seen, result: direct)
        end
      end

      if %i[send csend].include?(node.type) && node.children.size > 2
        entry = entry_of(file, node) or return true
        types = [*entry["arguments"]&.map { _1["type"] }, *entry["keywords"]&.values]
        # The document gives an untyped argument no type in some places, and
        # does not say that a hash in braces holds an untyped value.
        if types.any? { _1.nil? || _1 == "untyped" } || node.children.drop(2).any? { _1.type == :hash }
          # For a refusal about the result, choosing another overload
          # cannot help if every declaration gives the same type. A choice
          # inside the receiver or arguments still counts below.
          return true unless result && fixed_return?(entry)
        end
      end
      if node.type == :lvar && (written = OtherOverloads.writes_of(node, parents, @scope_writes))
        writes, parameters = written
        # A local with one assignment carries the result of that expression.
        # Leave competing writes and parameter values to the second checker.
        single = result && writes.size == 1 && parameters.empty?
        return writes.any? { made_by_choice?(file, _1.children[1], parents, seen, result: single) }
      end

      # A branch or the right operand of && or || can supply the result.
      # Keep the full search in the condition and through shared locals.
      if result && %i[if and or].include?(node.type)
        return node.children.each_with_index.any? do |child, index|
          direct = index > 0 && %i[send csend].include?(child&.type)
          made_by_choice?(file, child, parents, seen, result: direct)
        end
      end

      # Only the last child of a when (its body) or case (its else)
      # supplies a result directly. Search every test in full.
      if result && %i[case when].include?(node.type)
        return node.children.each_with_index.any? do |child, index|
          arm = node.type == :case && child&.type == :when
          direct = index == node.children.size - 1 && %i[send csend].include?(child&.type)
          made_by_choice?(file, child, parents, seen, result: arm || direct)
        end
      end

      node.children.any? { made_by_choice?(file, _1, parents, seen) }
    end

    # @rbs file: Hash[String, untyped]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Array[Diagnostic]
    def untyped_calls(file, root, parents)
      sends = [root, *parents.keys].compact.select { %i[send csend].include?(_1.type) }.group_by { [range_of(_1), _1.children[1].to_s] }
      found = (file["calls"] || []).select { _1["kind"] == "untyped" }.map do |entry|
        # Steep builds the writer of `x.y op= v` or `x[k] op= v` around the
        # read it rewrites, and places it at that read's selector.
        name = entry["built"] ? entry["method_name"].to_s.delete_suffix("=") : entry["method_name"]
        node = if !entry["built"] then sends[[range_in(entry), name]]&.first
               elsif name != entry["method_name"]
                 # `x.y ||= v` spans the whole assignment; `x.y += v` only the read.
                 range = range_in(entry)
                 sends.find { |(at, called), _| called == name && at[0, 2] == range[0, 2] }&.last&.first
               end #: untyped
        at = node && (node.location.respond_to?(:selector) && node.location.selector || node.location.expression)
        line, column = at ? [at.line, at.column] : [entry.dig("start", "line"), entry.dig("start", "column")]
        Diagnostic.new(path: file.fetch("path"), line: line, column: column, severity: "warning", id: UNTYPED_CALL,
                       message: "Steep cannot check the call to `#{entry["method_name"]}`: its receiver is untyped",
                       model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
      end
      found.sort_by { [_1.line, _1.column] }
    end

    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Query?
    def query_of(file, node, parents)
      entry = entry_of(file, node) or return nil

      receiver = receiver_in(entry)
      subject = node.children[0]
      selector = node.location.selector || node.location.expression
      Query.new(
        path: file.fetch("path"), line: selector.line, column: selector.column, method: node.children[1].to_s,
        receiver: receiver, text: subject ? one_line(subject) : "self",
        origin: receiver == "untyped" ? origin_at(file, entry, subject, parents) : nil
      )
    end

    # Where an untyped receiver's type is lost, as Project#origin_of finds
    # it: the document lists the receivers of a chain with their types, and
    # the last untyped one is where the chain starts.
    # @rbs file: Hash[String, untyped]
    # @rbs entry: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Origin
    def origin_at(file, entry, node, parents)
      return Origin.new(kind: "self", name: "self", owner: nil, declared: nil, calls: []) unless node

      untyped = (entry["receiver_chain"] || []).take_while { _1["type"] == "untyped" }
      (untyped.size - 1).times { node = receiver_node(node) || break }
      context = untyped.last&.fetch("context", nil)
      case node.type
      when :ivar
        declared = context && !untyped.last["in_type_env"] ? [] : nil #: Array[String]?
        Origin.new(kind: "instance_variable", name: node.children[0].to_s, owner: context && context["self_type"], declared: declared,
                   calls: instance_variable_calls(node, parents))
      when :lvar then block_origin_at(file, node, parents) || local_origin_at(node, parents, context)
      when :send, :csend, :block, :numblock
        call = %i[block numblock].include?(node.type) ? node.children[0] : node
        found = entry_of(file, call)
        names = found && found["kind"] == "typed" ? found["method_decls"].to_a.uniq : [] #: Array[String]
        Origin.new(kind: "call", name: call.children[1].to_s, owner: names.size == 1 ? names.first : nil, declared: nil, calls: [])
      when :const then Origin.new(kind: "constant", name: one_line(node), owner: nil, declared: nil, calls: [])
      when :self then Origin.new(kind: "self", name: "self", owner: nil, declared: nil, calls: [])
      else Origin.new(kind: "expression", name: one_line(node), owner: nil, declared: nil, calls: [])
      end
    end

    # A parameter of a block, as Project#block_origin says, from the
    # document's entry of the call the block is passed to.
    # @rbs file: Hash[String, untyped]
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Hash[String, untyped], untyped, Hash[untyped, untyped]) -> Origin?
    def block_origin_at(file, node, parents)
      block = binding_block(node, parents) or return
      call = block.children[0]
      return unless %i[send csend].include?(call.type)

      found = entry_of(file, call)
      calls = local_calls(node, parents)
      name = node.children[0].to_s
      if call.children[0] && found && found["kind"] != "typed" && found["receiver_type"] == "untyped"
        return Origin.new(kind: "untyped_receiver_block_parameter", name: name, owner: call.children[1].to_s, declared: nil, calls: calls)
      end

      names = found && found["kind"] == "typed" ? found["method_decls"].to_a.uniq : [] #: Array[String]
      return unless names.size == 1

      Origin.new(kind: "block_parameter", name: name, owner: names.first, declared: nil, calls: calls)
    end

    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs context: Hash[String, untyped]?
    #: (untyped, Hash[untyped, untyped], Hash[String, untyped]?) -> Origin
    def local_origin_at(node, parents, context)

      name = node.children[0].to_s
      calls = local_calls(node, parents)
      return Origin.new(kind: "local_variable", name: name, owner: nil, declared: nil, calls: calls) unless parameter?(node, parents)

      signature = context && context["method_signature"]
      declared =
        if signature.nil? then nil
        elsif signature["files"] then signature["files"]
        elsif !signature["method_type"] then []
        end #: Array[String]?
      Origin.new(kind: "parameter", name: name, owner: signature && context && method_of(context["self_type"], context["method_name"]),
                 declared: declared, calls: calls)
    end

    # The method a context is in, spelled as Steep spells it, from the text
    # of the type of self there.
    # @rbs self_type: String
    # @rbs name: String
    #: (String, String) -> String?
    def method_of(self_type, name)
      case self_type
      when /\Asingleton\((::[\w:]+)\)\z/ then "#{$1}.#{name}"
      when /\A(::[\w:]+)(\[.*\])?\z/ then "#{$1}##{name}"
      end
    end
  end
end
