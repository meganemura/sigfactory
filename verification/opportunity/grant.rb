# frozen_string_literal: true

# Runs record.rb with one refusal of the rounds taken away, so that a
# prediction of graph.rb can be held against what the checker and the
# rounds then do. OPPORTUNITY_GRANT names what is taken away, with a comma
# between two:
#
#   new      an unresolved call of new never reaches an initialize. This is
#            a ceiling: it removes a safety condition and proves nothing.
#   private  the same, only for a class whose class object no text hands on
#            (ClassUse), so an unknown receiver of new cannot be it. This is
#            a sketch of a rule, with the assumptions ClassUse names.
#
#   self     a bare self passed to a parameter has the class its def is
#            written in. A def of a module or of a singleton stays as it is.
#   default  a parameter that a call leaves to its default takes the type
#            of the default, where that is written as a literal.
#
#   constant a constant of the app that one text sets once to a literal, or
#            to a size written from a number of bytes, has the type
#            of that literal.
#
#   OPPORTUNITY_NIL names a file of method names, one a line, that nil does
#   not answer. A call of one on `T | nil` then has the type of the call on
#   T, since a call on nil raises and gives no value. The checker reports
#   such a call and types it untyped.
#
#   lines    a def that holds a changed collection keeps the types of the
#            calls and writes that read nothing of it. The rounds hold every
#            line of such a def. It asks CollectionFlow's own question of
#            each line (carries?), so set SIGFACTORY_RESULT_FLOW=1 with and
#            without it.
#
#   reply    a render, a redirect_to, and a head carry nothing of a changed
#            collection they are given, since what they return is a text or
#            a status. A respond_to carries what its arms end with. Set
#            SIGFACTORY_RESULT_FLOW=1 with and without it, too.
#
#   compound a def that ends by reading a local which `x ||= value` or
#            `x &&= value` writes keeps the type that the checker gave the
#            read, where the value has no unknown part. The rounds hold
#            each such def, since the write alone, when a def ends with it,
#            is typed without the old value. The read joins both.
#
#   OPPORTUNITY_TYPES names a file of declarations to put in place of an
#   untyped one, a line each: `::Owner#name<TAB>() -> ::String`,
#   `::Owner.name<TAB>...` for a class method, and `::Owner::NAME<TAB>type`
#   for a constant. It says what a contract would be worth before anyone
#   proves it, and it proves nothing about the library.
#   OPPORTUNITY_SHELLS names, with a comma between two, the classes
#   that such a type names and no signature declares. Each is declared
#   with nothing in it.
#
#   OPPORTUNITY_SLOTS names a file of slots of the app to take as typed
#   where the rounds leave them untyped, a line each, as graph.rb names
#   them: `v:::Owner @name<TAB>type` or `p:::Owner method name<TAB>type`.
#   It measures what follows from one place once its evidence is read.
#
#   OPPORTUNITY_GRANT=private bundle exec ruby grant.rb <new record file> rbs
#
# Boundary: no signature written under a grant is a result of sigfactory.
# Run it on a copy of an app, never on one whose numbers are published.
require "sigfactory"
require "prism"
require "set"

module OpportunityGrant
  # Whether the texts ever hold a class as a value. A class is private to
  # its constant where every text that names it calls new or one of its own
  # class methods on it, tests an object against it, or goes through it to
  # a constant inside. It is a sketch, and it assumes that no library code
  # reaches the class by name, by Zeitwerk's or Rails' lists of classes, or
  # through ObjectSpace.
  class ClassUse
    HANDS_ON = %i[then tap itself freeze yield_self dup clone].freeze # these give the receiver back
    TESTS = %i[is_a? kind_of? instance_of? ===].freeze
    REFLECTION = %i[const_get constantize safe_constantize subclasses descendants each_object constants].freeze

    attr_reader :reasons

    def initialize(root)
      @reasons = Hash.new { |all, name| all[name] = [] } # last name of the constant => places it is handed on
      @reflected = []
      @other = {}
      Dir.glob("{app,lib,config,test,script,bin,db}/**/*", base: root).sort.each do |path|
        full = File.join(root, path)
        next unless File.file?(full) && File.size(full) < 500_000

        text = File.read(full, encoding: "UTF-8")
        next unless text.valid_encoding?

        if path.end_with?(".rb", ".rake", ".ru")
          walk(Prism.parse(text).value, nil, path, [])
        elsif path.match?(/\.(erb|jbuilder|haml|slim|ruby|yml)\z/)
          # Only the Ruby of a template names a constant; its words do not.
          code = path.match?(/\.(erb|yml)\z/) ? text.scan(/<%(?!%|#)(.*?)%>/m).join("\n") : text
          code.scan(/\b[A-Z]\w*\b/) { |name| @other[name] ||= path }
        end
      end
    end

    # nil when the class is private to its constant, else why it is not.
    def escape(name)
      last = name.split("::").last
      return "a computed constant at #{@reflected.first}" if @reflected.any?
      return "#{@other[last]} names it" if @other[last]

      @reasons.fetch(last, []).first
    end

    private

    # scope holds the class or module names around the node, and :class
    # where self is the class object.
    def walk(node, parent, path, scope)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = scope.reject { _1 == :class } + [node.constant_path.slice.split("::").last, :class]
        note(node.superclass, "inherits", path) if node.is_a?(Prism::ClassNode) && node.superclass
        walk(node.body, node, path, inner) if node.body
        return
      when Prism::DefNode
        inside = node.receiver || scope.include?(:singleton) ? scope : scope - [:class]
        node.compact_child_nodes.each { walk(_1, node, path, inside) unless _1.equal?(node.receiver) }
        return
      when Prism::SingletonClassNode
        walk(node.body, node, path, scope + [:singleton]) if node.body
        return
      when Prism::SelfNode
        # self at the level of the class, where it is not a receiver.
        held = scope.reject { %i[class singleton].include?(_1) }.last
        @reasons[held] << "self at #{path}:#{node.location.start_line}" if scope.include?(:class) && held && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node))
      when Prism::CallNode
        # `name.constantize.find(id)` uses the class at once, and is no new.
        if REFLECTION.include?(node.name) && !path.start_with?("test/", "config/", "db/", "script/", "bin/") && !(used_at_once?(node, parent) && parent.name != :new)
          @reflected << "#{path}:#{node.location.start_line}"
        end
        held = scope.reject { %i[class singleton].include?(_1) }.last
        # `self.class` hands the class on unless a call uses it at once.
        if node.name == :class && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && held && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node))
          @reasons[held] << "self.class at #{path}:#{node.location.start_line}"
        end
      when Prism::ConstantPathNode
        note(node, parent, path)
        walk(node.parent, node, path, scope) if node.parent && !node.parent.is_a?(Prism::ConstantReadNode) && !node.parent.is_a?(Prism::ConstantPathNode)
        return
      when Prism::ConstantReadNode then note(node, parent, path)
      end
      node.compact_child_nodes.each do |child|
        next if TESTS.include?(node.is_a?(Prism::CallNode) && node.name) && child.equal?(node.arguments) && child.arguments.all?(Prism::ConstantReadNode)

        walk(child, node, path, scope)
      end
    end

    def used_at_once?(node, parent) = parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !HANDS_ON.include?(parent.name)

    def note(node, parent, path)
      name = node.is_a?(Prism::ConstantPathNode) ? node.name : node.respond_to?(:name) ? node.name : nil
      return unless name

      used = used_at_once?(node, parent)
      tested = parent.is_a?(Prism::WhenNode) || parent.is_a?(Prism::RescueNode)
      @reasons[name.to_s] << "#{path}:#{node.location.start_line}" unless used || tested
    end
  end

  GRANTS = ENV["OPPORTUNITY_GRANT"].to_s.split(",").freeze
  LITERALS = { Prism::NilNode => "nil", Prism::TrueNode => "bool", Prism::FalseNode => "bool", Prism::StringNode => "::String", Prism::InterpolatedStringNode => "::String",
               Prism::SymbolNode => "::Symbol", Prism::IntegerNode => "::Integer", Prism::FloatNode => "::Float" }.freeze

  # The defs of the app: where each stands, its class, and its defaults.
  class Defs
    def initialize(root)
      @defaults = {}
      @owners = {}
      Dir.glob("{app,lib,test}/**/*.rb", base: root).each { walk(Prism.parse(File.read(File.join(root, _1), encoding: "UTF-8")).value, [], _1, false) }
    end

    attr_reader :defaults

    # The class whose instance self is on the line, nil where it is no
    # instance of one class the text names.
    def self_at(path, line) = (@owners[path] || []).select { _1[0].cover?(line) }.min_by { _1[0].size }&.last

    private

    def walk(node, scope, path, singleton)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        scope += [[node.constant_path.slice, node.is_a?(Prism::ClassNode)]]
      when Prism::SingletonClassNode then singleton = true
      when Prism::DefNode
        owner = "::#{scope.map(&:first).join("::")}"
        plain = !singleton && node.receiver.nil?
        (@owners[path] ||= []) << [node.location.start_line..node.location.end_line, plain && scope.last&.last ? owner : nil]
        given = [*node.parameters&.optionals, *node.parameters&.keywords].grep_v(Prism::RequiredKeywordParameterNode)
        given.each { |each| @defaults[[owner, "#{"self." unless plain}#{node.name}", each.name.to_s]] = LITERALS[each.value.class] }
      end
      node.compact_child_nodes.each { walk(_1, scope, path, singleton) }
    end
  end

  def self.defs = @defs ||= Defs.new(Dir.pwd)

  module Values
    def decide(methods, calls, names, **options)
      if GRANTS.include?("self")
        calls = calls.map do |call|
          next call unless [*call.arguments.map(&:last), *call.keywords.values].include?("self")

          owner = OpportunityGrant.defs.self_at(call.path, call.line) or next call
          call.with(arguments: call.arguments.map { |node, type| [node, type == "self" ? owner : type] }, keywords: call.keywords.transform_values { _1 == "self" ? owner : _1 })
        end
      end
      super
    end

    def types(method, calls)
      @opportunity_method = method
      super
    end

    def match(parameters, call)
      found = super
      return found unless found && GRANTS.include?("default") && @opportunity_method

      method = @opportunity_method
      found.to_h { |name, type| [name, type || OpportunityGrant.defs.defaults[[method.owner, method.name, name]]] }
    end
  end

  module Openings
    def opening(method, by_name, calls, names, **options)
      reason = super
      return reason unless GRANTS.include?("new") || GRANTS.include?("private")
      return reason unless method.name == "initialize" && reason&.start_with?("the checker could not resolve the call")
      return reason if GRANTS.include?("private") && OpportunityGrant.why(method)

      resolved = by_name.merge("new" => by_name.fetch("new", []).select { _1.kind == "typed" })
      super(method, resolved, calls, names, **options)
    end
  end

  # CollectionFlow holds the lines of a whole def. This keeps held only the
  # lines on which a call or a write reads a changed collection.
  module Lines
    CARRIERS = Sigfactory::NextValues::CARRIERS

    def initialize(code, ...)
      @opportunity_held = {} # path => lines
      @opportunity_defs = {}.compare_by_identity
      (code.classes.values + code.modules.values).each { |body| body.defs.each_value { @opportunity_defs[_1.node] = _1.path } }
      super
      @opportunity_held.each do |(path, first, last), held|
        (first..last).each { @lines.delete([path, _1]) unless held.include?(_1) }
      end
    end

    def carried?(fn, unsafe)
      @opportunity_tainted = nil
      super.tap do
        path = @opportunity_defs[fn] or next
        place = [path, fn.location.start_line, fn.location.end_line]
        held = @opportunity_held[place] ||= Set.new
        tainted = @opportunity_tainted
        next held.merge(place[1]..place[2]) unless tainted

        nodes = [fn.body].compact
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.each do |node|
          next unless CARRIERS.any? { node.is_a?(_1) }

          own = node.respond_to?(:name) && node.is_a?(Prism::InstanceVariableWriteNode) && unsafe.include?(node.name.to_s)
          held << node.location.start_line if own || carries?(fn, node, unsafe, tainted)
        end
      end
    end

    def carries?(fn, node, unsafe, tainted)
      @opportunity_tainted = tainted
      super
    end
  end

  # partial_result? follows a local read at an exit to every write of the
  # local, and partial_exit? then holds each compound write.
  module Compound
    def partial_result?(body, ...)
      outer = @compound_body
      @compound_body = body
      super
    ensure
      @compound_body = outer
    end

    # Only a write that a read led to starts here outside another exit. A
    # body that is itself the write, or that ends with it, stays held.
    def partial_exit?(node, check, member = false, open = ->(_) { false })
      outer = @compound_nested
      @compound_nested = true
      return super unless !outer && node.is_a?(::Parser::AST::Node) && %i[or_asgn and_asgn].include?(node.type) &&
                          node.children.first.type == :lvasgn && !node.equal?(@compound_body)

      partial_exit?(node.children[1], check, member, open)
    ensure
      @compound_nested = outer
    end
  end

  # CollectionFlow takes every value read below an exit for a part of the
  # exit's value. A reply of a controller is none: it names what it reads,
  # and the collection stays in the response.
  module Reply
    REPLIES = %i[render render_to_string redirect_to redirect_back redirect_back_or_to head].freeze

    def carries?(fn, node, unsafe, tainted)
      return super unless node.is_a?(Prism::CallNode) && node.receiver.nil?
      return false if REPLIES.include?(node.name)
      return super unless node.name == :respond_to && node.block.is_a?(Prism::BlockNode) && node.block.body.is_a?(Prism::StatementsNode)

      node.block.body.body.any? do |arm|
        next true unless arm.is_a?(Prism::CallNode) && arm.receiver.is_a?(Prism::LocalVariableReadNode)
        next false if arm.block.nil?

        body = arm.block.body if arm.block.is_a?(Prism::BlockNode)
        !body.is_a?(Prism::StatementsNode) || carries?(fn, body.body.last, unsafe, tainted)
      end
    end
  end

  # The type of each constant that the texts set once to a literal.
  class Constants
    SIZES = %i[byte bytes kilobyte kilobytes megabyte megabytes gigabyte gigabytes terabyte terabytes].freeze

    attr_reader :types, :seen

    def initialize(root)
      @writes = Hash.new { |all, name| all[name] = [] }
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each { walk(Prism.parse(File.read(File.join(root, _1), encoding: "UTF-8")).value, "") }
      @types = {}
      2.times { @writes.each { |name, values| (type = of(values.first, name)) && @types[name] = type if values.one? } }
      @seen = @writes.size
    end

    private

    def walk(node, scope)
      case node
      when Prism::ClassNode, Prism::ModuleNode then scope += "::#{node.constant_path.slice}"
      when Prism::ConstantWriteNode then @writes["#{scope}::#{node.name}"] << node.value
      end
      node.compact_child_nodes.each { walk(_1, scope) }
    end

    def of(node, name)
      case node
      when Prism::ArrayNode
        parts = node.elements.map { of(_1, name) }
        parts.any? && parts.all? ? "::Array[#{Sigfactory::Results.union(parts)}]" : nil
      when Prism::HashNode
        return nil unless node.elements.any? && node.elements.all?(Prism::AssocNode)

        pairs = node.elements.map { [of(_1.key, name), of(_1.value, name)] }
        pairs.flatten.all? ? "::Hash[#{pairs.transpose.map { Sigfactory::Results.union(_1) }.join(", ")}]" : nil
      when Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode then "::Regexp"
      when Prism::ConstantReadNode
        scope = name[/\A(.*)::/, 1].to_s
        @types["#{scope}::#{node.name}"]
      when Prism::CallNode
        if node.name == :freeze && node.receiver then of(node.receiver, name)
        elsif node.receiver.is_a?(Prism::IntegerNode) && SIZES.include?(node.name) then "::Integer"
        end
      else LITERALS[node.class]
      end
    end
  end

  # Puts the named declarations in the texts of the signatures.
  module Signatures
    def write_wanted(files)
      files = files.transform_values { OpportunityGrant.declared(_1) } unless OpportunityGrant.types.empty?
      names = OpportunityGrant.nil_names
      files = files.merge("_opportunity_nil.rbs" => OpportunityGrant.raising(names)) if names.any?
      files = files.merge("_opportunity_shells.rbs" => OpportunityGrant.shells(files.values.join)) unless OpportunityGrant.types.empty?
      super(files)
    end
  end

  def self.types
    @types ||= named.merge(GRANTS.include?("constant") ? constants : {})
  end

  def self.named
    file = ENV["OPPORTUNITY_TYPES"].to_s
    return {} if file.empty?

    File.readlines(file, chomp: true).reject { _1.empty? || _1.start_with?("#") }.to_h { _1.split("\t", 2) }
  end

  def self.slots
    @slots ||= ENV["OPPORTUNITY_SLOTS"].to_s.then { |file| file.empty? ? {} : File.readlines(file, chomp: true).reject(&:empty?).to_h { _1.split("\t", 2) } }
  end

  module GivenVariables
    def mixed_writes(...) = super.map { |row| (given = OpportunityGrant.slots["v:#{row.owner} #{row.name}"]) && !row.type ? row.with(type: given, reason: nil) : row }
  end

  module GivenParameters
    def decide(...) = given(super)
    def decide_public(...) = given(super)
    def given(rows) = rows.map { |row| (type = OpportunityGrant.slots["p:#{row.owner} #{row.method} #{row.parameter}"]) && !row.type ? row.with(type:, reason: nil) : row }
  end

  def self.nil_names
    file = ENV["OPPORTUNITY_NIL"].to_s
    file.empty? ? [] : File.readlines(file, chomp: true).reject(&:empty?).uniq
  end

  # bot joins with the result on T without a trace.
  def self.raising(names)
    "class ::NilClass\n#{names.map { "  def #{_1}: (*untyped, **untyped) ?{ (?) -> untyped } -> bot\n" }.join}end\n"
  end

  def self.shelled = @shelled ||= ENV["OPPORTUNITY_SHELLS"].to_s.split(",").to_set

  # The classes that a granted type names and no signature declares, each
  # with nothing in it, so that the type can be read. A call on one is then
  # a call on a typed receiver, and what it gives stays untyped.
  def self.shells(text)
    declared = text.scan(/^(?:class|module) (::[\w:]+)/).flatten.to_set
    wanted = {}
    shelled.each do |name|
      parts = name.delete_prefix("::").split("::")
      parts.each_index { |last| wanted["::#{parts[0..last].join("::")}"] ||= last == parts.size - 1 ? "class" : "module" }
    end
    wanted.reject { |name, _| declared.include?(name) }.map { |name, kind| "#{kind} #{name}\nend\n" }.join
  end

  def self.constants
    found = Constants.new(Dir.pwd)
    warn "grant: #{found.types.size} of #{found.seen} constants"
    found.types
  end

  # The writer puts each declaration on lines of its own, a class by its
  # full name, and an overload on a line that starts with a bar.
  def self.declared(text)
    owner = nil
    dropping = false
    text.lines.filter_map do |line|
      if (named = line[/\A(?:class|module) (::[\w:]+)/, 1])
        owner = named
      elsif (found = line.match(/\A  ((?:%a\{[^}]*\} |private )*)def (self\.)?([^\s:]+(?:=)?): /))
        given = types["#{owner}#{found[2] ? "." : "#"}#{found[3]}"]
        dropping = !given.nil?
        next "  #{found[1]}def #{found[2]}#{found[3]}: #{given}\n" if given
      elsif (constant = line[/\A  ([A-Z]\w*): untyped$/, 1]) && shelled.include?("#{owner}::#{constant}")
        next
      elsif constant && (given = types["#{owner}::#{constant}"])
        next "  #{constant}: #{given}\n"
      elsif dropping && line.match?(/\A\s+\|/)
        next
      else
        dropping = false
      end
      line
    end.join
  end

  def self.why(method)
    @use ||= ClassUse.new(Dir.pwd)
    @why ||= {}
    @why.fetch(method.owner) do
      # A subclass has a class object of its own, which runs this initialize.
      others = method.callers - [method.owner]
      @why[method.owner] = others.any? ? "#{others.first} inherits it" : @use.escape(method.owner)
      warn "grant: #{method.owner}: #{@why[method.owner] || "private"}"
      @why[method.owner]
    end
  end
end

Sigfactory::Parameters.singleton_class.prepend OpportunityGrant::Openings, OpportunityGrant::Values
Sigfactory::Workspace.prepend OpportunityGrant::Signatures
Sigfactory::CollectionFlow.prepend OpportunityGrant::Lines if OpportunityGrant::GRANTS.include?("lines")
Sigfactory::CollectionFlow.prepend OpportunityGrant::Reply if OpportunityGrant::GRANTS.include?("reply")
Sigfactory::ScarpProject.prepend OpportunityGrant::Compound if OpportunityGrant::GRANTS.include?("compound")
if OpportunityGrant.slots.any?
  Sigfactory::Workspace.singleton_class.prepend OpportunityGrant::GivenVariables
  Sigfactory::Parameters.singleton_class.prepend OpportunityGrant::GivenParameters
end
load File.join(__dir__, "record.rb")
