# frozen_string_literal: true

# Says what each untyped slot of one recorded run waits for: every
# obligation at once, not the first one that the rules met. A slot is a
# method result, an instance variable, or a parameter. The rules stop at
# their first reason, so a slot's reason does not say what is left once
# that one is gone; this file asks the later questions too.
#
#   bundle exec ruby graph.rb <record.rec> <checker.json> <graph.json>
#
# Run it from the app's root, in its bundle. The record is record.rb's,
# and checker.json is `scarp check --format=json --calls --results
# --with-fixes` on the signatures the same run wrote.
#
# A need is the key of another slot ("m:", "v:", "p:") or a gap, which no
# slot of the app can close:
#
#   contract:   a library method whose declared result is untyped
#   block:      a library method whose block parameter is untyped
#   generated:  a declaration sigfactory wrote with no slot of its own
#   element:    a container whose elements the checker holds untyped
#   after:      a call whose receiver is untyped now, so that nobody knows
#               its result; a prediction takes it as granted (upper bound)
#               or as refused (lower bound)
#   hold:       a type the checker gave and a rule of the rounds withheld
#   guard:      a rule that refuses the slot whatever its values are
#   public:     a parameter of a public method, which no rule types
#   error:      a call the checker refused
#   constant:   a constant of the app, which sigfactory writes untyped
#   scope:      a def in a folder that the Steepfile does not check
#   core:       a form of code that the rounds or this trace do not follow
#
# Boundary: it changes no decision, and it follows text, not flow: a local
# waits for every write of its name in its def. A graph is an estimate of
# what is needed, never a proof that a type is sound.
require "sigfactory"
require "sigfactory/scarp_project"
require "json"
require "prism"
require "set"
require_relative "closure"

module OpportunityGraph
  PARAMETERS = Sigfactory::Parameters
  RESULTS = Sigfactory::Results

  # The words of a reason with what names one place or one app taken out.
  def self.cause(reason)
    reason.to_s.sub(/, so sigfactory leaves.*/m, "").gsub(/`[^`]*`/, "`...`").gsub(/"[^"]*"/, '"..."').gsub(/\S+\.(rb|erb|rake|ru)(:\d+)?/, "FILE")
          .gsub(/(::)?[A-Z]\w*(::\w+)*[#.]\w+[?!]?/, "METHOD").gsub(/::[A-Z]\w*(::\w+)*/, "CLASS").gsub(/(?<!\w):\w+[?!]?/, ":NAME").gsub(/@\w+/, "@IVAR").gsub(/\d+/, "N")
  end

  def self.untyped?(type) = type.nil? || RESULTS.arms(type).include?("untyped")

  # One file's syntax and what the checker said of its calls.
  class Page
    attr_reader :path, :root, :defs

    def initialize(path, text, calls)
      @path = path
      @root = Prism.parse(text).value
      @exact = {}
      @near = Hash.new { |all, key| all[key] = [] }
      calls.each do |call|
        start = call["start"].values_at("line", "column")
        @exact[[*start, *call["end"].values_at("line", "column"), call["method_name"]]] = call
        @near[[*start, call["method_name"]]] << call
      end
      @defs = []
      @parents = {}.compare_by_identity
      walk(@root, nil, nil, false)
    end

    def parent(node) = @parents[node]

    def entry(node)
      from = node.location
      last = node.block.is_a?(Prism::BlockNode) ? node.closing_loc || node.arguments&.location || node.message_loc || from : from
      start = [from.start_line, from.start_character_column]
      name = node.name.to_s
      @exact[[*start, last.end_line, last.end_character_column, name]] || @near.fetch([*start, name], []).then { _1.one? ? _1.first : nil }
    end

    def find(line, &) = within(@root).find { _1.location.start_line == line && yield(_1) }
    def all(line, &) = within(@root).select { _1.location.start_line == line && yield(_1) }

    # The nodes below one, itself first, not entering a def.
    def within(node, into_defs: true)
      return enum_for(:within, node, into_defs:) unless block_given?

      queue = [node]
      while (each = queue.shift)
        yield each
        queue.unshift(*each.compact_child_nodes.reject { !into_defs && _1.is_a?(Prism::DefNode) })
      end
    end

    def def_of(node)
      node = parent(node) while node && !node.is_a?(Prism::DefNode)
      @defs.find { _1[:node].equal?(node) } if node
    end

    private

    def walk(node, owner, _outer, singleton)
      node.compact_child_nodes.each do |child|
        @parents[child] = node
        case child
        when Prism::ClassNode, Prism::ModuleNode
          named = child.constant_path.slice
          walk(child, named.start_with?("::") ? named : "#{owner}::#{named}", nil, false)
        when Prism::SingletonClassNode then walk(child, owner, nil, true)
        when Prism::DefNode
          @defs << { node: child, owner:, name: child.name.to_s, singleton: singleton || child.receiver.is_a?(Prism::SelfNode), path: @path }
          walk(child, owner, nil, singleton)
        else walk(child, owner, nil, singleton)
        end
      end
    end
  end

  # Where a declaration's result comes from: its block, the receiver's
  # own type arguments, or nowhere, when it says untyped itself.
  class Declared
    def initialize(folders)
      @methods = Hash.new { |all, key| all[key] = [] }
      folders.each do |folder|
        Dir.glob("**/*.rbs", base: folder).each do |path|
          _, _, declarations = RBS::Parser.parse_signature(File.read(File.join(folder, path), encoding: "UTF-8"))
          read(declarations, "")
        rescue RBS::ParsingError
          next
        end
      end
    end

    # :block, :element, :untyped, or nil where no file declares it.
    def result(name)
      types = @methods.fetch(name, nil) or return nil
      types.each do |type|
        result = type.type.return_type.to_s
        block = type.block&.type&.return_type&.to_s
        return :block if block && type.type_param_names.any? { |each| result.match?(/\b#{each}\b/) && block.match?(/\b#{each}\b/) }
      end
      types.any? { untyped?(_1.type.return_type) } ? :untyped : :element
    end

    private

    def untyped?(type)
      case type
      when RBS::Types::Bases::Any then true
      when RBS::Types::Union then type.types.any? { untyped?(_1) }
      when RBS::Types::Optional then untyped?(type.type)
      else false
      end
    end

    def read(declarations, outer)
      declarations.each do |each|
        next unless each.respond_to?(:members)

        named = each.name.to_s
        name = named.start_with?("::") ? named : "#{outer}::#{named}"
        each.members.each do |member|
          case member
          when RBS::AST::Members::MethodDefinition
            types = member.overloads.map(&:method_type)
            @methods["#{name}##{member.name}"].concat(types) unless member.kind == :singleton
            @methods["#{name}.#{member.name}"].concat(types) unless member.kind == :instance
          when RBS::AST::Members::Alias
            mark = member.kind == :singleton ? "." : "#"
            @methods["#{name}#{mark}#{member.new_name}"].concat(@methods["#{name}#{mark}#{member.old_name}"])
          end
        end
        read(each.members, name)
      end
    end
  end

  # What an expression whose type is unknown waits for.
  class Trace
    def initialize(pages, slots, variables, parameters, methods, related, declared)
      @declared = declared
      @pages = pages
      @slots = slots
      @variables = variables
      @parameters = parameters
      @methods = methods
      @related = related
    end

    # Bounds on the walk: a local read inside its own write.
    def of(page, node, seen = Set.new.compare_by_identity)
      return Set.new if node.nil? || seen.include?(node)

      seen = seen.dup.add(node)
      more = ->(*nodes) { nodes.compact.map { of(page, _1, seen) }.reduce(Set.new, :|) }
      case node
      when Prism::ParenthesesNode, Prism::ElseNode, Prism::EnsureNode then more.(node.is_a?(Prism::ParenthesesNode) ? node.body : node.statements)
      when Prism::StatementsNode then more.(node.body.last)
      when Prism::BeginNode
        rescues = []
        clause = node.rescue_clause
        while clause
          rescues << clause.statements
          clause = clause.subsequent
        end
        more.(node.else_clause || node.statements, *rescues)
      when Prism::IfNode then more.(node.statements, node.subsequent)
      when Prism::UnlessNode then more.(node.statements, node.else_clause)
      when Prism::CaseNode then more.(*node.conditions.map(&:statements), node.else_clause)
      when Prism::CaseMatchNode then more.(*node.conditions.map(&:statements), node.else_clause)
      when Prism::AndNode, Prism::OrNode then more.(node.left, node.right)
      when Prism::RescueModifierNode then more.(node.expression, node.rescue_expression)
      when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode
        given = node.arguments&.arguments || []
        given.one? ? more.(given.first) : Set.new
      when Prism::SplatNode then more.(node.expression)
      when Prism::LocalVariableWriteNode then more.(node.value)
      when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode then local(page, node, seen) | more.(node.value)
      when Prism::InstanceVariableWriteNode then more.(node.value)
      when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then variable(page, node) | more.(node.value)
      when Prism::LocalVariableReadNode then local(page, node, seen)
      when Prism::InstanceVariableReadNode then variable(page, node)
      when Prism::ItLocalVariableReadNode then block_value(page, enclosing_block(page, node), seen)
      when Prism::CallNode then call(page, node, seen)
      when Prism::YieldNode then Set["core:the value a yield gives"]
      when Prism::SuperNode, Prism::ForwardingSuperNode then Set["core:the value super gives"]
      when Prism::GlobalVariableReadNode, Prism::ClassVariableReadNode then Set["core:a global or a class variable"]
      when Prism::MultiWriteNode then Set["core:a multiple assignment"]
      # The checker leaves an untyped element out of a literal's type, so
      # the rounds hold a literal until each of its parts has a type.
      when Prism::ArrayNode then more.(*node.elements)
      when Prism::HashNode, Prism::KeywordHashNode then more.(*node.elements)
      when Prism::AssocNode, Prism::AssocSplatNode then more.(node.value)
      when Prism::ImplicitNode then more.(node.value)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then Set["constant:#{node.slice}"]
      when Prism::IndexOrWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallOperatorWriteNode then Set["core:an operator write on a call"] | more.(node.receiver)
      else Set.new
      end
    end

    private

    def slot(key) = @slots[key] ? Set.new : Set[key]

    def variable(page, node)
      name = node.name.to_s
      inside = page.def_of(node) or return Set["core:an instance variable read outside a def"]
      owner = inside[:owner].to_s
      found = [owner, *@related.fetch(owner, [])].find { @variables.key?([_1, name]) }
      found ||= @variables.keys.select { _2 == name }.then { _1.one? ? _1.first.first : nil }
      return Set["guard:no write of the instance variable is read"] unless found

      slot("v:#{found} #{name}")
    end

    def enclosing_block(page, node)
      node = page.parent(node) until node.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
      node
    end

    def local(page, node, seen)
      name = node.name
      scope = page.parent(node)
      loop do
        case scope
        when nil, Prism::ProgramNode, Prism::ClassNode, Prism::ModuleNode then break
        when Prism::BlockNode, Prism::LambdaNode
          given = scope.parameters
          return block_value(page, scope, seen) if scope.locals.include?(name) && given && binds?(given, name)
        when Prism::DefNode
          return parameter(page, scope, name) | writes(page, scope, name, seen) if scope.parameters && binds?(scope.parameters, name)

          break
        end
        scope = page.parent(scope)
      end
      writes(page, scope || page.parent(node), name, seen)
    end

    def binds?(parameters, name)
      parameters.breadth_first_search { _1.respond_to?(:name) && _1.name == name }
    end

    def writes(page, scope, name, seen)
      found = Set.new
      page.within(scope, into_defs: scope.is_a?(Prism::DefNode)) do |each|
        case each
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          found |= of(page, each.value, seen) if each.name == name
        when Prism::LocalVariableTargetNode
          next unless each.name == name

          up = page.parent(each)
          found |= case up
                   when Prism::MultiWriteNode then given(page, up, each, seen)
                   when Prism::RescueNode then Set.new
                   else Set["core:a pattern or a nested target"]
                   end
        end
      end
      found
    end

    # The value one target of `a, b = x, y` takes, or what the checker has
    # to say of the elements when the right side is one value.
    def given(page, write, target, seen)
      place = write.lefts.index { _1.equal?(target) }
      right = write.value
      return of(page, right.elements[place], seen) if place && right.is_a?(Prism::ArrayNode) && right.elements.none?(Prism::SplatNode)

      of(page, right, seen) | Set["core:a multiple assignment"]
    end
    public :given

    def parameter(page, definition, name)
      inside = page.def_of(definition)
      method = "#{"self." if inside[:singleton]}#{inside[:name]}"
      key = [inside[:owner].to_s, method, name.to_s]
      return slot("p:#{key[0]} #{key[1]} #{key[2]}") if @parameters.key?(key)

      Set["public:#{key[0]}#{inside[:singleton] ? "." : "#"}#{inside[:name]}(#{name})"]
    end

    # What a block's parameter holds: what the method the block goes to
    # yields, which its declaration says.
    def block_value(page, block, seen)
      caller = block && page.parent(block)
      return Set["core:a lambda's parameter"] unless caller.is_a?(Prism::CallNode)

      said = page.entry(caller) or return Set["core:a call the checker did not answer"]
      return of(page, caller.receiver, seen) | Set["after:#{caller.name}"] if said["kind"] == "untyped"
      return Set["error:#{said["kind"]} #{said["receiver_type"]}##{caller.name}"] unless said["kind"] == "typed"
      return Set["element:#{element(page, caller.receiver, seen)}"] if caller.receiver && said["receiver_type"].to_s.include?("untyped")

      said["method_decls"].uniq.map { "block:#{_1}" }.to_set
    end

    # Where a container with untyped elements came from, in a few words.
    def element(page, node, seen)
      roots = of(page, node, seen)
      return roots.first.sub(/\A\w+:/, "") if roots.any?

      node = node.receiver while node.is_a?(Prism::CallNode) && node.receiver && (said = page.entry(node)) && said["receiver_type"].to_s.include?("untyped")
      said = node.is_a?(Prism::CallNode) ? page.entry(node) : nil
      return said["method_decls"].first.to_s if said && said["method_decls"]&.any?

      node.class.name.split("::").last.delete_suffix("Node")
    end

    def call(page, node, seen)
      said = page.entry(node) or return Set["core:a call the checker did not answer"]
      type = said["receiver_type"].to_s
      case said["kind"]
      when "typed"
        # An untyped argument lets the checker pick an overload it cannot
        # be sure of, so the rounds hold the result until it has a type.
        unless OpportunityGraph.untyped?(said["return_type"])
          return @deep ? given_untyped(page, node, said, seen) : Set.new
        end

        said["method_decls"].uniq.map { reached(page, node, said, _1, seen) }.reduce(Set.new, :|)
      when "untyped"
        return Set["core:self is untyped"] unless node.receiver

        roots = of(page, node.receiver, seen)
        roots = Set["core:an untyped receiver this trace does not explain"] if roots.empty?
        roots | Set["after:#{node.name}"]
      else Set["error:#{said["kind"]} #{type}##{node.name}"]
      end
    end

    def given_untyped(page, node, said, seen)
      written = node.arguments&.arguments || []
      keywords = said["keywords"] || {}
      named = written.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode)
      parts = named.select { _1.key.is_a?(Prism::SymbolNode) && keywords.fetch(_1.key.unescaped, "") == "untyped" }.map(&:value)
      found = parts.map { of(page, _1, seen) }.reduce(Set.new, :|)
      found | said["arguments"].each_with_index.flat_map { |argument, index| argument["type"] == "untyped" && written[index] ? of(page, written[index], seen).to_a : [] }.to_set
    end

    def reached(page, node, said, declared, seen)
      # Ruby gives an assignment its right side, whatever the writer returns.
      if node.attribute_write? && node.name != :[]=
        right = of(page, node.arguments&.arguments&.last, seen)
        return right.empty? ? Set["core:an untyped value written to an attribute"] : right
      end
      key = "m:#{declared}"
      return slot(key) if @methods.key?(key)
      return Set["element:#{element(page, node.receiver, seen)}"] if node.receiver && said["receiver_type"].to_s.match?(/[\[,|( ]untyped/)
      # respond_to gives what the arm for the request's format ends with.
      if declared.end_with?("MimeResponds#respond_to") && node.block.is_a?(Prism::BlockNode) && node.block.body
        arms = node.block.body.body.grep(Prism::CallNode).filter_map { _1.block.body if _1.block.is_a?(Prism::BlockNode) }
        return arms.map { of(page, _1, seen) }.reduce(Set["contract:#{declared}"], :|)
      end
      from = @declared.result(declared)
      if from == :block && node.block
        return Set["core:a block given as a value"] unless node.block.is_a?(Prism::BlockNode)

        some = of(page, node.block.body, seen)
        page.within(node.block, into_defs: false).grep(Prism::NextNode).each { some |= of(page, _1, seen) }
        return some.empty? ? Set["core:a generic call solved from an untyped expected result"] : some
      end
      return Set["element:#{node.receiver ? element(page, node.receiver, seen) : declared}"] if from == :element

      owner = declared[/\A(.*)[#.]/, 1]
      return Set["generated:#{declared}"] if @owners_of_app&.include?(owner)

      Set["contract:#{declared}"]
    end

    public

    attr_writer :owners_of_app

    # The same question once more, for a value the checker typed and the
    # rounds hold: the untyped arguments that made it hold count too.
    def deep(page, node)
      @deep = true
      of(page, node)
    ensure
      @deep = false
    end

    # The plain walk first; the deep one only where that finds nothing.
    def ask(page, node) = of(page, node).then { _1.empty? ? deep(page, node) : _1 }
  end

  # The slots of the last round with what each waits for.
  class Build
    def initialize(root, record, checker)
      @root = root
      @last = record.last
      @decisions = @last.fetch(:decisions)
      files = checker.fetch("files").select { _1["kind"] == "ruby" && _1["status"] == "typed" }
      @pages = files.to_h do |file|
        path = file.fetch("path")
        [path, Page.new(path, File.read(File.join(root, path), encoding: "UTF-8"), file["calls"] || [])]
      end
      @slots = {}
      @decisions.methods.each { @slots["m:#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}"] = _1.type }
      @decisions.variables.each { @slots["v:#{_1.owner} #{_1.name}"] = _1.type }
      @decisions.parameters.each { @slots["p:#{_1.owner} #{_1.method} #{_1.parameter}"] = _1.type }
      parameters = @decisions.parameters.to_h { [[_1.owner, _1.method, _1.parameter], true] }
      variables = @decisions.variables.to_h { [[_1.owner, _1.name], true] }
      related = @last.dig(:variables, :options, :related)
      @related = related.is_a?(Hash) ? related : {}
      @trace = Trace.new(@pages, @slots, variables, parameters, @slots, @related, Declared.new([File.join(root, "sig"), *libraries]))
      @trace.owners_of_app = @decisions.methods.to_set(&:owner)
    end

    private def libraries
      core = ENV["SCARP_RBS_DIR"] || Gem.loaded_specs["rbs"]&.full_gem
      core ? ["core", "stdlib"].map { File.join(core, _1) }.select { File.directory?(_1) } : []
    end

    def rows
      methods + variables + parameters
    end

    private

    def row(key, type, reason, needs)
      { "slot" => key, "type" => type, "reason" => reason, "needs" => type ? [] : needs.to_a.uniq.sort }
    end

    def methods
      raw = @last.fetch(:raw_results).group_by { [_1.owner, _1.name, _1.singleton] }
      asked = @last.dig(:methods, :args, 0).to_h { [[_1.owner, _1.name, _1.singleton], _1] }
      options = @last.dig(:methods, :options)
      @decisions.methods.map do |decision|
        key = "m:#{decision.owner}#{decision.singleton ? "." : "#"}#{decision.name}"
        next row(key, decision.type, nil, []) if decision.type

        id = [decision.owner, decision.name, decision.singleton]
        defs = raw.fetch(id, [])
        needs = Set.new
        needs << (unread(decision) || "guard:#{OpportunityGraph.cause(decision.reason)}") unless value_reason?(decision.reason) || named_below?(decision.reason)
        method = asked[id]
        needs << "guard:it overrides a method a signature declares" if method&.library
        defs.each do |found|
          place = "#{found.path}:#{found.line}"
          needs << "guard:it is defined in a block" if options[:in_blocks].include?(place)
          needs << "guard:a local holds a partly untyped value" if options[:loose].include?(place)
          needs << "guard:a local is written again" if options[:unfollowed].include?(place) && !options[:loose].include?(place)
          needs |= exits(found)
        end
        needs |= made(decision) if defs.empty?
        needs << "core:no need was found" if needs.empty?
        row(key, nil, decision.reason, needs)
      end
    end

    # A method with no def the checker read is one Ruby made (a writer), or
    # one in a file outside the Steepfile's check. The second is a matter of
    # which folders are checked, not of a rule.
    def unread(decision)
      return unless decision.reason.to_s.start_with?("the checker read no def of it")

      folder = unchecked[[decision.owner, decision.name]]
      return "scope:the check does not read #{folder}/" if folder

      "guard:Ruby's own attribute writer" if decision.name.end_with?("=")
    end

    def unchecked
      @unchecked ||= Dir.glob("*/**/*.rb", base: @root).reject { @pages.key?(_1) || _1.start_with?("vendor/", "node_modules/", "sig/") }.each_with_object({}) do |path, found|
        Page.new(path, File.read(File.join(@root, path), encoding: "UTF-8"), []).defs.each { found[["::#{_1[:owner]}".sub(/\A::::/, "::"), _1[:name]]] ||= path[%r{\A[^/]+}] }
      end
    end

    # A forward, a delegate, an alias, or a reader waits for its target.
    def made(decision)
      reason = decision.reason.to_s
      if (name = reason[/attribute reader of (@\w+)/, 1])
        found = [decision.owner, *@related.fetch(decision.owner, [])].find { @slots.key?("v:#{_1} #{name}") }
        return found && @slots["v:#{found} #{name}"].nil? ? Set["v:#{found} #{name}"] : Set.new
      end
      Set.new
    end

    # The reasons that the checks of the def's place find again.
    def named_below?(reason) = reason.match?(/\A(it is defined in a block at|a local it reads|it overrides |it is Ruby's attribute reader of @\w+, which stays untyped)/)

    def value_reason?(reason) = reason.match?(/\A(the value its body ends with|a value it returns)/)

    def exits(found)
      page = @pages[found.path] or return Set["core:the file was not read"]
      definition = page.defs.find { _1[:node].location.start_line == found.line && _1[:name] == found.name } or return Set["core:the def was not found"]
      needs = Set.new
      if OpportunityGraph.untyped?(found.body)
        some = @trace.ask(page, definition[:node].body)
        needs |= some.empty? ? Set["core:an untyped body this trace does not explain"] : some
      end
      if found.returns.any? { OpportunityGraph.untyped?(_1) }
        page.within(definition[:node].body, into_defs: false).grep(Prism::ReturnNode).each { needs |= @trace.ask(page, _1) }
      end
      needs
    end

    def variables
      held = @last.dig(:variables, :args, 0)
      raw = @last.fetch(:raw_assignments).group_by { [_1.path, _1.line, _1.name] }
      @decisions.variables.map do |decision|
        key = "v:#{decision.owner} #{decision.name}"
        next row(key, decision.type, nil, []) if decision.type

        needs = Set.new
        reason = decision.reason.to_s
        needs << "guard:#{OpportunityGraph.cause(reason)}" unless reason.start_with?("the value written at")
        owners = [decision.owner, *@related.fetch(decision.owner, [])]
        held.select { _1.name == decision.name && owners.include?(_1.owner.to_s) }.each do |write|
          next unless OpportunityGraph.untyped?(write.type)

          before = raw.fetch([write.path, write.line, write.name], [])
          if before.any? && before.none? { OpportunityGraph.untyped?(_1.type) }
            needs << "hold:a write whose line holds a local or an exit the rounds do not follow"
            next
          end
          page = @pages[write.path] or next
          nodes = page.all(write.line) { _1.respond_to?(:name) && _1.name.to_s == write.name }
          some = nodes.map { |node| write_needs(page, node) }.reduce(Set.new, :|)
          needs |= some.empty? ? Set["core:an untyped write this trace does not explain"] : some
        end
        needs << "core:no need was found" if needs.empty?
        row(key, nil, reason, needs)
      end
    end

    def write_needs(page, node)
      return @trace.ask(page, node.value) if node.respond_to?(:value)

      up = page.parent(node)
      up.is_a?(Prism::MultiWriteNode) ? @trace.given(page, up, node, Set.new.compare_by_identity) : Set.new
    end

    def parameters
      takers, held, names = @last.dig(:parameters, :args)
      raw = @last.fetch(:raw_calls)
      options = @last.dig(:parameters, :options)
      arity = options[:arity] == true
      new_shape = options[:new_shape] == true
      by_name = held.group_by(&:name)
      # The rounds map each raw call to one held call, in order.
      before = held.size == raw.size ? held.zip(raw).to_h.compare_by_identity : {}.compare_by_identity
      held.each_with_index { |call, index| before[call] = raw[index] if held.size == raw.size }
      methods = takers.to_h { [[_1.owner, _1.name], _1] }
      # A public method has a list of its own (decide_public), and its first
      # reason stands in for the rest of what may open it.
      publics = (@last.dig(:publics, :args, 0) || []).to_h { [[_1.owner, _1.name], _1] }
      openings = {}
      @decisions.parameters.map do |decision|
        key = "p:#{decision.owner} #{decision.method} #{decision.parameter}"
        next row(key, decision.type, nil, []) if decision.type

        if (method = publics[[decision.owner, decision.method]])
          reason = decision.reason.to_s
          needs = passed(method, decision.parameter, PARAMETERS.reaching(method, by_name), before)
          needs << "guard:#{OpportunityGraph.cause(reason)}" unless reason.start_with?("the value passed at") && !reason.include?("is self")
          next row(key, nil, reason, needs)
        end
        method = methods[[decision.owner, decision.method]]
        next row(key, nil, decision.reason, Set["guard:#{OpportunityGraph.cause(decision.reason)}"]) unless method

        needs = (openings[method] ||= openings(method, by_name, held, names, arity, new_shape)).dup
        needs |= passed(method, decision.parameter, PARAMETERS.reaching(method, by_name), before)
        needs << "core:no need was found" if needs.empty?
        row(key, nil, decision.reason, needs)
      end
    end

    # Every reason Parameters.opening could give, not only its first.
    def openings(method, by_name, calls, names, arity, new_shape)
      callers = method.callers.to_set
      needs = Set.new
      needs << "guard:#{OpportunityGraph.cause(method.open)}" if method.open
      needs << "guard:a symbol or a string holds its name" if names.any? { %w[symbol string].include?(_1.how) && _1.name == method.name }
      if names.any? { _1.how == "dynamic" && callers.include?(_1.owner.to_s) && (!arity || PARAMETERS.accepts?(method, _1.passes)) }
        needs << "guard:a send on self computes its name"
      end
      if calls.any? { PARAMETERS.by_name_on_any?(_1, callers) && !PARAMETERS::PUBLIC_BY_NAME.include?(_1.name) && (!arity || PARAMETERS.accepts?(method, PARAMETERS.passed(_1))) }
        needs << "guard:a send on any object computes its name"
      end
      built = method.name == "initialize"
      by_name.fetch(PARAMETERS.called_as(method), []).each do |call|
        next if call.kind == "typed"
        next unless built || call.receiver.nil? || call.receiver == "self"
        next if built && (PARAMETERS.builds_another?(call, callers) || (new_shape && !PARAMETERS.takes?(method, call)))

        needs |= unresolved(call)
      end
      needs << "guard:an instance is built without new" if built && calls.any? { PARAMETERS.builds?(_1, callers) }
      needs << "guard:no call the checker read reaches it" if PARAMETERS.reaching(method, by_name).empty?
      needs
    end

    # An unresolved call is resolved once its receiver has a type.
    def unresolved(call)
      return Set["error:#{call.kind} #{call.receiver_type}##{call.name} at #{call.path}:#{call.line}"] unless call.kind == "untyped"

      page = @pages[call.path] or return Set["core:the file was not read"]
      nodes = page.all(call.line) { _1.is_a?(Prism::CallNode) && _1.name.to_s == call.name && _1.receiver }
      some = nodes.map { @trace.ask(page, _1.receiver) }.reduce(Set.new, :|)
      some.empty? ? Set["core:an unresolved new or self call this trace does not explain"] : some
    end

    def passed(method, name, calls, before)
      needs = Set.new
      calls.each do |call|
        next needs << "guard:the call passes a splat" if call.spread && before[call]&.spread

        source = before[call] || call
        numbered = source.with(arguments: source.arguments.each_with_index.map { |pair, index| [pair[0], "##{index}"] }, keywords: source.keywords.to_h { |key, _| [key, "=#{key}"] })
        matched = PARAMETERS.match(method.parameters, numbered)
        next needs << "guard:the arguments do not match" unless matched

        place = matched[name]
        next needs << "guard:the call leaves it to its default" unless place

        was = place.start_with?("#") ? source.arguments.fetch(place[1..].to_i).last : source.keywords.fetch(place[1..])
        # The rounds write no type for a bare self, whatever class it is in.
        next needs << "core:self passed as an argument" if RESULTS.arms(was).include?("self")

        unless OpportunityGraph.untyped?(was)
          now = place.start_with?("#") ? call.arguments[place[1..].to_i]&.last : call.keywords[place[1..]]
          needs << "hold:an argument whose line holds a local or an exit the rounds do not follow" if OpportunityGraph.untyped?(now)
          next
        end

        needs |= argument(call, place)
      end
      needs
    end

    def argument(call, place)
      page = @pages[call.path] or return Set["core:the file was not read"]
      nodes = page.all(call.line) { _1.is_a?(Prism::CallNode) && _1.name.to_s == call.name }
      found = nodes.map do |node|
        given = node.arguments&.arguments || []
        value = if place.start_with?("#") then given.reject { _1.is_a?(Prism::KeywordHashNode) }[place[1..].to_i]
                else
                  given.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode).find { _1.key.is_a?(Prism::SymbolNode) && _1.key.unescaped == place[1..] }&.value
                end
        value = value.value if value.is_a?(Prism::ImplicitNode)
        value ? @trace.ask(page, value) : Set.new
      end
      some = found.reduce(Set.new, :|)
      some.empty? ? Set["core:an untyped argument this trace does not explain"] : some
    end
  end
end

if $PROGRAM_NAME == __FILE__
  record, checker, target = ARGV
  abort "graph.rb <record.rec> <checker.json> <graph.json>" unless target
  rows = OpportunityGraph::Build.new(Dir.pwd, Marshal.load(File.binread(record)), JSON.parse(File.read(checker))).rows # rubocop:disable Security/MarshalLoad
  File.write(target, JSON.pretty_generate({ "version" => 1, "slots" => rows }))
  puts "#{rows.size} slots, #{rows.count { _1["type"] }} typed"
end
