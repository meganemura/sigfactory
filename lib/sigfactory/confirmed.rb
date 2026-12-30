# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "diagnosis"
require_relative "facts"
require_relative "trees"

module Sigfactory
  # Says which findings of a check are certain, and by what. A checker
  # refuses what the types do not show to work, and a type can miss what the
  # process has or what the code already asked. So a finding counts as
  # confirmed only on evidence of its own:
  #
  # - The booted app has no such method, action, column, or association, no
  #   such constant (Facts::Denials), or answers otherwise than the app's own
  #   signature file says.
  # - The text settles it: a deprecated method, a file
  #   that does not parse, a signature that is not valid.
  # - The checker says that it did not read some code.
  # - The value is what `find_by`, `where(...).first`, or `gets` gave, which
  #   is nil when nothing is there, and no line around asks whether it is.
  #
  # Every other finding is not confirmed: it may be right, and `check` lists
  # it apart. It lists what confirms and never what is false, so a form that
  # nobody thought of ends on the careful side. Add a rule only with the count
  # of false findings it lets through on real apps, which has to be 0. A
  # column that may be NULL was tried and refused: 2 of 25 such findings were
  # false and 12 nobody could decide.
  #
  # It is pure: a diagnostic, the texts, and the facts in, a word for the
  # evidence out. It knows Prism and nothing of the checker or files.
  class Confirmed
    MISSING = /\AType `(singleton\()?::([\w:]+)\)?` does not have method `([^`]+)`/ #: Regexp
    CONSTANT = /\ACannot find the declaration of constant: `(\w+)`/ #: Regexp
    CALLED = /does not have method `[^`]+`/ #: Regexp
    # Types whose methods the booted process alone does not settle: those of
    # the libraries that build a class or an object as the code runs.
    STRANGE = /\A(?:Object|BasicObject|Class|Module|Kernel|Sigfactory|ActionView|RSpec|Capybara|FactoryBot|Rake|Minitest|ActionDispatch|ActionMailer::Base|ActiveSupport::TestCase)(?:::|\z)/ #: Regexp
    # The app is booted without its tests, so it does not say what a test
    # library adds.
    TESTS = %r{\A(?:test|spec|features)/} #: Regexp
    ROUTES = %r{\Aconfig/routes(?:\.rb\z|/)} #: Regexp
    DATABASE = %r{\Adb/} #: Regexp
    MIGRATION = "ActiveRecord::Migration" #: String
    # Calls that give nil where nothing is there, whatever the app does.
    ONE_OF_WHERE = %i[first last take].freeze #: Array[Symbol]
    ASKS = %i[nil? present? blank? presence try ! empty? any?].freeze #: Array[Symbol]
    FORKS = [Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode, Prism::AndNode, Prism::OrNode, Prism::BlockNode, Prism::LambdaNode, Prism::RescueNode, Prism::EnsureNode].freeze #: Array[singleton(Prism::Node)]
    # Questions of the code whether something is there in this process.
    PRESENCE = /\bdefined\?|\brespond_to\?|_defined\?|\binstance_methods\b|\bRails\.env\b|VERSION\b|\bENV\b/ #: Regexp
    # A query over more than the table of its model.
    WIDER = /(?<!\w)(?:from|with|with_recursive)[ (]|\bjoins\(?\s*["'<]/ #: Regexp
    # Where a text may define a method by a name it computes.
    DEFINES = /\bdefine_(?:singleton_)?method\b|_eval\b|_exec\b/ #: Regexp
    CODE = /\bdef\b|\battr_|\balias|\bdefine_/ #: Regexp
    VIEWS = /\b(?:append|prepend)_view_paths?\b|\bview_paths?\b|\blookup_context\.prefixes\b|\bpaths\[["']app\/views/ #: Regexp
    LOADS = /^\s*(?:require|load|autoload|using)\b/ #: Regexp
    MIXES = /\b(?:include|extend|prepend|extending)\b/ #: Regexp
    MADE = /\A(?:::)?(?:Class|Module)\.new\b/ #: Regexp
    # Calls that write no row, leave no method, and check nothing, whoever
    # defines them.
    QUIET = %i[find where find_by first last take order limit includes joins params [] == to_s to_i puts print p gets].freeze #: Array[Symbol]

    # @rbs @facts: Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @text: ^(String) -> String?
    # @rbs @all: Hash[String, String]?
    # @rbs @made_of: Array[[String, String]]?
    # @rbs @own: Array[String]?
    # @rbs @mixes_late: bool?

    # texts gives every text of the app, and is asked for only where a
    # finding needs it.
    # @rbs facts: Facts
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (Facts, ^() -> Hash[String, String]) { (String) -> String? } -> void
    def initialize(facts, texts, &text)
      @facts = facts
      @texts = texts
      @text = text
      @all = nil
      @made_of = nil
      @own = nil
      @mixes_late = nil
    end

    # What confirms the finding, nil where nothing does.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String?
    def by(diagnostic)
      return "signature" if diagnostic.id.start_with?("RBS::") || diagnostic.id == "Sigfactory::FalseSignature"
      # It says what the checker did not read, and a run that passed over it
      # without a word would look like a check of the whole app.
      return "not_checked" if diagnostic.id == "Sigfactory::NotChecked"
      return if diagnostic.path.match?(TESTS) || diagnostic.line.zero?

      case diagnostic.kind
      when "missing_column", "missing_association" then return ("no_attribute" if no_attribute?(diagnostic))
      when nil then nil
      else return
      end

      case diagnostic.id
      when "Ruby::SyntaxError" then "syntax" unless Prism.parse_success?(@text.call(diagnostic.path) || "")
      when "Ruby::DeprecatedReference" then "deprecated"
      when "Ruby::UnknownConstant" then "no_constant" if no_constant?(diagnostic)
      when /\ARuby::/ then diagnostic.message.match?(/\bnil\b/) ? ("nothing_found" if nothing_found?(diagnostic)) : no_method(diagnostic)
      end
    end

    private

    #: () -> Hash[String, String]
    def all = @all ||= @texts.call

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String?
    def no_method(diagnostic)
      match = MISSING.match(diagnostic.message) or return
      type = match[2].to_s
      name = match[3].to_s
      return if STRANGE.match?(type) || type.end_with?("::") || name.match?(/\Afind_(?:by|or)_/) || route?(name)

      singleton = !match[1].nil?
      return ("no_action" if type.end_with?("Controller") && denied?(type, singleton, name) && !rendered?(type, name)) if ROUTES.match?(diagnostic.path)
      return unless denied?(type, singleton, name) || migration?(diagnostic.path, type, singleton, name)
      return if spelled?(name) || selected?(name) || mixes_late?

      text = @text.call(diagnostic.path) or return
      # What a file loads as it runs may bring any method.
      return if asks_of_process?(text, name) || text.match?(LOADS)
      # The text of a template is not Ruby, and no method of its own is
      # called there on a class of the app without its name.
      return "no_method" if template?(diagnostic.path)

      node, above = place(text, diagnostic)
      return unless node
      # A block may run on another object, and so may the body of a class
      # that a macro reads.
      return if node.is_a?(Prism::CallNode) && node.receiver.nil? && (above.none?(Prism::DefNode) || in_block?(above))

      "no_method"
    end

    # @rbs type: String
    # @rbs singleton: bool
    # @rbs name: String
    #: (String, bool, String) -> bool
    def denied?(type, singleton, name) = @facts.denials&.denies?(type, singleton: singleton, name: name) || false

    # Rails runs an action that no method defines where a template has its
    # name, and hands any other to `action_missing`. A controller finds the
    # templates of the ones above it too.
    # @rbs type: String
    # @rbs name: String
    #: (String, String) -> bool
    def rendered?(type, name)
      return true unless denied?(type, false, "action_missing")
      # The facts hold the templates of the app's own folders alone.
      return true if own.any? { _1.match?(VIEWS) }

      above = [type] #: Array[String]
      while (up = @facts.namespaces.find { _1.name == above.last }&.superclass) && !above.include?(up)
        above << up
      end
      # Code can name other folders, or a controller can stand below one of a
      # library, and then a template of any folder may be the one.
      known = %w[ActionController::Base ActionController::API].include?(above.last) &&
              all.each_value.none? { _1.match?(/(?:\bdef\s+(?:self\.)?|:)(?:local_prefixes|_prefixes|controller_path)\b/) }
      folders = above.map { |one| one.delete_suffix("Controller").gsub("::", "/").gsub(/([a-z\d])([A-Z])|([A-Z]+)([A-Z][a-z])/) { "#{$1 || $3}_#{$2 || $4}" }.downcase }
      @facts.templates.any? { |one| File.basename(one.path).start_with?("#{name}.") && (!known || folders.any? { File.dirname(one.path).end_with?("/#{_1}") }) }
    end

    # Whether a line with the name, or a condition of the text, asks the
    # process what it has: the app that was booted is one of several then.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) -> bool
    def asks_of_process?(text, name)
      text.each_line.any? { _1.include?(name) && _1.match?(PRESENCE) } ||
        Trees.nodes(Trees.of(text).value).any? do |node|
          case node
          when Prism::IfNode, Prism::UnlessNode then node.predicate.slice.match?(PRESENCE) && node.slice.include?(name)
          # A line ahead of it may leave the method.
          when Prism::DefNode then node.slice.include?(name) && node.slice.match?(PRESENCE)
          when Prism::BeginNode then node.slice.include?(name) && !(clause = node.rescue_clause).nil? && rescues_nil?(clause)
          when Prism::RescueModifierNode then node.expression.slice.include?(name)
          else false
          end
        end
    end

    # Whether the name is a route helper of the app. Rails may define one at
    # its first call, so the classes may not answer it yet.
    # @rbs name: String
    #: (String) -> bool
    def route?(name) = @facts.route_helpers.include?(name)

    # The boot loads no migration. One whose text holds nothing but a class
    # below Active Record's answers what that class does, the methods of the
    # database's connection included, and what it defines itself.
    # @rbs path: String
    # @rbs type: String
    # @rbs singleton: bool
    # @rbs name: String
    #: (String, String, bool, String) -> bool
    def migration?(path, type, singleton, name)
      return false unless DATABASE.match?(path) && !@facts.denials&.types&.key?(type) && denied?(MIGRATION, singleton, name)

      nodes = Trees.nodes(Trees.of(@text.call(path) || "").value)
      own = nodes.filter_map { |node| node if node.is_a?(Prism::ClassNode) && node.constant_path.slice == type }
      return false unless own.one? && own.fetch(0).superclass&.slice&.match?(/\A(?:::)?ActiveRecord::Migration\[[\d.]+\]\z/)

      nodes.none? do |node|
        case node
        when Prism::DefNode then node.name.to_s == name || node.name == :method_missing
        when Prism::CallNode then %i[include extend prepend define_method alias_method attr_reader attr_accessor delegate].include?(node.name)
        when Prism::AliasMethodNode then true
        else false
        end
      end
    end

    # The texts without the tests, which define nothing for the app's code
    # and name its methods in their titles.
    #: () -> Array[String]
    def own = @own ||= all.filter_map { |path, text| text unless path.match?(TESTS) }

    # Whether any text of the app defines the name or spells it as a value,
    # in whatever class. Code can load a file again, mix a module in, refine a
    # class, or define a method while it runs, and each of these spells the
    # name somewhere. A misspelled one stands at its call alone.
    # @rbs name: String
    #: (String) -> bool
    def spelled?(name)
      own.any? { |text| text.include?(name) && Trees.nodes(Trees.of(text).value).any? { spells?(_1, name) } } ||
        computed?(name)
    end

    # Whether a text may define the name out of parts.
    # @rbs name: String
    #: (String) -> bool
    def computed?(name) = made_of.any? { |front, back| (!front.empty? && name.start_with?(front)) || (!back.empty? && name.end_with?(back)) }

    # Whether code mixes a module that is not the app's own into something
    # while it runs, since no text of the app spells what that module brings.
    #: () -> bool
    def mixes_late?
      held = @mixes_late
      return held unless held.nil?

      names = own.flat_map { |text| text.scan(/^\s*module\s+(?:\w+::)*(\w+)/).flatten }.to_set
      @mixes_late = own.any? { |text| text.match?(MIXES) && late?(Trees.of(text).value, false, names) }
    end

    # late says whether the node is in a method. The boot ran the body of each
    # class.
    # @rbs node: Prism::Node
    # @rbs late: bool
    # @rbs names: Set[String]
    #: (Prism::Node, bool, Set[String]) -> bool
    def late?(node, late, names)
      case node
      when Prism::ClassNode, Prism::ModuleNode then late = false
      when Prism::DefNode then late = true
      when Prism::CallNode
        # A class or a module that the call makes is nobody else's.
        late = false if node.block && node.slice.match?(MADE)
        mixed = %i[include extend prepend extending].include?(node.name) && (late || !node.receiver.nil?) && !node.receiver&.slice.to_s.match?(MADE)
        return true if mixed && (node.arguments&.arguments || []).any? { |one| late_module?(one, node, names) }
      end
      node.compact_child_nodes.any? { late?(_1, late, names) }
    end

    # Whether the argument may be a module of a library: a constant that is
    # none of the app's, or a value that no constant shows.
    # @rbs one: Prism::Node
    # @rbs call: Prism::CallNode
    # @rbs names: Set[String]
    #: (Prism::Node, Prism::CallNode, Set[String]) -> bool
    def late_module?(one, call, names)
      case one
      when Prism::ConstantReadNode, Prism::ConstantPathNode then !names.include?(one.slice.split("::").last)
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::KeywordHashNode then false
      # A list and a string answer include and prepend too.
      else call.name == :extend || call.name == :extending || call.receiver.nil? || call.receiver&.slice.to_s.match?(/(?:\A|::)[A-Z]\w*[a-z]\w*\z|\Aself\z|class\z/) || false
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def spells?(node, name)
      case node
      when Prism::DefNode then node.name.to_s == name
      when Prism::SymbolNode then [name, name.delete_suffix("=")].include?(node.unescaped)
      when Prism::StringNode
        text = node.unescaped
        text == name || text.delete_prefix("@") == name.delete_suffix("=") || (text.include?(name) && text.match?(CODE))
      else false
      end
    end

    # What stands in front of and behind each part that a text computes, in
    # the texts that define methods by a name: `"#{kind}_label"`.
    #: () -> Array[[String, String]]
    def made_of
      @made_of ||= own.select { _1.match?(DEFINES) }.flat_map do |text|
        Trees.nodes(Trees.of(text).value).flat_map do |node|
          none = [] #: Array[[String, String]]
          next none unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

          node.parts.each_index.filter_map do |at| #$ [String, String]
            next unless node.parts.fetch(at).is_a?(Prism::EmbeddedStatementsNode)

            before = at.zero? ? nil : node.parts.fetch(at - 1)
            after = node.parts[at + 1]
            [before.is_a?(Prism::StringNode) ? before.unescaped[/\w*\z/].to_s : "", after.is_a?(Prism::StringNode) ? after.unescaped[/\A\w*[?!=]?/].to_s : ""]
          end
        end
      end
    end

    # A record answers each name that its query gave a value.
    # @rbs name: String
    #: (String) -> bool
    def selected?(name)
      word = name.delete_suffix("=").delete_suffix("?")
      as = /\bas\s+["'`\\]*#{Regexp.escape(word)}\b|\.as\(\s*[:"']#{Regexp.escape(word)}\b/i
      all.each_value.any? { _1.match?(as) }
    end

    # A column or an association that the model lacks. A migration knows
    # another schema, a key can name a table that the query joins, and a write
    # goes to any writer the model has, as `password=` is.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def no_attribute?(diagnostic)
      model = diagnostic.model.to_s
      name = diagnostic.name.to_s
      return false if DATABASE.match?(diagnostic.path) || template?(diagnostic.path)
      return false unless denied?(model, false, name) && denied?(model, false, "#{name}=")
      return false if @facts.models.any? { |one| one.table == name || one.table.to_s.split(".").last == name || one.associations.any? { _1.name == name } && one.name != model }

      text = @text.call(diagnostic.path) || ""
      return false if asks_of_process?(text, name)
      # A query over more than the table takes the columns of the others, and
      # a scope of any file may hold it.
      return false if all.each_value.any? { _1.match?(WIDER) } && (text.match?(WIDER) || @facts.models.any? { |one| one.attributes.any? { _1.name == name } })
      return false if all.each_value.any? { |one| one.include?(name) && Trees.nodes(Trees.of(one).value).any? { _1.is_a?(Prism::StringNode) && _1.unescaped.match?(/\b#{Regexp.escape(name)}\b/) } }
      # A column that the model leaves out is still in the table.
      return false if all.each_value.any? { |one| one.include?("ignored_columns") && one.match?(/\b#{Regexp.escape(name)}\b/) }

      # A key with a hash of its own names a table, or the alias of one that
      # the query joins twice.
      return false if Trees.nodes(Trees.of(text).value).any? { _1.is_a?(Prism::AssocNode) && _1.value.is_a?(Prism::HashNode) && _1.key.slice.delete(%(:"' )) == name }

      !selected?(name)
    end

    # A constant that no module of the process holds, that no text of the app
    # writes, in a file that requires nothing itself.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def no_constant?(diagnostic)
      name = diagnostic.message[CONSTANT, 1] or return false
      return false unless @facts.denials&.constants&.include?(name)
      return false if template?(diagnostic.path) || (@text.call(diagnostic.path) || "").match?(LOADS)

      # A gem of another environment may hold it.
      return false if (@text.call(diagnostic.path) || "").match?(PRESENCE)

      return false if all.each_value.any? { _1.match?(/\bconst_set\b|\bconst_missing\b|\bstub_const\b/) }

      # Another file that names it may bring it in, or ask whether it is
      # there, as an initializer or the Gemfile does.
      file = name.gsub(/([a-z\d])([A-Z])/, '\1[-_]?\2')
      all.none? { |path, one| one.match?(path == diagnostic.path ? /\b(?:class|module)\s+(?:\w+::)*#{name}\b|\b#{name}\s*(?:\|\|)?=(?![=~>])/ : /\b#{file}\b/i) }
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def nothing_found?(diagnostic)
      return false if template?(diagnostic.path)

      tree = Trees.of(@text.call(diagnostic.path) || "").value
      node, above = place(@text.call(diagnostic.path) || "", diagnostic)
      if node && diagnostic.message.match?(CALLED)
        return false unless node.is_a?(Prism::CallNode) && node.message_loc&.start_character_column == diagnostic.column

        above += [node]
        node = node.receiver
      end
      return false unless node
      value = bare(node) or return false
      scope = above.reverse.find { _1.is_a?(Prism::DefNode) } || tree
      # A condition or a block around the call may stand on the record.
      return false if above.drop(above.index { _1.equal?(scope) } || 0).any? { FORKS.include?(_1.class) || (_1.is_a?(Prism::BeginNode) && !_1.rescue_clause.nil?) }
      # What calls the method in this file may have asked, or made the record.
      return false if scope.is_a?(Prism::DefNode) && Trees.nodes(tree).any? { (_1.is_a?(Prism::CallNode) && _1.name == scope.name) || (_1.is_a?(Prism::SymbolNode) && _1.unescaped == scope.name.to_s) }

      case value
      when Prism::CallNode then lookup = value
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
        written = writes(scope, value.name, value.is_a?(Prism::LocalVariableReadNode) ? "LocalVariable" : "InstanceVariable")
        write = written.first
        return false unless written.one? && (write.is_a?(Prism::LocalVariableWriteNode) || write.is_a?(Prism::InstanceVariableWriteNode))
        # The first read is the one that nothing asked before.
        return false unless Trees.nodes(scope).select { _1.instance_of?(value.class) && (_ = _1).name == value.name }.min_by { _1.location.start_offset }.equal?(value)
        return false if value.is_a?(Prism::InstanceVariableReadNode) && asked?(tree, value.slice)

        lookup = bare(write.value)
      end
      return false unless lookup.is_a?(Prism::CallNode) && finds?(lookup) && !asked?(scope, value.slice)

      return !(@text.call(diagnostic.path) || "").match?(/\beof|\bARGF\b/) if lookup.receiver.nil?

      quiet?(scope, value) && once?(tree, lookup)
    end

    # Whether everything that runs in the scope ahead of the value is known to
    # write nothing, to leave nothing, and to check nothing. A row that a
    # method of any name wrote may be the one the lookup finds.
    # @rbs scope: Prism::Node
    # @rbs value: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def quiet?(scope, value)
      Trees.nodes(scope).all? do |node|
        next true if node.location.start_offset >= value.location.start_offset

        case node
        when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::XStringNode, Prism::InterpolatedXStringNode then false
        when Prism::CallNode
          # A call around the value runs after it.
          node.location.end_offset >= value.location.end_offset || ((QUIET.include?(node.name) || column?(node)) && !replaced?(node.name))
        else true
        end
      end
    end

    # Whether the call reads a column or an association of some model.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def column?(node)
      name = node.name.to_s
      !node.receiver.nil? && node.arguments.nil? && node.block.nil? && @facts.models.any? { |one| one.attributes.any? { _1.name == name } || one.associations.any? { _1.name == name } }
    end

    # Whether a def of the app has the name.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def replaced?(name) = all.each_value.any? { _1.match?(/\bdef\s+(?:\w+\.)?#{Regexp.escape(name.to_s)}(?![\w?!=])/) }

    # Whether the file names the class of the lookup nowhere else, since
    # another method of the file may ask it for the record first.
    # @rbs tree: Prism::Node
    # @rbs lookup: Prism::CallNode
    #: (Prism::Node, Prism::CallNode) -> bool
    def once?(tree, lookup)
      from = root(lookup)
      return false unless from.is_a?(Prism::ConstantReadNode) || from.is_a?(Prism::ConstantPathNode)

      last = from.slice.split("::").last
      Trees.nodes(tree).count { (_1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode)) && _1.slice.split("::").last == last } == 1
    end

    # What a chain of calls starts from.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def root(node)
      return root(bare(node.receiver)) if node.is_a?(Prism::CallNode) && node.receiver

      node
    end

    # Every node that gives a local or an instance variable of the name a
    # value.
    # @rbs scope: Prism::Node
    # @rbs name: Symbol
    # @rbs kind: String
    #: (Prism::Node, Symbol, String) -> Array[Prism::Node]
    def writes(scope, name, kind)
      written = /\APrism::(?:#{kind}\w*(?:Write|Target)|\w*Parameter)Node\z/
      Trees.nodes(scope).select { |node| written.match?(node.class.name.to_s) && node.respond_to?(:name) && (_ = node).name == name }
    end

    # Whether the call gives nil where nothing is there.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def finds?(node)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation?
      # A method of the app's own may give something else under these names.
      return false if replaced?(node.name)
      return node.name == :gets if node.receiver.nil?
      return true if node.name == :find_by

      from = bare(node.receiver)
      ONE_OF_WHERE.include?(node.name) && node.arguments.nil? && from.is_a?(Prism::CallNode) && from.name == :where
    end

    # Whether any line of the scope asks something of the value, in any form.
    # What it asks does not matter: a condition that says nothing of a nil
    # ends here too.
    # @rbs scope: Prism::Node
    # @rbs text: String
    #: (Prism::Node, String) -> bool
    def asked?(scope, text)
      Trees.nodes(scope).any? do |node|
        case node
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then node.predicate.slice.include?(text)
        when Prism::CaseNode, Prism::CaseMatchNode then node.predicate&.slice.to_s.include?(text)
        when Prism::AndNode, Prism::OrNode then node.left.slice.include?(text)
        when Prism::RescueNode, Prism::RescueModifierNode then rescues_nil?(node)
        when Prism::MatchRequiredNode, Prism::MatchPredicateNode then node.value.slice.include?(text)
        # What the value is handed to may raise where there is none.
        when Prism::CallNode then ((node.safe_navigation? || ASKS.include?(node.name)) && node.receiver&.slice.to_s.include?(text)) || (node.receiver.nil? || node.name.end_with?("!", "?")) && (node.arguments&.arguments || []).any? { bare(_1)&.slice == text }
        when Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode then node.name.to_s == text
        else false
        end
      end
    end

    # Whether the rescue is written for a call on nil. One that takes every
    # error, as a last line of an action does, says nothing of this value.
    # @rbs node: Prism::RescueNode | Prism::RescueModifierNode
    #: (Prism::RescueNode | Prism::RescueModifierNode) -> bool
    def rescues_nil?(node)
      return true if node.is_a?(Prism::RescueModifierNode)

      node.exceptions.any? { %w[NoMethodError NameError].include?(_1.slice.delete_prefix("::")) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def bare(node)
      return node unless node.is_a?(Prism::ParenthesesNode) && (body = node.body).is_a?(Prism::StatementsNode) && body.body.one?

      bare(body.body.first)
    end

    # @rbs above: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def in_block?(above) = above.any? { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) }

    # @rbs path: String
    #: (String) -> bool
    def template?(path) = !path.end_with?(".rb", ".rake", ".ru", "Rakefile", "Gemfile")

    # The call whose name stands at the finding, or else the first node that
    # starts there, with the nodes around it.
    # @rbs text: String
    # @rbs diagnostic: Diagnostic
    #: (String, Diagnostic) -> [Prism::Node?, Array[Prism::Node]]
    def place(text, diagnostic)
      found = around(Trees.of(text).value, [], diagnostic)
      found.find { |node, _| node.is_a?(Prism::CallNode) && name?(node, diagnostic) } || found.first || [nil, []]
    end

    # Each node at the finding with the nodes around it, the outer first.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Array[Prism::Node], Diagnostic) -> Array[[Prism::Node, Array[Prism::Node]]]
    def around(node, above, diagnostic)
      at = node.location
      return [] if at.start_line > diagnostic.line || at.end_line < diagnostic.line

      starts = at.start_line == diagnostic.line && at.start_character_column == diagnostic.column && !node.is_a?(Prism::StatementsNode) && !node.is_a?(Prism::ArgumentsNode)
      own = starts || (node.is_a?(Prism::CallNode) && name?(node, diagnostic)) ? [[node, above]] : [] #: Array[[Prism::Node, Array[Prism::Node]]]
      own + node.compact_child_nodes.flat_map { around(_1, above + [node], diagnostic) }
    end

    # @rbs node: Prism::CallNode
    # @rbs diagnostic: Diagnostic
    #: (Prism::CallNode, Diagnostic) -> bool
    def name?(node, diagnostic) = (at = node.message_loc) ? at.start_line == diagnostic.line && at.start_character_column == diagnostic.column : false
  end
end
