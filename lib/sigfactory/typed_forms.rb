# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"
require_relative "type_comments"

module Sigfactory
  # The places of a change that have no type because of a form of code that
  # has another form sigfactory does type: which line, and what to write
  # there. It is pure: the places with the reasons sigfactory gave, the texts
  # of the changed files, and the lines the change adds in, the findings out.
  # It knows Prism and nothing of git, files, the checker, or Rails.
  #
  # It is a list of forms, and a place whose cause is none of them is no
  # finding: a check that fails for what nobody can fix in the app, such as
  # a gem with no types, teaches people and agents to turn it off. A form is
  # listed only where test/typed_forms_test.rb runs both sides of it and the
  # other form has the type, and only where the other form is no worse Ruby.
  # So `Order.group(:status).count` and a Struct are not here: sigfactory has
  # to learn them. No type is ever written from this file.
  module TypedForms
    # A place that has no type, or a type with `untyped` in it. Its name is
    # the method's, `self.` in front for one of the class, the variable's, or
    # `method(parameter)`; before is the type it had, where it had a whole one.
    Place = Data.define(
      :kind, #: Symbol
      :owner, #: String
      :name, #: String
      :type, #: String?
      :reason, #: String?
      :before, #: String?
      :fresh #: bool
    )

    class Place
      # @rbs kind: Symbol
      # @rbs owner: String
      # @rbs name: String
      # @rbs type: String?
      # @rbs reason: String?
      # @rbs before: String?
      # @rbs fresh: bool
      #: (kind: Symbol, owner: String, name: String, type: String?, reason: String?, ?before: String?, ?fresh: bool) -> void
      def initialize(kind:, owner:, name:, type:, reason:, before: nil, fresh: true) = super

      #: () -> String
      def to_s
        shown = owner.delete_prefix("::")
        return "#{shown} #{name}" if kind == :variable

        name.start_with?("self.") ? "#{shown}.#{name.delete_prefix("self.")}" : "#{shown}##{name}"
      end
    end

    # A line of the change to write another way: what is wrong there, what to
    # write, the places it keeps without a type, and the ones that had a type.
    Finding = Data.define(
      :path, #: String
      :line, #: Integer
      :form, #: Symbol
      :what, #: String
      :write, #: String
      :places, #: Array[String]
      :lost, #: Array[String]
      :fails #: bool
    )

    # What a form says of a node.
    Match = Data.define(
      :form, #: Symbol
      :node, #: Prism::Node
      :what, #: String
      :write #: String
    )

    # The forms, by the name a finding gives them.
    FORMS = %i[outside options spread collected duration computed forwarded shared_name uncalled commented].freeze #: Array[Symbol]

    # The forms that are not asked of a gem: the ones whose other form has a
    # type only where the project holds every caller, and the comments, which
    # the rounds do not read there (Asserted).
    CALLERS = %i[options spread forwarded shared_name uncalled commented].freeze #: Array[Symbol]

    # The forms that a finding only tells of. To hand on what a caller gave with
    # `**` or `...` is good Ruby. A name is the author's to choose,
    # and what sigfactory cannot tell of a shared one today it may tell
    # tomorrow, so no change fails for it.
    ADVICE = %i[forwarded shared_name].freeze #: Array[Symbol]

    # The readers of data that comes from outside, by the constant they are
    # called on, and the ones Rails gives a controller.
    PARSERS = { "JSON" => %i[parse parse! load load_file], "YAML" => %i[load load_file safe_load safe_load_file] }.freeze #: Hash[String, Array[Symbol]]
    REQUEST = %i[params session].freeze #: Array[Symbol]

    # The reads of one key.
    KEYED = %i[[] fetch delete].freeze #: Array[Symbol]

    # The calls that take a value out of data.
    READS = %i[[] fetch dig delete expect require permit].freeze #: Array[Symbol]

    # The calls that take the name of a method.
    SENDS = %i[send __send__ public_send].freeze #: Array[Symbol]

    # Names that something calls by a protocol, so another name would break
    # the code. A name with no letter in front is an operator, and one too.
    PROTOCOL = %w[
      each to_s to_str to_a to_ary to_h to_hash to_proc to_i to_sym inspect hash eql? equal? coerce method_missing respond_to? respond_to_missing? initialize
      inherited included extended prepended method_added const_missing initialize_copy initialize_dup initialize_clone marshal_dump marshal_load
      init_with encode_with as_json to_json to_param to_partial_path cast serialize deserialize type changed? changed_in_place? perform validate validate_each
      change up down matches? exception message full_message write puts load dump key? deconstruct deconstruct_keys
    ].to_set.freeze #: Set[String]

    # What the reasons of Parameters and Signatures say where a call that is
    # not the app's may be meant for the method.
    ELSEWHERE = /\A(?:Ruby itself may call a method named |\S+ \S+:\d+ may call )/ #: Regexp

    # What a reason says where a line may name any method or any variable.
    BY_NAME = /a name the text does not give|the string run as code at|may define any|may write any/ #: Regexp

    NAMED = /because the (result|receiver)(?: of)? `(.+?)` on line (\d+) is untyped \(the def at ([^():]+):(\d+)\)/ #: Regexp
    DEF_AT = /\(the def at ([^():]+):(\d+)\)/ #: Regexp
    WRITTEN = /\Athe value written at ([^\s:]+):(\d+) is untyped/ #: Regexp
    PASSED = /\Athe value passed at ([^\s:]+):(\d+) is untyped/ #: Regexp
    SPREAD = /\Athe call at ([^\s:]+):(\d+) passes (?:a keyword splat|forwarded arguments)/ #: Regexp
    ON_LINE = /, on line (\d+)/ #: Regexp
    AT = /\bat ([^\s:()]+\.rb):(\d+)/ #: Regexp

    # The findings, and the places of the change that no listed form
    # explains, with the ones that lost a type so.
    # @rbs places: Array[Place]
    # @rbs texts: Hash[String, String]
    # @rbs added: Hash[String, Set[Integer]]
    # @rbs forms: Array[Symbol]
    #: (Array[Place], Hash[String, String], Hash[String, Set[Integer]], ?forms: Array[Symbol]) -> [Array[Finding], Array[Place]]
    def self.findings(places, texts, added, forms: FORMS)
      files = texts.map { |path, text| Reading.new(path, Trees.of(text).value, added.fetch(path, Set.new), TypeComments.of(text).to_h { [_1.line, _1.type] }) }
      rest = [] #: Array[Place]
      found = {} #: Hash[[String, Integer, Symbol], [Match, Array[Place]]]
      places.each do |place|
        asked = Asked.new(place, files, added, forms)
        path, match = asked.match
        unless path && match
          rest << place if place.before || asked.of_change?
          next
        end

        (found[[path, match.node.location.start_line, match.form]] ||= [match, []]).last << place
      end
      rows = found.map do |(path, line, form), (match, held)|
        lost, new = held.partition(&:before)
        Finding.new(path:, line:, form:, what: match.what, write: match.write, places: new.map(&:to_s), lost: lost.map(&:to_s), fails: !ADVICE.include?(form))
      end
      [rows.sort_by { [_1.path, _1.line] }, rest]
    end

    # What the checker says of a comment whose type and the value's have
    # nothing in common.
    CONTRADICTED = /inferred type \(`(.+?)`\) and asserted type \(`(.+?)`\)/m #: Regexp

    # A finding for each comment of the change that says another class than
    # the code gives. The checker takes the comment's word, and says so in a
    # hint that no check prints, so a wrong one would go on into the types.
    # @rbs refusals: Array[[String, Integer, String]] -- path, line, and message of each such hint
    # @rbs added: Hash[String, Set[Integer]]
    #: (Array[[String, Integer, String]], Hash[String, Set[Integer]]) -> Array[Finding]
    def self.contradicted(refusals, added)
      refusals.filter_map do |path, line, message|
        next unless added.fetch(path, nil)&.include?(line) && (types = CONTRADICTED.match(message))

        given, said = types.captures.map { _1.to_s.gsub(/(?<![\w])::(?=[A-Z])/, "") }
        Finding.new(path:, line:, form: :commented, what: "the comment says `#{said}`, and the code gives `#{given}`",
                    write: "drop the comment, or convert the value where another class is meant", places: [], lost: [], fails: true)
      end
    end

    # A def of a changed file.
    Def = Data.define(
      :owner, #: String
      :name, #: String
      :node, #: Prism::DefNode
      :inside, #: Array[Prism::Node]
      :superclass #: String?
    )

    class Def
      #: () -> Array[Prism::CallNode]
      def calls = inside.filter_map { _1 if _1.is_a?(Prism::CallNode) }
    end

    # One changed file: its nodes, its defs by the class around them, and
    # which of its lines the change adds.
    class Reading
      attr_reader :path #: String
      attr_reader :defs #: Array[Def]
      attr_reader :nodes #: Array[Prism::Node]

      # @rbs @added: Set[Integer]
      # @rbs @commented: Hash[Integer, String]

      # @rbs path: String
      # @rbs tree: Prism::Node
      # @rbs added: Set[Integer]
      # @rbs commented: Hash[Integer, String]
      #: (String, Prism::Node, Set[Integer], Hash[Integer, String]) -> void
      def initialize(path, tree, added, commented)
        @path = path
        @added = added
        @commented = commented
        @defs = []
        @nodes = Reading.below(tree)
        walk(tree, "", false, nil)
      end

      # @rbs line: Integer
      #: (Integer) -> bool
      def new?(line) = @added.include?(line)

      # The type that a comment on the line says of its value.
      # @rbs line: Integer
      #: (Integer) -> String?
      def said(line) = @commented[line]

      # Every node of a tree, the outer ones first.
      # @rbs tree: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def self.below(tree)
        nodes = [tree] #: Array[Prism::Node]
        nodes.each { |node| nodes.concat(node.compact_child_nodes) }
      end

      private

      # @rbs node: Prism::Node
      # @rbs owner: String
      # @rbs singleton: bool
      # @rbs superclass: String?
      #: (Prism::Node, String, bool, String?) -> void
      def walk(node, owner, singleton, superclass)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          named = node.constant_path.slice
          owner = named.start_with?("::") ? named : "#{owner}::#{named}"
          singleton = false
          superclass = node.is_a?(Prism::ClassNode) ? node.superclass&.slice : nil
        when Prism::SingletonClassNode then singleton = true
        when Prism::DefNode
          own = singleton || node.receiver.is_a?(Prism::SelfNode)
          @defs << Def.new(owner: owner, name: "#{"self." if own}#{node.name}", node: node, inside: Reading.below(node), superclass: superclass)
        end
        node.compact_child_nodes.each { walk(_1, owner, singleton, superclass) }
      end
    end

    # One place, asked for the form that keeps it without a type.
    class Asked
      # @rbs @place: Place
      # @rbs @files: Array[Reading]
      # @rbs @added: Hash[String, Set[Integer]]
      # @rbs @forms: Array[Symbol]

      # @rbs place: Place
      # @rbs files: Array[Reading]
      # @rbs added: Hash[String, Set[Integer]]
      # @rbs forms: Array[Symbol]
      #: (Place, Array[Reading], Hash[String, Set[Integer]], Array[Symbol]) -> void
      def initialize(place, files, added, forms)
        @place = place
        @files = files
        @added = added
        @forms = forms
      end

      # The first form that says why, on a line the change adds, with the
      # file it stands in.
      #: () -> [String, Match]?
      def match
        reason = @place.reason.to_s
        named(reason) || own_def(reason) || spread(reason) || followed(reason) || duration(reason) || collected || options_taken
      end

      # Whether the change wrote the place, or the line its reason names.
      #: () -> bool
      def of_change?
        file, found = own
        return true if file && found && file.new?(found.node.location.start_line)

        @place.reason.to_s.scan(AT).any? { |path, line| new_line?(path.to_s, line.to_i) }
      end

      private

      # A line that may name anything: it holds types far from it, so it is
      # asked first, for the places that had one too.
      # @rbs reason: String
      #: (String) -> [String, Match]?
      def named(reason)
        return unless BY_NAME.match?(reason) && (at = AT.match(reason))

        file = file(at[1].to_s) or return
        on(file, at[2].to_i).each { |node| computed(node)&.then { return kept(file, _1) } }
        nil
      end

      # What the def of a parameter says by itself: its name, and that no
      # call reaches it.
      # @rbs reason: String
      #: (String) -> [String, Match]?
      def own_def(reason)
        return unless @place.kind == :parameter && @place.fresh

        file, found = own
        return unless file && found

        name = found.name.delete_prefix("self.")
        if reason.start_with?("no call the checker read reaches it")
          return kept(file, Match.new(form: :uncalled, node: found.node, what: "no code calls `#{name}`, so nothing says what its parameters are",
                                      write: "call it from the code that needs it, or test it with a call; delete it if nothing does"))
        end
        # A class of a library may call the name on its own objects, and the
        # def is there to answer it.
        return unless found.superclass.nil? || found.superclass.to_s.start_with?("Application")
        return if PROTOCOL.include?(name) || !name.match?(/\A[a-z]/) || name.end_with?("=") || found.node.parameters&.slice.to_s.match?(/\Aenv\b/)

        # A line that the change did not write called something else before the
        # method was there. A call it did write is the method's own caller, and
        # nothing is wrong with the name.
        passed = PASSED.match(reason)
        who = if ELSEWHERE.match?(reason) then reason[/\A.*?(?= may call)/].to_s.sub(/\ARuby itself\z/, "Ruby")
              elsif passed && !new_line?(passed[1].to_s, passed[2].to_i) then "#{passed[1]}:#{passed[2]}"
              end
        return unless who

        kept(file, Match.new(form: :shared_name, node: found.node, what: "#{who} calls a method named `#{name}` too, and nothing says that it is not this one",
                             write: "give the method a name that nothing else has, one that says what it does here, or take the value in `initialize` and let `#{name}` take nothing"))
      end

      # A call that hands on keywords it does not name, so nothing says which
      # value a parameter gets.
      # @rbs reason: String
      #: (String) -> [String, Match]?
      def spread(reason)
        at = SPREAD.match(reason) or return
        file = file(at[1].to_s) or return
        on(file, at[2].to_i).each do |node|
          next unless node.is_a?(Prism::CallNode)

          hash = node.arguments&.arguments&.last
          given = (hash.is_a?(Prism::KeywordHashNode) ? hash.elements : [hash]).find { _1.is_a?(Prism::AssocSplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } or next
          handed = given.value if given.is_a?(Prism::AssocSplatNode)
          rest = around(file, at[2].to_i)&.node&.parameters&.keyword_rest
          if handed.nil? || (handed.is_a?(Prism::LocalVariableReadNode) && rest.is_a?(Prism::KeywordRestParameterNode) && rest.name == handed.name)
            return kept(file, Match.new(form: :forwarded, node: node, what: "`#{given.slice}` hands on what the caller gives, and no line names it",
                                        write: "take each keyword by its name in the def around, and pass it on by its name"))
          end
          return kept(file, Match.new(form: :spread, node: node, what: "`#{shown(given)}` hands on keywords that the call does not name",
                                      write: "name each keyword in the call, with its value there, as `limit: 5`, and drop the hash"))
        end
        nil
      end

      # The value the reason names, followed to where it comes from.
      # @rbs reason: String
      #: (String) -> [String, Match]?
      def followed(reason)
        file, around, nodes = values(reason)
        return unless file

        nodes.each do |value|
          Origins.new(around, file.nodes).each(value) do |node|
            next unless file.new?(node.location.start_line)

            found = outside(node, whole(node, file), file) unless value.equal?(node) && blocked?(node, file)
            (found || option(node, around) || computed(node))&.then { return kept(file, _1) }
          end
        end
        nil
      end

      # The nodes a reason speaks of, with their file and the def around.
      # @rbs reason: String
      #: (String) -> [Reading?, Def?, Array[Prism::Node]]
      def values(reason)
        nothing = [nil, nil, []] #: [Reading?, Def?, Array[Prism::Node]]
        if (at = NAMED.match(reason))
          file = file(at[4].to_s) or return nothing
          around = file.defs.find { _1.node.location.start_line == at[5].to_i } or return nothing
          calls = around.calls.select { |call| lines(call).cover?(at[3].to_i) }
          return [file, around, calls.select { _1.name.to_s == at[2] }] if at[1] == "result"

          return [file, around, calls.select { _1.receiver&.slice == at[2] }]
        elsif (at = DEF_AT.match(reason))
          file = file(at[1].to_s) or return nothing
          around = file.defs.find { _1.node.location.start_line == at[2].to_i } or return nothing
          return [file, around, [around.node.body].compact]
        elsif (at = WRITTEN.match(reason))
          file = file(at[1].to_s) or return nothing
          around = around(file, at[2].to_i)
          writes = on(file, at[2].to_i).select { |node| node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode) }
          return [file, around, writes.map { (_ = _1).value }]
        elsif (at = PASSED.match(reason))
          file = file(at[1].to_s) or return nothing
          name = @place.name.delete_prefix("self.")[/\A[^(]+/]
          name = "new" if name == "initialize"
          calls = on(file, at[2].to_i).filter_map { _1 if _1.is_a?(Prism::CallNode) }.select { _1.name.to_s == name }
          return [file, around(file, at[2].to_i), calls.flat_map { given(_1) }]
        end
        nothing
      end

      # What a call passes for the parameter of the place: the keyword of its
      # name, or, where the call names none so, all it passes by position,
      # since the def may stand in a file that did not change.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> Array[Prism::Node]
      def given(call)
        parameter = @place.name[/\((\w+)\)\z/, 1]
        plain = [] #: Array[Prism::Node]
        (call.arguments&.arguments || []).each do |node|
          next plain << node unless node.is_a?(Prism::KeywordHashNode)

          node.elements.each do |pair|
            return [pair.value] if pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == parameter
          end
        end
        plain
      end

      # The read of a value that starts at the node: `params[:order][:note]`
      # for its `params`.
      # @rbs node: Prism::Node
      # @rbs file: Reading
      #: (Prism::Node, Reading) -> Prism::Node
      def whole(node, file)
        outer = file.nodes.find { |call| call.is_a?(Prism::CallNode) && call.receiver.equal?(node) && READS.include?(call.name) }
        outer ? whole(outer, file) : node
      end

      # Whether a block stands between the node and the value that has no
      # type, as in `JSON.parse(text).map { |row| String(row["name"]) }`,
      # where converting in the block gives the list no type.
      # @rbs node: Prism::Node
      # @rbs file: Reading
      #: (Prism::Node, Reading) -> bool
      def blocked?(node, file)
        outer = file.nodes.find { |call| call.is_a?(Prism::CallNode) && call.receiver.equal?(node) }
        return false unless outer.is_a?(Prism::CallNode)

        outer.block.is_a?(Prism::BlockNode) || blocked?(outer, file)
      end

      # Data from outside: only the code that reads it knows what it is. The
      # value is the whole read, as `params[:q]` is of `params`. A comment
      # comes first, since it changes nothing of what the code does; a gem's
      # comments are not read, so there the value is converted.
      # @rbs node: Prism::Node
      # @rbs value: Prism::Node
      # @rbs file: Reading
      #: (Prism::Node, Prism::Node, Reading) -> Match?
      def outside(node, value, file)
        return unless node.is_a?(Prism::CallNode)

        receiver = node.receiver
        known = receiver ? (receiver.is_a?(Prism::ConstantReadNode) && PARSERS.fetch(receiver.name.to_s, []).include?(node.name)) : (REQUEST.include?(node.name) && node.arguments.nil?)
        return unless known
        # Permitted parameters are an object to hand to a model, and no value.
        return if value.is_a?(Prism::CallNode) && (value.name == :permit || (%i[expect require].include?(value.name) && value.arguments&.arguments&.first.is_a?(Prism::KeywordHashNode)))

        read = value.is_a?(Prism::CallNode) && !value.equal?(node) && value.slice.size <= 60 && value.location.start_line == value.location.end_line
        shown = shown(read ? value : node)
        comments = @forms.include?(:commented)
        said = file.said(value.location.end_line) if comments
        return unspoken(node, said, shown) if said

        empty = "`String(nil)` is `\"\"`, so ask `.presence` or `.empty?` where it may be missing"
        write = if read
                  # A request may send `q[]=1`, and no String method answers on
                  # that list, behind `&.` either; `to_s` answers on each value.
                  asked = receiver.nil? && node.name == :params && value.is_a?(Prism::CallNode) && value.receiver.equal?(node) && value.name == :[]
                  text = asked ? "`#{shown}.to_s`, since a request can send a list or a hash there, and `#{shown}&.strip` raises for one" : "`String(#{shown})`"
                  convert = "#{text}, or `Integer(String(...))` or `Float(String(...))` for a number; #{empty.sub("String(nil)", asked ? "nil.to_s" : "String(nil)")}"
                  if !comments || asked
                    # What a commit holds is read as true, and a comment on a
                    # request says more than anyone can hold it to.
                    "convert it where you read it, to the class you expect: #{convert}#{"; where the code has to stay as it is, a comment gives it a type that nothing holds it to, `#{taken(value)} = #{shown} #: String?`" if comments}"
                  else
                    "say what it is in a comment where you read it, `#{taken(value)} = #{shown} #: String?`; nothing holds the value to that while the code runs, so where it has to be right, or is a number, convert it: #{convert}"
                  end
                else
                  convert = "`String(data[\"name\"])` or `Integer(String(data[\"size\"]))`, and return, keep, and pass on the converted values, not the data; #{empty}"
                  comments ? "say what it holds in a comment where you read it, `data = #{shown} #: { \"name\" => String?, \"size\" => Integer? }`; nothing holds the data to that while the code runs, so convert each value that has to be right: #{convert}" : "convert each value where you read it, to the class you expect, as #{convert}"
                end
        Match.new(form: :outside, node: node, what: "`#{shown}` is data from outside, and no code says what class it has", write: write)
      end

      # Data whose line has a comment. The comment gives the value its type,
      # so the cause is further on, but where it says `untyped` itself.
      # @rbs node: Prism::Node
      # @rbs said: String
      # @rbs shown: String
      #: (Prism::Node, String, String) -> Match?
      def unspoken(node, said, shown)
        return unless said.match?(/\buntyped\b/)

        Match.new(form: :outside, node: node, what: "the comment on `#{shown}` says `untyped` itself",
                  write: "name what the code reads from it, with its class, as `#: { \"name\" => String?, \"size\" => Integer? }`")
      end

      # A name for the local that takes a value: that of the key it is read by.
      # @rbs value: Prism::Node
      #: (Prism::Node) -> String
      def taken(value)
        key = value.is_a?(Prism::CallNode) ? value.arguments&.arguments&.last : nil
        name = key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) ? key.unescaped : ""
        name.match?(/\A[a-z]\w*\z/) && Trees.parse("#{name} = 1").success? ? name : "value"
      end

      # An option read out of a hash that takes any key.
      # @rbs node: Prism::Node
      # @rbs around: Def?
      #: (Prism::Node, Def?) -> Match?
      def option(node, around)
        return unless around && node.is_a?(Prism::CallNode) && KEYED.include?(node.name)

        hash = node.receiver
        return unless hash.is_a?(Prism::LocalVariableReadNode) && node.arguments&.arguments&.first.is_a?(Prism::SymbolNode)

        options(around, hash.name, node)
      end

      # A parameter that is such a hash, read by its keys on a new line.
      #: () -> [String, Match]?
      def options_taken
        return unless @place.kind == :parameter

        file, found = own
        name = @place.name[/\((\w+)\)\z/, 1] or return
        return unless file && found

        read = found.calls.find do |call|
          hash = call.receiver
          KEYED.include?(call.name) && hash.is_a?(Prism::LocalVariableReadNode) && hash.name.to_s == name && call.arguments&.arguments&.first.is_a?(Prism::SymbolNode)
        end
        options(found, name.to_sym, read)&.then { kept(file, _1) } if read
      end

      # @rbs around: Def
      # @rbs name: Symbol
      # @rbs read: Prism::Node
      #: (Def, Symbol, Prism::Node) -> Match?
      def options(around, name, read)
        parameters = around.node.parameters or return
        rest = parameters.keyword_rest
        taken = (rest.is_a?(Prism::KeywordRestParameterNode) && rest.name == name) ||
                parameters.optionals.any? { |node| node.is_a?(Prism::OptionalParameterNode) && node.name == name && node.value.is_a?(Prism::HashNode) } ||
                parameters.requireds.any? { |node| node.is_a?(Prism::RequiredParameterNode) && node.name == name }
        return unless taken

        keys = around.calls.filter_map do |call|
          hash = call.receiver
          first = call.arguments&.arguments&.first
          first.unescaped if KEYED.include?(call.name) && hash.is_a?(Prism::LocalVariableReadNode) && hash.name == name && first.is_a?(Prism::SymbolNode)
        end.uniq
        own = parameters.requireds + parameters.optionals + parameters.keywords
        others = own.reject { (_1.is_a?(Prism::RequiredParameterNode) || _1.is_a?(Prism::OptionalParameterNode)) && _1.name == name }.map(&:slice)
        head = "def #{"self." if around.name.start_with?("self.")}#{around.node.name}(#{(others + keys.map { "#{_1}:" }).join(", ")})"
        Match.new(form: :options, node: read, what: "`#{shown(read)}` reads a hash that takes any key with any value",
                  write: "take each option as a keyword of its own, `#{head}`, with a default such as `#{keys.first}: nil` where a caller may leave it out; keep `**#{name}` only for what you hand on")
      end

      # A length of time behind a number.
      # @rbs reason: String
      #: (String) -> [String, Match]?
      def duration(reason)
        return unless reason.start_with?("it hands an ActiveSupport::Duration to ") && (line = ON_LINE.match(reason))

        file, found = own
        return unless file && found

        sum = found.calls.find { |call| call.name == :* && lines(call).cover?(line[1].to_i) && call.receiver && call.arguments } or return
        first = sum.arguments&.arguments&.first or return
        kept(file, Match.new(form: :duration, node: sum, what: "`#{shown(sum)}` starts with a number, and Ruby's signatures say that a number gives a number there",
                             write: "put the length of time first: `#{first.slice} #{sum.name} #{sum.receiver&.slice}`"))
      end

      # A list or a hash that starts empty and is filled in a block.
      #: () -> [String, Match]?
      def collected
        return unless @place.type.to_s.match?(/::(?:Array|Hash)\[/) && @place.kind == :result

        file, found = own
        return unless file && found

        body = found.node.body
        last = body.is_a?(Prism::StatementsNode) ? body.body.last : nil
        return unless last.is_a?(Prism::LocalVariableReadNode)

        writes = found.inside.filter_map { _1 if _1.is_a?(Prism::LocalVariableWriteNode) }.select { _1.name == last.name }
        value = writes.first&.value
        return unless writes.size == 1 && value

        fills = found.calls.select { |call| (on = call.receiver).is_a?(Prism::LocalVariableReadNode) && on.name == last.name }
        loops = found.calls.select { |call| call.name == :each && call.block.is_a?(Prism::BlockNode) }
        fill = fills.first
        return unless fill && fills.size == 1 && loops.size == 1 && Reading.below(loops.fetch(0)).any? { _1.equal?(fill) }

        list = loops.fetch(0).receiver&.slice
        if value.is_a?(Prism::ArrayNode) && value.elements.empty? && %i[<< push].include?(fill.name)
          write = "build the list in one expression: `#{list}.map { ... }`, with `.select { ... }` or `.reject { ... }` in front where only some count"
        elsif value.is_a?(Prism::HashNode) && value.elements.empty? && fill.name == :[]=
          write = "build the hash in one expression: `#{list}.to_h { |item| [key, value] }`"
        else
          return
        end
        kept(file, Match.new(form: :collected, node: fill, what: "`#{last.name}` starts empty and `#{shown(fill)}` fills it later, so nothing says what it holds", write: write))
      end

      # A call that takes a name, or code, that the text does not write out.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Match?
      def computed(node)
        what = "`#{shown(node)}` may name any method or variable of the project, so sigfactory cannot trust what the others hold"
        case node
        when Prism::BlockArgumentNode
          given = node.expression
          return if given.nil? || given.is_a?(Prism::SymbolNode)

          Match.new(form: :computed, node: node, what: what, write: "write the call out in a block, `{ |item| item.title }`; where there are several names, choose with a `case`, write each call out, and raise in its `else`")
        when Prism::CallNode
          first = node.arguments&.arguments&.first
          literal = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          write = if SENDS.include?(node.name) && first && !literal
                    what = "`#{shown(node)}` calls a method whose name the text does not give"
                    "call the method by its name, `item.title`; where there are several, choose with a `case`, write each call out, and raise in its `else`"
                  elsif node.name == :instance_variable_set && !literal then "write each variable out, `@title = title`"
                  elsif %i[class_eval module_eval instance_eval eval].include?(node.name) && first then "write the code out where it runs, each method with `def`"
                  elsif node.receiver&.slice.to_s.match?(/\A(?:::)?Marshal\z/) && node.name == :load
                    what = "`#{shown(node)}` can build an object of any class, with anything in its variables"
                    "keep the data as JSON, and convert each value where you read it: `String(...)`, `Integer(String(...))`"
                  end
          write && Match.new(form: :computed, node: node, what: what, write: write)
        end
      end

      # @rbs file: Reading
      # @rbs match: Match
      #: (Reading, Match) -> [String, Match]?
      def kept(file, match) = @forms.include?(match.form) && file.new?(match.node.location.start_line) ? [file.path, match] : nil

      # The def of the place, where a changed file holds it.
      #: () -> [Reading?, Def?]
      def own
        name = @place.name[/\A[^(]+/]
        @files.each { |file| file.defs.each { |found| return [file, found] if found.owner == @place.owner && found.name == name } }
        [nil, nil]
      end

      # @rbs path: String
      #: (String) -> Reading?
      def file(path) = @files.find { _1.path == path }

      # @rbs path: String
      # @rbs line: Integer
      #: (String, Integer) -> bool
      def new_line?(path, line) = @added.fetch(path, nil)&.include?(line) || false

      # @rbs file: Reading
      # @rbs line: Integer
      #: (Reading, Integer) -> Array[Prism::Node]
      def on(file, line) = file.nodes.select { _1.location.start_line == line || (_1.is_a?(Prism::CallNode) && _1.message_loc&.start_line == line) }

      # @rbs file: Reading
      # @rbs line: Integer
      #: (Reading, Integer) -> Def?
      def around(file, line) = file.defs.reverse.find { lines(_1.node).cover?(line) }

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Range[Integer]
      def lines(node) = node.location.start_line..node.location.end_line

      # @rbs node: Prism::Node
      #: (Prism::Node) -> String
      def shown(node)
        text = node.slice.gsub(/\s+/, " ")
        text.size > 60 ? "#{text[0, 57]}..." : text
      end
    end

    # The nodes a value comes from: down its receivers, through the branches
    # of a condition, and through the locals of the def, whose writes and
    # whose block give them. What a call is handed is not where its value
    # comes from: `Book.search(params[:q])` is a matter of search.
    class Origins
      # @rbs @around: Def?
      # @rbs @nodes: Array[Prism::Node]
      # @rbs @seen: Set[Prism::Node]

      # @rbs around: Def?
      # @rbs nodes: Array[Prism::Node]
      #: (Def?, Array[Prism::Node]) -> void
      def initialize(around, nodes)
        @around = around
        @nodes = around ? around.inside : nodes
        @seen = Set.new.compare_by_identity
      end

      # @rbs node: Prism::Node?
      # @rbs &block: (Prism::Node) -> void
      #: (Prism::Node?) { (Prism::Node) -> void } -> void
      def each(node, &block)
        return if node.nil? || !@seen.add?(node)

        yield node
        from(node).each { each(_1, &block) }
      end

      private

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node?]
      def from(node)
        case node
        when Prism::CallNode
          # What a block makes of data has no type however the block converts
          # it, so to name the data there would send the author in a circle.
          return [] if node.block.is_a?(Prism::BlockNode)

          [node.receiver || (node.arguments&.arguments&.first if %i[Array Integer Float].include?(node.name))]
        when Prism::ParenthesesNode then [node.body]
        when Prism::StatementsNode then [node.body.last]
        when Prism::BeginNode then [node.statements]
        when Prism::AndNode, Prism::OrNode then [node.left, node.right]
        when Prism::IfNode then [node.statements, node.subsequent]
        when Prism::UnlessNode then [node.statements, node.else_clause]
        when Prism::ElseNode then [node.statements]
        when Prism::LocalVariableReadNode then written(node.name)
        else []
        end
      end

      # @rbs name: Symbol
      #: (Symbol) -> Array[Prism::Node?]
      def written(name)
        values = @nodes.filter_map do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode then node.value if node.name == name
          when Prism::CallNode
            block = node.block
            node.receiver if block.is_a?(Prism::BlockNode) && block.locals.include?(name) && block.parameters&.slice.to_s.match?(/\b#{name}\b/)
          end
        end
        values #: Array[Prism::Node?]
      end
    end
  end
end
