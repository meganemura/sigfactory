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
  # - The text settles it: an argument too many, a deprecated method, a file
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
    # Methods of a class that make a record or say that one is there.
    KNOWS = /\A(?:exists\?|any\?|none\?|one\?|many\?|count|size|empty\?|present\?|blank\?|pluck|ids|(?:find_or_)?(?:create|insert|upsert)(?:_by|_all)?!?|import!?)\z/ #: Regexp
    # Questions of the code whether something is there in this process.
    PRESENCE = /\bdefined\?|\brespond_to\?|_defined\?|\binstance_methods\b|\bRails\.env\b|VERSION\b|\bENV\b/ #: Regexp
    # A query over more than the table of its model.
    WIDER = /\.(?:from|with|with_recursive)\b|\bjoins\(?\s*["'<]/ #: Regexp
    # What may give one object a method that its class does not have.
    LENT = /\.extend\b|\bsingleton_class\b|\binstance_eval\b|\binstance_exec\b|\bdefine_singleton_method\b|\bdef\s+(?!self\b)[a-z_]\w*\.\w/ #: Regexp

    # @rbs @facts: Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @text: ^(String) -> String?
    # @rbs @all: Hash[String, String]?
    # @rbs @lent: Set[String]?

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
      @lent = nil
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
      when "Ruby::UnexpectedPositionalArgument" then "arguments" if too_many?(diagnostic)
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
      return if may_be_lent?(name) || selected?(name)

      text = @text.call(diagnostic.path) or return
      return if asks_of_process?(text, name)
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

    # Whether a module of the app has the method, or code gives it to one
    # object, while some text gives single objects methods.
    # @rbs name: String
    #: (String) -> bool
    def may_be_lent?(name)
      lent = @lent ||= begin
        found = Set.new #: Set[String]
        if all.each_value.any? { _1.match?(LENT) }
          all.each_value do |text|
            next unless text.match?(/\bmodule\b|\bdef\s+\w+\.|define_singleton_method|instance_e/)

            lend(Trees.of(text).value, false, found)
          end
        end
        found
      end
      lent.include?(name)
    end

    # The methods that a module's body, or a block that may run on one
    # object, defines.
    # @rbs node: Prism::Node
    # @rbs shared: bool
    # @rbs found: Set[String]
    #: (Prism::Node, bool, Set[String]) -> void
    def lend(node, shared, found)
      case node
      when Prism::ModuleNode, Prism::BlockNode then shared = true
      when Prism::ClassNode then shared = false
      when Prism::DefNode then found << node.name.to_s if shared || (node.receiver && !node.receiver.is_a?(Prism::SelfNode))
      when Prism::CallNode
        if shared || node.name == :define_singleton_method
          (node.arguments&.arguments || []).each { found << _1.unescaped.delete_suffix("=") if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) } if node.receiver.nil? || node.name == :define_singleton_method
        end
      end
      node.compact_child_nodes.each { lend(_1, shared, found) }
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
      return false if text.match?(WIDER) || asks_of_process?(text, name)
      # A column that the model leaves out is still in the table.
      return false if all.each_value.any? { |one| one.include?("ignored_columns") && one.match?(/\b#{Regexp.escape(name)}\b/) }

      !selected?(name)
    end

    # A constant that no module of the process holds, that no text of the app
    # writes, in a file that requires nothing itself.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def no_constant?(diagnostic)
      name = diagnostic.message[CONSTANT, 1] or return false
      return false unless @facts.denials&.constants&.include?(name)
      return false if template?(diagnostic.path) || (@text.call(diagnostic.path) || "").match?(/^\s*(?:require|load|autoload)\b/)

      # A gem of another environment may hold it.
      return false if asks_of_process?(@text.call(diagnostic.path) || "", name)

      written = /\b(?:class|module)\s+(?:\w+::)*#{name}\b|\b#{name}\s*(?:\|\|)?=(?![=~>])|\bconst_set\b|\bconst_missing\b|\bstub_const\b/
      all.each_value.none? { _1.match?(written) }
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def too_many?(diagnostic)
      return false if template?(diagnostic.path)

      node, above = place(@text.call(diagnostic.path) || "", diagnostic)
      return false unless node

      call = above.reverse.find { _1.is_a?(Prism::CallNode) && _1.arguments } #: Prism::CallNode?
      return false if call.nil? || call.arguments&.arguments&.any?(Prism::SplatNode)

      !(call.receiver.nil? && in_block?(above))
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
      value = bare(node)
      scope = above.reverse.find { _1.is_a?(Prism::DefNode) } || tree
      case value
      when Prism::CallNode then finds?(value) && !asked?(scope, value.slice) && !known?(scope, value)
      when Prism::LocalVariableReadNode
        written = writes(scope, value.name, "LocalVariable")
        !asked?(scope, value.slice) && finds_all?(written, one: true) && written.none? { known?(scope, _1) }
      # Another method can ask, so the whole file must ask nothing.
      when Prism::InstanceVariableReadNode
        written = writes(tree, value.name, "InstanceVariable")
        !asked?(tree, value.slice) && finds_all?(written, one: false) && written.none? { known?(tree, _1) }
      else false
      end
    end

    # Whether the scope makes a record of the class that the value was looked
    # up in, or asks whether there is one, since the lookup may stand on that.
    # @rbs scope: Prism::Node
    # @rbs found: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def known?(scope, found)
      call = found.is_a?(Prism::CallNode) ? found : bare((_ = found).value)
      from = root(call)
      Trees.nodes(scope).any? { |node| node.is_a?(Prism::CallNode) && KNOWS.match?(node.name.to_s) && root(node) == from }
    end

    # What a chain of calls starts from.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def root(node)
      return root(bare(node.receiver)) if node.is_a?(Prism::CallNode) && node.receiver

      node&.slice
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

    # @rbs writes: Array[Prism::Node]
    # @rbs one: bool
    #: (Array[Prism::Node], one: bool) -> bool
    def finds_all?(writes, one:)
      return false if writes.empty? || (one && writes.size > 1)

      writes.all? { |node| (node.is_a?(Prism::LocalVariableWriteNode) || node.is_a?(Prism::InstanceVariableWriteNode)) && (value = bare(node.value)) && finds?(value) }
    end

    # Whether the call gives nil where nothing is there.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def finds?(node)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation?
      # A method of the app's own may give something else under these names.
      return false if all.each_value.any? { _1.match?(/\bdef\s+(?:\w+\.)?#{Regexp.escape(node.name.to_s)}(?![\w?!=])/) }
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
