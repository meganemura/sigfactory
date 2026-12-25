# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "facts"
require_relative "doubts/captured_self"
require_relative "parameters"
require_relative "redefined"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The type of each member of a class that `Data.define(:count, :latest)`
  # makes, from what the calls that make its objects pass: `new`, `[]`, and
  # `with`.
  #
  # Ruby hands the values of `new` and `[]` to initialize by keyword, places
  # too, and an object is frozen from then on: no writer, no
  # instance_variable_set, and no second initialize changes a member. So a
  # member holds what one of those three calls gave, and the class stands for
  # `def initialize(count:, latest:) = (@count, @latest = count, latest)` with
  # an attr_reader for each. Parameters decides the types of that initialize
  # as it does for any class, and Workspace holds each as one write of the
  # variable, so what may build an object behind `new` (Assigned) and what may
  # answer in place of the reader (Results) count as they do for a class
  # written out.
  #
  # An initialize of the class's own may change a value on the way. Only one
  # that is a bare `super` is known to hand on what it took, with its defaults.
  #
  # It is pure: the texts, the calls the checker found, and the names of the
  # texts in, the decisions out. It knows Prism and nothing of the checker,
  # files, or Rails. A Struct has a writer for each member, so it is not here.
  module DataMembers
    # A def of initialize in the body of a class, and the place where the
    # class is made with its members.
    Made = Data.define(
      :owner, #: String
      :members, #: Array[String]
      :path, #: String
      :line, #: Integer
      :offset #: Integer
    )

    # The classes that the texts make, and each initialize they give one.
    Found = Data.define(
      :made, #: Hash[String, Array[Made]]
      :initializers, #: Hash[String, Array[Prism::DefNode]]
      # The places, by path and line, of a call with a key that is no symbol.
      # Data takes `new("count" => 1)`, and the checkers read no such key.
      :spelled #: Set[[String, Integer]]
    )

    # The variable that stands for a member. Ruby gives a Data none, so no
    # text can name it.
    # @rbs member: String
    #: (String) -> String
    def self.variable(member) = "@_member_#{member}"

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Found
    def self.of(texts)
      made = {} #: Hash[String, Array[Made]]
      initializers = {} #: Hash[String, Array[Prism::DefNode]]
      return Found.new(made:, initializers:, spelled: Set.new) if texts.each_value.none? { _1.include?("Data.define") }

      texts.sort.each do |path, text|
        next unless text.match?(/\bData\b/) || text.match?(/\bdef initialize\b/)

        walk(Trees.of(text).value, [], path, made, initializers)
      end
      Found.new(made:, initializers: initializers.slice(*made.keys), spelled: made.empty? ? Set.new : spelled(texts))
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs path: String
    # @rbs made: Hash[String, Array[Made]]
    # @rbs initializers: Hash[String, Array[Prism::DefNode]]
    #: (Prism::Node, Array[String], String, Hash[String, Array[Made]], Hash[String, Array[Prism::DefNode]]) -> void
    def self.walk(node, nesting, path, made, initializers)
      inside = nesting
      case node
      when Prism::ModuleNode then inside = named(nesting, node.constant_path)
      when Prism::ClassNode
        inside = named(nesting, node.constant_path)
        add(made, inside, node.superclass, path, node)
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
        inside = [*nesting, node.name.to_s]
        inside = nesting unless add(made, inside, node.value, path, node)
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
        inside = named(nesting, node.target)
        inside = nesting unless add(made, inside, node.value, path, node)
      when Prism::DefNode
        (initializers["::#{nesting.join("::")}"] ||= []) << node if node.name == :initialize && node.receiver.nil?
        return
      end
      node.compact_child_nodes.each { walk(_1, inside, path, made, initializers) }
    end
    private_class_method :walk

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[[String, Integer]]
    def self.spelled(texts)
      found = Set.new #: Set[[String, Integer]]
      texts.each do |path, text|
        next unless text.include?("=>") || text.match?(/["']\s*:/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && %i[new [] with].include?(node.name)

          keywords = (node.arguments&.arguments || []).grep(Prism::KeywordHashNode).flat_map(&:elements)
          found << [path, node.location.start_line] if keywords.grep(Prism::AssocNode).any? { !_1.key.is_a?(Prism::SymbolNode) }
        end
      end
      found
    end
    private_class_method :spelled

    # The nesting with the constant that the body opens.
    # @rbs nesting: Array[String]
    # @rbs constant: Prism::Node
    #: (Array[String], Prism::Node) -> Array[String]
    def self.named(nesting, constant)
      written = constant.slice
      written.start_with?("::") ? [written.delete_prefix("::")] : [*nesting, written]
    end
    private_class_method :named

    # @rbs made: Hash[String, Array[Made]]
    # @rbs names: Array[String]
    # @rbs value: Prism::Node?
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (Hash[String, Array[Made]], Array[String], Prism::Node?, String, Prism::Node) -> bool
    def self.add(made, names, value, path, node)
      members = members_of(value) or return false
      owner = "::#{names.join("::")}"
      (made[owner] ||= []) << Made.new(owner:, members:, path:, line: node.location.start_line, offset: node.location.start_offset)
      true
    end
    private_class_method :add

    # The members that a call of Data.define names, all as symbols; none
    # where the node is another one.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.members_of(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :define && node.receiver&.slice&.delete_prefix("::") == "Data"

      members = node.arguments&.arguments || [] #: Array[Prism::Node]
      members.map { _1.is_a?(Prism::SymbolNode) ? _1.unescaped : (return) }
    end
    private_class_method :members_of

    # The texts with a class that stands for each Data class, for Assigned:
    # one with the initialize that writes every member and a reader for each.
    # The call that makes the class is taken out of the text, since it stands
    # for a class of unknown code there, and its block becomes the body of a
    # class. Every line stays where it was.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.standing(texts)
      made = of(texts).made
      return texts if made.empty?

      stands = made.to_h do |owner, places|
        members = places.fetch(0).members.select { plain?(_1) }
        writes = members.map { "#{variable(_1)} = given_#{_1}" }
        readers = members.map { "def #{_1} = #{variable(_1)}\n" }.join
        ["(Data) #{owner}", "class #{owner.delete_prefix("::")}\ndef initialize(#{members.map { "given_#{_1}:" }.join(", ")})\n#{writes.join("\n")}\nend\n#{readers}end\n"]
      end #: Hash[String, String]
      paths = made.each_value.flat_map { |places| places.map(&:path) }.uniq
      texts.merge(paths.to_h { [_1, opened_out(texts.fetch(_1))] }, stands)
    end

    # @rbs text: String
    #: (String) -> String
    def self.opened_out(text)
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      edits = [] #: Array[[Integer, Integer, String]]
      nodes.each do |node|
        next if node.is_a?(Prism::DefNode)

        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode
          above = node.superclass
          next unless members_of(above) && above.is_a?(Prism::CallNode) && above.block.nil?

          edits << [node.inheritance_operator_loc&.start_offset || above.location.start_offset, above.location.end_offset, ""]
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
          made = node.value
          next unless members_of(made) && made.is_a?(Prism::CallNode)

          from = node.location.start_offset
          block = made.block
          next edits << [from, node.location.end_offset, "nil"] unless block.is_a?(Prism::BlockNode)

          name = node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) ? node.name.to_s : node.target.slice
          edits << [from, block.opening_loc.end_offset, "class #{name};"] << [block.closing_loc.start_offset, block.closing_loc.end_offset, "end"]
        end
      end
      bytes = text.b
      edits.sort.reverse_each { |from, to, put| bytes[from...to] = put.b + ("\n" * bytes[from...to].to_s.count("\n")) }
      bytes.force_encoding(text.encoding)
    end
    private_class_method :opened_out

    # Whether a variable can have the name of the member.
    # @rbs member: String
    #: (String) -> bool
    def self.plain?(member) = member.match?(/\A[a-z_]\w*\z/)

    # Why the texts do not settle what `new` hands on to the members, nil
    # where they do.
    # @rbs found: Found
    # @rbs owner: String
    # @rbs members: Array[String]
    # @rbs own: bool -- whether the class has an initialize of its own
    #: (Found, String, Array[String], own: bool) -> String?
    def self.unsettled(found, owner, members, own:)
      places = found.made.fetch(owner, [])
      return "no text shows the Data.define that makes it" if places.empty?
      return "#{places.fetch(1).path}:#{places.fetch(1).line} makes it again" if places.size > 1
      return "the text at #{places.fetch(0).path}:#{places.fetch(0).line} gives it other members" unless places.fetch(0).members == members
      return unless own || found.initializers.key?(owner)
      return if passing(found, owner, members)

      "its own initialize may hand on other values than it takes"
    end

    # The parameters of an initialize that takes each member by keyword and
    # does nothing but call super with what it took.
    # @rbs found: Found
    # @rbs owner: String
    # @rbs members: Array[String]
    #: (Found, String, Array[String]) -> Prism::DefNode?
    def self.passing(found, owner, members)
      nodes = found.initializers.fetch(owner, [])
      node = nodes.first
      return unless node && nodes.size == 1

      body = node.body
      only = body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? body.body.first : nil
      return unless only.is_a?(Prism::ForwardingSuperNode) && only.block.nil?

      list = node.parameters or return
      return unless list.requireds.empty? && list.optionals.empty? && list.posts.empty? && list.rest.nil? && list.keyword_rest.nil? && list.block.nil?

      # A default can write another parameter: `count:, latest: (count = nil)`.
      nodes = list.keywords.grep(Prism::OptionalKeywordParameterNode).map(&:value) #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return if nodes.any? { [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].include?(_1.class) }

      node if list.keywords.map { _1.name.to_s }.sort == members.sort
    end

    # The initialize that a Data class stands for, and the reason that nothing
    # says what it is given, nil where the calls do.
    # @rbs found: Found
    # @rbs method: Parameters::Method -- the class with a required keyword for each member
    # @rbs own: bool
    #: (Found, Parameters::Method, own: bool) -> Parameters::Method
    def self.settled(found, method, own:)
      members = method.parameters.map { _1.name.to_s }
      why = method.open || unsettled(found, method.owner, members, own:)
      return method.with(open: "#{why}, so sigfactory leaves its members untyped") if why

      node = passing(found, method.owner, members) or return method
      kinds = (node.parameters&.keywords || []).to_h { [_1.name.to_s, _1.is_a?(Prism::OptionalKeywordParameterNode) ? "key" : "keyreq"] }
      method.with(parameters: method.parameters.map { _1.with(kind: kinds.fetch(_1.name.to_s)) })
    end

    # The members, by owner and name, that another definition of the texts may
    # answer, with the reason: Ruby keeps the last one.
    # @rbs found: Found
    # @rbs methods: Array[Parameters::Method]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Found, Array[Parameters::Method], Array[Redefined::Definition]) -> Hash[[String, String], String]
    def self.replaced(found, methods, definitions)
      methods.reject(&:open).flat_map do |method|
        place = found.made.fetch(method.owner).fetch(0)
        mine = Redefined::Definition.new(path: place.path, offset: place.offset, line: place.line, owners: [method.owner.delete_prefix("::")], singleton: false, names: nil, label: "define", settled: true, def: false)
        method.parameters.filter_map do |member|
          name = member.name.to_s
          other = definitions.find { |each| Redefined.same?(mine.with(names: [name]), each) } or next
          [[method.owner, name], "#{other.label} at #{other.path}:#{other.line} may replace it"] #: [[String, String], String]
        end
      end.to_h
    end

    # The types of the literal defaults of each such initialize.
    # @rbs found: Found
    # @rbs methods: Array[Parameters::Method]
    #: (Found, Array[Parameters::Method]) -> Hash[[String, String, String], String]
    def self.defaults(found, methods)
      methods.reject(&:open).flat_map do |method|
        node = passing(found, method.owner, method.parameters.map { _1.name.to_s }) or next []
        Parameters.optional(node).filter_map { |name, value| (type = Parameters.literal(value)) && [[method.owner, "initialize", name.to_s], type] }
      end.to_h
    end

    # How many characters behind a `with` the text is asked for a member.
    REACH = 400 #: Integer

    # What a file that no check reads may do to the members of a class: the
    # calls of `new` there are Elsewhere's to find, and `[]` and `with` are
    # no names it asks about.
    # @rbs method: Parameters::Method
    # @rbs unread: Hash[String, String]
    #: (Parameters::Method, Hash[String, String]) -> String?
    def self.elsewhere(method, unread)
      names = method.callers.map { Regexp.escape(_1.split("::").last.to_s) }
      # `Stats[1, 2]`, and the class handed on as a value.
      handed = /\b(?:#{names.join("|")})\b(?!\s*(?:::|&?\.\s*(?!\[)))/
      copied = /(?:[.:"']\s*with\b|\bwith\s*\()/
      members = /\b(?:#{method.parameters.map { Regexp.escape(_1.name.to_s) }.join("|")})["']?\s*(?::|=>)|\*\*/
      path, = unread.find do |_, text|
        text = text.scrub
        text.match?(handed) || text.split(copied).drop(1).any? { _1[0, REACH].to_s.match?(members) }
      end
      path && "the check does not read #{path}, which may make or copy an object of it, so sigfactory leaves its members untyped"
    end

    # The calls that make an object of the class, each as a call of `new`
    # that passes the members by keyword. A call that is not known to be of
    # another class stays, since it may be of this one.
    # @rbs method: Parameters::Method
    # @rbs calls: Array[Parameters::Call]
    #: (Parameters::Method, Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.making(method, calls)
      members = method.parameters.map { _1.name.to_s }
      brackets = method.callers.to_h { ["#{_1}.[]", "#{method.owner}.new"] }
      calls.filter_map do |call|
        if call.name == "[]"
          next if another?(call, method, singleton: true)

          reached = call.reached.filter_map { brackets[_1] }.uniq
          next if call.kind == "typed" && reached.empty? && call.reached.none? { undeclared?(_1) }

          call = call.with(name: "new", reached:, kind: reached.empty? ? "untyped" : "typed")
        elsif call.name != "new"
          next call
        end
        by_keyword(call, members)
      end
    end

    # Whether the call names no method that a class declares, as one on an
    # interface or on a value of no known type.
    # @rbs reached: String
    #: (String) -> bool
    def self.undeclared?(reached) = reached[/\A(.+?)[#.][^#.]*\z/, 1].to_s.split("::").last.to_s.start_with?("_")
    private_class_method :undeclared?

    # `Stats.new(1, nil)` as `Stats.new(count: 1, latest: nil)`, which Ruby
    # makes of it. With places and keywords both, it raises.
    # @rbs call: Parameters::Call
    # @rbs members: Array[String]
    #: (Parameters::Call, Array[String]) -> Parameters::Call
    def self.by_keyword(call, members)
      return call if call.spread || !call.keywords.empty? || call.arguments.empty? || call.arguments.size > members.size

      given = Parameters.fresh(call).arguments
      call.with(arguments: [], keywords: members.first(given.size).zip(given).to_h { |member, pair| [member, pair.to_a.last.to_s] })
    end

    # Whether the receiver is known to be neither an object of the class nor,
    # for a call on the class itself, the class.
    # @rbs call: Parameters::Call
    # @rbs method: Parameters::Method
    # @rbs singleton: bool
    #: (Parameters::Call, Parameters::Method, singleton: bool) -> bool
    def self.another?(call, method, singleton:)
      type = call.receiver_type.to_s
      return false if type.empty?

      own = method.callers.to_set
      above = (method.above + ["::Data"]).to_set
      Results.arms(type).all? do |arm|
        next true if arm == "nil"

        if (klass = arm[/\Asingleton\((::[A-Z]\w*(?:::[A-Z]\w*)*)\)\z/, 1])
          next !singleton || !(own.include?(klass) || above.include?(klass))
        end
        name = arm[/\A(::[A-Z]\w*(?:::[A-Z]\w*)*)(?:\[.*\])?\z/m, 1]
        next arm.match?(/\A[\[{:"\d-]|\A(?:bool|true|false)\z/) && !arm.start_with?("::") unless name

        singleton ? !(Parameters::ANY + %w[::Class ::Module]).include?(name) : !(own.include?(name) || above.include?(name) || Parameters::ANY.include?(name))
      end
    end

    # The decision for each member of the classes.
    # @rbs methods: Array[Parameters::Method]
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs elsewhere: Elsewhere?
    # @rbs unchecked: Hash[String, String]
    # @rbs unread: Hash[String, String]
    # @rbs defaults: Hash[[String, String, String], String]
    # @rbs found: Found
    # @rbs replaced: Hash[[String, String], String]
    #: (Array[Parameters::Method], Array[Parameters::Call], Array[Parameters::Name], elsewhere: Elsewhere?, unchecked: Hash[String, String], unread: Hash[String, String], defaults: Hash[[String, String, String], String], found: Found, replaced: Hash[[String, String], String]) -> Array[Parameters::Decision]
    def self.decide(methods, calls, names, elsewhere:, unchecked:, unread:, defaults:, found:, replaced:)
      return [] if methods.empty?

      making = calls.select { %w[new [] with].include?(_1.name) }.map { found.spelled.include?([_1.path, _1.line]) ? _1.with(spread: _1.spread || "a key that is no symbol") : _1 }
      copies, asked = making.partition { _1.name == "with" }
      asked |= Parameters.by_value(calls)
      sends = Parameters.by_value(calls)
      all = Parameters::Names.new(names)
      methods.flat_map do |method|
        if method.open.nil? && (why = elsewhere(method, unread) || by_name(method, sends, all))
          method = method.with(open: why)
        end
        made = Parameters.decide([method], making(method, asked), names, elsewhere:, unchecked:, defaults:)
        method.open ? made : copied(method, made, copies)
      end.map { |row| (why = replaced[[row.owner, row.parameter]]) ? row.with(type: nil, reason: why) : row }
    end

    # Why `[]` or `with` may run on the class or its object where no call says
    # so. What may call any method by a name it computes keeps `new` open too,
    # so Parameters says it.
    # @rbs method: Parameters::Method
    # @rbs sends: Array[Parameters::Call]
    # @rbs names: Parameters::Names
    #: (Parameters::Method, Array[Parameters::Call], Parameters::Names) -> String?
    def self.by_name(method, sends, names)
      left = "so sigfactory leaves its members untyped"
      rest = [Facts::Parameter.new(kind: "keyrest", name: "values")]
      copy = method.with(name: "with", parameters: rest)
      why = Parameters.public_opening(copy, {}, sends, names)
      return why if why && !why.start_with?(Parameters::UNREACHED)

      name = names.spelled(%w[symbol], ["[]"]).first
      return ":[] at #{name.path}:#{name.line} names a call that may make an object of it, #{left}" if name

      # The string is a value of many a text, as in `JSON.parse(text || "[]")`,
      # and names a method only where a call takes it as one. A name that
      # reaches the call by a variable is one that the call computes.
      places = sends.to_set { [_1.path, _1.line] }
      name = names.spelled(%w[string], ["[]"]).find { places.include?([_1.path, _1.line]) }
      "\"[]\" at #{name.path}:#{name.line} names a call that may make an object of it, #{left}" if name
    end
    private_class_method :by_name

    # The decisions with what `with` puts in place of a member.
    # @rbs method: Parameters::Method
    # @rbs made: Array[Parameters::Decision]
    # @rbs copies: Array[Parameters::Call]
    #: (Parameters::Method, Array[Parameters::Decision], Array[Parameters::Call]) -> Array[Parameters::Decision]
    def self.copied(method, made, copies)
      members = made.map(&:parameter)
      mine = copies.select do |call|
        next false if another?(call, method, singleton: false)
        next false if call.kind == "typed" && !call.reached.empty? && call.reached.none? { _1 == "::Data#with" || undeclared?(_1) }

        call.spread ? true : call.arguments.empty? && !call.keywords.empty? && (call.keywords.keys - members).empty?
      end
      return made if mine.empty?

      made.map do |row|
        mine.sort_by { [_1.path, _1.line] }.reduce(row) { |held, call| held.type ? joined(held, call, method) : held }
      end
    end
    private_class_method :copied

    # @rbs row: Parameters::Decision
    # @rbs call: Parameters::Call
    # @rbs method: Parameters::Method
    #: (Parameters::Decision, Parameters::Call, Parameters::Method) -> Parameters::Decision
    def self.joined(row, call, method)
      left = "so sigfactory leaves it untyped"
      place = "#{call.path}:#{call.line}"
      return row.with(type: nil, reason: "the with at #{place} passes #{call.spread}, which may hold any member, #{left}") if call.spread

      type = call.keywords[row.parameter] or return row
      if (refusal = Results.unwritten(type))
        return row.with(type: nil, reason: "the value that the with at #{place} gives is #{refusal}, #{left}")
      end
      return row.with(type: nil, reason: "the value that the with at #{place} gives is `#{type}`, which speaks of the caller's own object, #{left}") if CapturedSelf.said?(type)

      held = Results.arms(row.type.to_s)
      strange = Results.arms(type) - held
      sure = call.kind == "typed" && Results.arms(call.receiver_type.to_s).any? { method.callers.include?(_1) }
      return row.with(type: nil, reason: "the with at #{place} gives #{strange.first} and may copy an object of it, #{left}") unless sure || strange.empty?

      type, why = Results.typed(Results.union(Parameters.absorbed([row.type.to_s, type])), "its type", ", #{left}")
      row.with(type:, reason: why)
    end
    private_class_method :joined

    # The decisions as writes of the variables that stand for the members, for
    # the steps that hold a variable's type. The elements of a list or a hash
    # say nothing: only the object is frozen, and any code that reads the
    # member can change what is in it.
    # @rbs decisions: Array[Parameters::Decision]
    # @rbs found: Found
    #: (Array[Parameters::Decision], Found) -> Array[Results::Assignment]
    def self.writes(decisions, found)
      decisions.filter_map do |row|
        type = row.type or next
        place = found.made.fetch(row.owner).fetch(0)
        Results::Assignment.new(path: place.path, line: place.line, owner: row.owner, name: variable(row.parameter), type: opened(type), input: nil, within: "initialize", singleton: false, built: false)
      end
    end

    # The type with nothing said of the elements of a collection.
    # @rbs type: String
    #: (String) -> String
    def self.opened(type)
      arms = Results.arms(type).map do |arm|
        case arm
        when /\A(::(?:Array|Set))\[/, /\A\[/ then "#{Regexp.last_match(1) || "::Array"}[untyped]"
        when /\A::Hash\[/, /\A\{/ then "::Hash[untyped, untyped]"
        else arm
        end
      end
      Results.union(arms.uniq)
    end

    # The rows of the variables with the reason of each member that has no
    # type, and one for each member that no write gave a row.
    # @rbs variables: Array[Results::Variable]
    # @rbs decisions: Array[Parameters::Decision]
    #: (Array[Results::Variable], Array[Parameters::Decision]) -> Array[Results::Variable]
    def self.explained(variables, decisions)
      why = decisions.reject(&:type).to_h { [[_1.owner, variable(_1.parameter)], _1.reason] } #: Hash[[String, String], String?]
      variables.reject { why.key?([_1.owner, _1.name]) } + why.map { |(owner, name), reason| Results::Variable.new(owner:, name:, type: nil, reason:) }
    end
  end
end
