# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "names/elsewhere"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The class of the `self` that a method passes on, as `Ledger.note(self)`
  # does in a method of Order. The checker says `self` there, which names the
  # caller's own object and is no type for the parameter it goes to. In a def
  # of a class that object is one of the class, or of a class below it.
  #
  # It is pure: the defs of the app's methods in, and for each file, line, and
  # method name the class that `self` is in every call of the name there, out,
  # with the iterators whose blocks stand around it. A lambda or a block that
  # the body of a class hands to a callback macro of Rails, as
  # `after_create -> { Ledger.note(self) }` does, runs on an object of the
  # class too. In a module's def it is an object that has the module, unless
  # a text may carry the def to another one (carried?). In a def or a block
  # that may run on another object, and elsewhere outside of a def, it says
  # nothing.
  #
  # An iterator's name alone does not show that the block keeps its self: a
  # builder that answers any name runs `xml.count { ... }` on itself. So the
  # class holds only where the checker says that each of those calls reached a
  # method of Ruby or Rails (kept).
  module SelfArguments
    # The classes and modules, by the first part of the name, whose methods
    # of an iterator's name run the block on the self it was written with.
    # What the app defines of such a name is not among the iterators.
    KEEPERS = %w[Array Hash Enumerable Enumerator Range Struct Set Dir IO File String Integer Float Numeric NilClass
                 Object Kernel ActiveRecord ActiveSupport ActiveModel ActionController AbstractController ActionMailer
                 ActionCable ActiveJob].freeze #: Array[String]

    # The methods of Active Record that yield to their block where it stands.
    YIELDERS = %w[transaction with_lock].freeze #: Array[String]

    # The keywords of a callback macro whose lambda decides whether it runs,
    # on the same object.
    CONDITIONS = %w[if unless].freeze #: Array[String]

    # What Active Support runs a callback through. One that the app defines may
    # hand the lambda to another object.
    CALLBACK_METHODS = %i[set_callback instance_exec run_callbacks define_callbacks get_callbacks set_callbacks __update_callbacks normalize_callback_params].freeze #: Array[Symbol]

    # The lists that hold the lambdas of a class, `_save_callbacks` and the
    # methods that give them: code that names one may run a lambda itself.
    CALLBACK_LISTS = /(?:(?<!\w)_\w*|\}|(?<!\w)[gs]et)_callbacks\b/ #: Regexp

    # What gives a method of a module to an object or a class that does not
    # have the module: Ruby binds a module's method to any object. A method
    # object of a name that the text computes may be of any def.
    # `module_function` does so too, and only for the defs that it names or that
    # follow it in its body (functions).
    CARRIERS = /\b(?:(?:public_)?instance_method|unbind|import_methods|module_function)\b|\b(?:public_|singleton_)?method\b\s*(?:\(\s*[a-z_@*]|[a-z_@])/ #: Regexp

    Passed = Data.define(
      :type, #: String
      :through #: Array[[Integer, String]]
    )

    # @rbs texts: Hash[String, String]
    # @rbs owners: Hash[[String, Integer], String] -- the type of self in a def of the app, by the def's file and where it starts
    # @rbs iterators: Array[String] -- the methods that run their block on the self around it
    # @rbs classes: Set[String] -- the classes of the app by name, the ones with type parameters aside
    # @rbs macros: Hash[String, bool] -- the callback macros of Rails, each with whether it runs a lambda it is handed by place, and its block, on the object
    #: (Hash[String, String], Hash[[String, Integer], String], Array[String], ?classes: Set[String], ?macros: Hash[String, bool]) -> Hash[[String, Integer, String], Passed?]
    def self.of(texts, owners, iterators, classes: Set.new, macros: {})
      found = {} #: Hash[[String, Integer, String], Passed?]
      texts.each do |path, text|
        next unless text.include?("self")

        pending = [[Trees.parse(text).value, nil, true, ""]] #: Array[[Prism::Node, Passed?, bool, String?]]
        while (row = pending.pop)
          # body is the class or module whose body the node stands in, "" at
          # the top, nil in a def or a block.
          node, type, plain, body = row
          case node
          when Prism::DefNode
            # A def in a block belongs to whatever the block runs on.
            owner = (owners[[path, node.location.start_offset]] if plain)
            inside = (Passed.new(type: owner, through: []) if owner)
            # A default value runs on the self of the method, as the body does.
            [node.parameters, node.body].compact.each { pending << [_1, inside, false, nil] }
            # The object of `def order.close` is named on the self outside.
            pending << [node.receiver, type, plain, nil] if node.receiver
            next
          when Prism::ClassNode, Prism::ModuleNode
            type = nil
            written = node.constant_path.slice
            body = written.start_with?("::") || body.to_s.empty? ? written.delete_prefix("::") : "#{body}::#{written}" if body
          when Prism::SingletonClassNode
            type = nil
            body = nil
          when Prism::LambdaNode, Prism::BlockNode
            type = nil
            plain = false
            body = nil
          when Prism::CallNode
            key = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
            found[key] = found.key?(key) ? both(found[key], type) : type
            block = node.block
            if body && node.receiver.nil? && macros.key?(node.name.to_s) && classes.include?(body)
              filters = filters(node, macros.fetch(node.name.to_s))
              within = Passed.new(type: "::#{body}", through: [[node.location.start_line, node.name.to_s]])
              filters.each { |filter| filter.compact_child_nodes.each { pending << [_1, within, false, nil] } }
              rest = [node] #: Array[Prism::Node]
              while (part = rest.pop)
                part.compact_child_nodes.each do |child|
                  next if filters.any? { _1.equal?(child) }

                  if child.is_a?(Prism::ArgumentsNode) || child.is_a?(Prism::KeywordHashNode) || child.is_a?(Prism::AssocNode) then rest << child
                  else pending << [child, type, plain, body]
                  end
                end
              end
              next
            end
            if block.is_a?(Prism::BlockNode) && iterators.include?(node.name.to_s)
              within = (type.with(through: type.through | [[node.location.start_line, node.name.to_s]]) if type)
              block.compact_child_nodes.each { pending << [_1, within, false, nil] }
              node.compact_child_nodes.each { |child| pending << [child, type, plain, body] unless child.equal?(block) }
              next
            end
          end
          node.compact_child_nodes.each { pending << [_1, type, plain, body] }
        end
      end
      found
    end

    # The names that may be carried to an object without their module, nil
    # for every name: those that a method object of the texts is made of.
    # @rbs texts: Hash[String, String] -- every text of the app
    #: (Hash[String, String]) -> Set[String]?
    def self.carried(texts)
      return nil unless texts.each_value.all?(&:valid_encoding?)

      written = texts.each_value.map { |text| text.match?(CARRIERS) ? code(text) : text }
      copied = written.any? { _1.include?("module_function") }
      names = Set.new #: Set[String]
      written.map! do |text|
        next text unless text.include?("module_function")

        names.merge(functions(text) || (return nil))
        text.gsub(/\bmodule_function\b/, "")
      end
      return nil if written.any? { |text| text.match?(CARRIERS) }

      names = renamed(names, texts) || (return nil) if copied
      names.merge(written.flat_map { |text| text.scan(/\b(?:public_|singleton_)?method\b\s*\(?\s*:?["']?(\w+[?!=]?)/).flatten })
      written.each { |text| objects(text)&.then { names.merge(_1) } || (return nil) }
      names
    end

    # The names that the calls of `module_function` in a text may give to the
    # module itself, nil where the text does not settle one. A call with no
    # argument, as in the `bin/bundle` that Bundler writes, is for the defs
    # below it in the same body, so each def of such a text counts.
    # @rbs text: String
    #: (String) -> Set[String]?
    def self.functions(text)
      names = Set.new #: Set[String]
      defs = [] #: Array[String]
      calls = 0
      bare = false
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        defs << node.name.to_s if node.is_a?(Prism::DefNode)
        if node.is_a?(Prism::CallNode) && node.name == :module_function
          calls += 1
          bare ||= node.arguments.nil?
          (node.arguments&.arguments || []).each do |name|
            return nil unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

            names << name.unescaped
          end
        end
        pending.concat(node.compact_child_nodes)
      end
      return nil unless calls == text.scan(/\bmodule_function\b/).size

      bare ? names.merge(defs) : names
    end
    private_class_method :functions

    # The names with those of the defs that they are aliases of, in any text,
    # since `module_function :far` copies the def that `alias far handed` names.
    # nil where an alias names its def by a value.
    # @rbs names: Set[String]
    # @rbs texts: Hash[String, String]
    #: (Set[String], Hash[String, String]) -> Set[String]?
    def self.renamed(names, texts)
      stands = {} #: Hash[String, Array[String]]
      texts.each_value do |text|
        next unless text.match?(/\balias/)

        pending = [Trees.parse(text).value] #: Array[Prism::Node]
        while (node = pending.pop)
          pending.concat(node.compact_child_nodes)
          pair = case node
                 when Prism::AliasMethodNode then [node.new_name, node.old_name]
                 when Prism::CallNode then node.name == :alias_method ? node.arguments&.arguments || [] : next
                 # `send(:alias_method, ...)`, and code in a string.
                 when Prism::SymbolNode, Prism::StringNode then node.unescaped.b.match?(/\balias(?:_method)?\b/) ? [] : next
                 else next
                 end #: Array[Prism::Node]
          made, from = pair.map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          return nil unless made && from

          (stands[made] ||= []) << from
        end
      end
      found = names.to_a
      found.each { |name| found.concat(stands.fetch(name, []) - found) }
      found.to_set
    end
    private_class_method :renamed

    # The names that the calls of a text make method objects of, nil where one
    # may be of any name: a call with anything but one literal, a name of such a
    # call handed to a send, or a method object of the call itself.
    # @rbs text: String
    #: (String) -> Array[String]?
    def self.objects(text)
      found = [] #: Array[String]
      return found unless text.match?(/method\b/)

      nodes = [Trees.parse(code(text)).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode
          given = node.arguments&.arguments || []
          first = given.first
          if ClosedWorld::METHOD_OBJECTS.include?(node.name) && first
            return nil unless given.one? && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))

            return nil if (ClosedWorld::METHOD_OBJECTS + ClosedWorld::SENDS).include?(first.unescaped.to_sym)

            found << first.unescaped
          elsif ClosedWorld::SENDS.include?(node.name) && ClosedWorld::METHOD_OBJECTS.include?(Outline.literal_name(first)&.to_sym)
            return nil
          end
        when Prism::BlockArgumentNode
          return nil if ClosedWorld::METHOD_OBJECTS.include?(Outline.literal_name(node.expression)&.to_sym)
        end
      end
      found
    end
    private_class_method :objects

    # A text without its comments, where "the method of a line" is no call,
    # and a template's Ruby without what it prints.
    # @rbs text: String
    #: (String) -> String
    def self.code(text)
      ruby = text.include?("<%") && !Prism.parse_success?(text) ? Elsewhere.ruby_of(text) : text
      result = Trees.parse(ruby)
      return ruby unless result.success?

      bytes = ruby.b
      result.comments.each { |comment| bytes[comment.location.start_offset...comment.location.end_offset] = " " * comment.location.length }
      bytes.force_encoding(ruby.encoding)
    end

    # Whether Rails alone runs the lambdas that the app hands to a callback
    # macro.
    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs &defined: (Symbol) -> bool -- whether a text may define the name
    #: (Hash[String, String]) { (Symbol) -> bool } -> bool
    def self.callbacks_stand?(texts, &defined) = CALLBACK_METHODS.none?(&defined) && texts.each_value.none? { _1.valid_encoding? && _1.match?(CALLBACK_LISTS) }

    # The lambdas and the block that a callback macro runs on the object.
    # @rbs call: Prism::CallNode
    # @rbs handed: bool
    #: (Prism::CallNode, bool) -> Array[Prism::Node]
    def self.filters(call, handed)
      arguments = call.arguments&.arguments || []
      pairs = arguments.flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements : [] } #: Array[Prism::Node]
      named = pairs.filter_map do |pair|
        pair.value if pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && CONDITIONS.include?(key.unescaped)
      end
      return named.grep(Prism::LambdaNode) unless handed

      [*arguments, *named, call.block].select { _1.is_a?(Prism::LambdaNode) || _1.is_a?(Prism::BlockNode) }.compact
    end
    private_class_method :filters

    # What two calls of one name on a line both say.
    # @rbs one: Passed?
    # @rbs other: Passed?
    #: (Passed?, Passed?) -> Passed?
    def self.both(one, other)
      one.with(through: one.through | other.through) if one && other && one.type == other.type
    end
    private_class_method :both

    # The iterators, by file, line, and name, that the checker's calls show to
    # be methods of Ruby or Rails, whoever else is called so on the line. own
    # are the app's classes: what one of them answers here is Rails', given to
    # it.
    # @rbs calls: Array[Parameters::Call]
    # @rbs iterators: Array[String]
    # @rbs own: Set[String] -- the first parts of the names of the app's classes
    #: (Array[Parameters::Call], Array[String], Set[String]) -> Set[[String, Integer, String]]
    def self.kept(calls, iterators, own)
      names = iterators.to_set
      found = Hash.new #: Hash[[String, Integer, String], Array[Parameters::Call]]
      calls.each { |call| (found[[call.path, call.line, call.name]] ||= []) << call if names.include?(call.name) }
      found.filter_map do |at, there|
        at if there.all? { |call| (reached = Parameters.answered(call.reached, call.name, call.receiver_type)).any? && call.kind == "typed" && reached.all? { keeper?(_1, own) } }
      end.to_set
    end

    # @rbs reached: String
    # @rbs own: Set[String]
    #: (String, Set[String]) -> bool
    def self.keeper?(reached, own)
      first = reached[/\A(?:::)?([A-Z]\w*)/, 1]
      !first.nil? && (KEEPERS.include?(first) || own.include?(first))
    end
    private_class_method :keeper?

    # The class of self at a call, where each iterator around it is kept.
    # @rbs passed: Passed?
    # @rbs path: String
    # @rbs kept: Set[[String, Integer, String]]
    #: (Passed?, String, Set[[String, Integer, String]]) -> String?
    def self.type(passed, path, kept)
      passed.type if passed && passed.through.all? { |line, name| kept.include?([path, line, name]) }
    end

    # The call with the class in the place of each `self` that it passes.
    # @rbs call: Parameters::Call
    # @rbs type: String?
    #: (Parameters::Call, String?) -> Parameters::Call
    def self.named(call, type)
      return call unless type

      call.with(arguments: call.arguments.map { |node, given| [node, in_place(given, type)] }, keywords: call.keywords.transform_values { in_place(_1, type) })
    end

    # The call with the class that a new on self builds, where the checker
    # settled none: it says nothing of the class for a call it refused.
    # @rbs call: Parameters::Call
    # @rbs type: String?
    #: (Parameters::Call, String?) -> Parameters::Call
    def self.building(call, type)
      return call if type.nil? || call.name != "new" || call.kind == "typed" || ![nil, "self"].include?(call.receiver)

      call.with(receiver_type: type)
    end

    # @rbs given: String
    # @rbs type: String
    #: (String, String) -> String
    def self.in_place(given, type)
      arms = Results.arms(given)
      arms.include?("self") ? Results.union(arms.map { _1 == "self" ? type : _1 }) : given
    end
    private_class_method :in_place
  end
end
