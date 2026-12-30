# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "diagnosis"
require_relative "facts"
require_relative "names/late_methods"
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
  #
  # Every other finding is not confirmed: it may be right, and `check` lists
  # it apart. It lists what confirms and never what is false, so a form that
  # nobody thought of ends on the careful side. A nil is never confirmed: a
  # call on what `find_by` gave with no test around it was tried and refused,
  # since a check in another class, or a row that every install has, makes it
  # right, and no text of the method says so. Add a rule only with the count
  # of false findings it lets through on real apps, which has to be 0. A
  # column that may be NULL was tried and refused: 2 of 25 such findings were
  # false and 12 nobody could decide.
  #
  # It is pure: a diagnostic, the texts, and the facts in, a word for the
  # evidence out. It knows Prism and nothing of the checker or files.
  class Confirmed
    MISSING = /\AType `(singleton\()?::([\w:]+)\)?` does not have method `([^`]+)`/ #: Regexp
    CONSTANT = /\ACannot find the declaration of constant: `(\w+)`/ #: Regexp
    # Types whose methods the booted process alone does not settle: those of
    # the libraries that build a class or an object as the code runs.
    STRANGE = /\A(?:Object|BasicObject|Class|Module|Kernel|Sigfactory|ActionView|RSpec|Capybara|FactoryBot|Rake|Minitest|ActionDispatch|ActionMailer::Base|ActiveSupport::TestCase)(?:::|\z)/ #: Regexp
    # The app is booted without its tests, so it does not say what a test
    # library adds.
    TESTS = %r{\A(?:test|spec|features)/} #: Regexp
    # Rails copies these files, with ERB in them, and never loads one.
    COPIED = %r{(?:\A|/)generators/(?:.*/)?templates/} #: Regexp
    ROUTES = %r{\Aconfig/routes(?:\.rb\z|/)} #: Regexp
    DATABASE = %r{\Adb/} #: Regexp
    MIGRATION = "ActiveRecord::Migration" #: String
    # Questions of the code whether something is there in this process.
    PRESENCE = /\bdefined\?|\brespond_to\?|_defined\?|\binstance_methods\b|\bRails\.env\b|VERSION\b|\bENV\b|\bRUBY_[A-Z]|\bwin_platform\?/ #: Regexp
    # A query over more than the table of its model.
    WIDER = /(?<!\w)(?:from|with|with_recursive)[ (]|\bjoins\(?\s*["'<]/ #: Regexp
    # Where a query gives a value a name that no text spells.
    UNNAMED = /\bas\s+["'`\\]*#\{[^}]*\}(?!\w)|\.as\(\s*(?![\s:"'])/i #: Regexp
    CODE = /\bdef\b|\battr_|\balias|\bdefine_/ #: Regexp
    VIEWS = /\b(?:append|prepend)_view_paths?\b|\bview_paths?\b|\blookup_context\.prefixes\b|\bpaths\[["']app\/views/ #: Regexp
    # How a controller finds the method of an action.
    ACTIONS = /\bActionNotFound\b|\bdef\s+(?:method_for_action|action_missing|action_methods|process(?:_action)?|available_action\?|_find_action_name|action_method\?)/ #: Regexp
    CONDITIONAL_GEMS = /^\s*(?:if|unless|case|install_if|eval_gemfile|eval|instance_eval)\b|^\s*gem\b[^#\n]*\s(?:if|unless|\?)\s/ #: Regexp
    LOADS = /^\s*(?:require\w*|load|autoload|using)\b/ #: Regexp

    # @rbs @facts: Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @data: ^() -> Array[String]
    # @rbs @words: Array[String]?
    # @rbs @text: ^(String) -> String?
    # @rbs @all: Hash[String, String]?
    # @rbs @made_of: Array[[String, String]]?
    # @rbs @own: Array[String]?
    # @rbs @late: bool?

    # texts gives every text of the app, and is asked for only where a
    # finding needs it. data gives the text of each file that is no Ruby, as
    # a query in a `.sql` file or the keys of a `.yml` one.
    # @rbs facts: Facts
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs data: ^() -> Array[String]
    # @rbs &text: (String) -> String?
    #: (Facts, ^() -> Hash[String, String], ^() -> Array[String]) { (String) -> String? } -> void
    def initialize(facts, texts, data, &text)
      @facts = facts
      @texts = texts
      @data = data
      @words = nil
      @text = text
      @all = nil
      @made_of = nil
      @own = nil
      @late = nil
    end

    # What confirms the finding, nil where nothing does.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String?
    def by(diagnostic)
      return "signature" if diagnostic.id.start_with?("RBS::") || diagnostic.id == "Sigfactory::FalseSignature"
      # It says what the checker did not read, and a run that passed over it
      # without a word would look like a check of the whole app.
      return ("not_checked" unless diagnostic.path.match?(COPIED)) if diagnostic.id == "Sigfactory::NotChecked"
      return if diagnostic.path.match?(TESTS) || diagnostic.path.match?(COPIED) || diagnostic.line.zero?

      case diagnostic.kind
      when "missing_column", "missing_association" then return ("no_attribute" if no_attribute?(diagnostic))
      when nil then nil
      else return
      end

      case diagnostic.id
      when "Ruby::SyntaxError" then "syntax" unless Prism.parse_success?(@text.call(diagnostic.path) || "")
      when "Ruby::DeprecatedReference" then "deprecated"
      when "Ruby::UnknownConstant" then "no_constant" if no_constant?(diagnostic)
      when /\ARuby::/ then no_method(diagnostic) unless diagnostic.message.match?(/\bnil\b/)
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
      # A library may give the name in a file that nothing here has loaded, or
      # from a module that a script or a task mixes in.
      return unless @facts.denials&.unwritten?(name)
      return if spelled?(name) || selected?(name) || late?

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
      # Another environment may define the action.
      return true if own.any? { |text| text.match?(PRESENCE) && text.match?(/\bdef\s+#{Regexp.escape(name)}\b/) && text.include?("#{type.split("::").last}") }

      # The facts hold the templates of the app's own folders alone.
      return true if own.any? { _1.match?(VIEWS) } || all.any? { |path, text| text.match?(ACTIONS) && (path.include?("controllers/") || text.include?("Controller")) }

      above = [type] #: Array[String]
      while (up = @facts.namespaces.find { _1.name == above.last }&.superclass) && !above.include?(up)
        above << up
      end
      # Code can name other folders, or a controller can stand below one of a
      # library, and then a template of any folder may be the one.
      known = %w[ActionController::Base ActionController::API].include?(above.last) &&
              all.each_value.none? { _1.match?(/(?:\bdef\s+(?:self\.)?|:)(?:local_prefixes|_prefixes|controller_path)\b/) }
      # An engine brings folders of its own, which the process knows. One in
      # the app's repository may have gained a file since.
      return true if @facts.denials&.rendered?(type, name)

      folders = above.map { |one| one.delete_suffix("Controller").gsub("::", "/").delete("_").downcase }
      (@facts.templates.map(&:path) | all.keys).any? { |path| File.basename(path).start_with?("#{name}.") && template?(path) && (!known || folders.any? { File.dirname(path).delete("_").end_with?("/#{_1}") }) }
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
          when Prism::BeginNode then node.slice.include?(name) && !(clause = node.rescue_clause).nil? && takes_name_error?(clause)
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
    # in whatever class, or holds it as a word of a string, as SQL that gives
    # a record the value and code in a string do. Code can load a file again, mix a module in, refine a
    # class, or define a method while it runs, and each of these spells the
    # name somewhere. A misspelled one stands at its call alone.
    # @rbs name: String
    #: (String) -> bool
    def spelled?(name)
      own.any? { |text| text.include?(name) && Trees.nodes(Trees.of(text).value).any? { spells?(_1, name) } } ||
        computed?(name) || told?(name)
    end

    # Whether a file that is no Ruby holds the name as a word.
    # @rbs name: String
    #: (String) -> bool
    def told?(name)
      word = name.sub(/[?!=]\z/, "")
      (@words ||= @data.call).any? { |text| text.include?(word) && text.match?(/\b#{Regexp.escape(word)}\b/) }
    end

    # Whether a text may define the name out of parts. A mark alone is none: the
    # word in front of it stands in a text, or comes from data (LateMethods).
    # @rbs name: String
    #: (String) -> bool
    def computed?(name) = made_of.any? { |front, back| (front.match?(/[a-z]/i) && name.start_with?(front)) || (back.match?(/[a-z]/i) && name.end_with?(back)) }

    # Whether code may give an object a method that no text spells.
    #: () -> bool
    def late?
      held = @late
      return held unless held.nil?

      @late = LateMethods.new(own).any?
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
        text == name || text.delete_prefix("@") == name.delete_suffix("=") || (text.include?(word = name.sub(/[?!=]\z/, "")) && text.match?(/\b#{Regexp.escape(word)}\b/))
      else false
      end
    end

    # What stands in front of and behind each part that a text computes, as in
    # `"#{kind}_label"`: such a name can define a method, or be the one that a
    # query gives a value.
    #: () -> Array[[String, String]]
    def made_of
      @made_of ||= own.flat_map do |text|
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
      all.each_value.any? { _1.match?(as) || _1.match?(UNNAMED) }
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
    # writes, in a file that requires nothing itself. One behind a module may be
    # made by it when it is named, as some clients make a class for each error.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def no_constant?(diagnostic)
      name = diagnostic.message[CONSTANT, 1] or return false
      return false unless @facts.denials&.constants&.include?(name)
      return false if template?(diagnostic.path) || (@text.call(diagnostic.path) || "").match?(LOADS)

      # A gem that the Gemfile names under a condition may hold it.
      return false if (@text.call("Gemfile") || "").match?(CONDITIONAL_GEMS)
      text = @text.call(diagnostic.path) || ""
      return false if text.match?(PRESENCE) || asks_of_process?(text, name)
      return false if text.match?(/::\s*#{name}\b/)

      return false if all.each_value.any? { _1.match?(/\bconst_set\b|\bconst_missing\b|\bstub_const\b/) }

      # Another file that names it may bring it in, or ask whether it is
      # there, as an initializer or the Gemfile does.
      file = name.gsub(/([a-z\d])([A-Z])/, '\1[-_]?\2')
      return false if all.any? { |path, one| path != diagnostic.path && one.match?(/(?<![a-z])#{file}/i) }

      Trees.nodes(Trees.of(@text.call(diagnostic.path) || "").value).none? do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode then node.constant_path.slice.include?(name)
        else node.class.name.to_s.match?(/Constant\w*(?:Write|Target)Node\z/) && node.slice.include?(name)
        end
      end
    end

    # Whether a rescue, or one after it, takes the error that a missing name
    # raises. Code may ask that way whether a library is there.
    # @rbs clause: Prism::RescueNode
    #: (Prism::RescueNode) -> bool
    def takes_name_error?(clause)
      return true if clause.exceptions.empty? || clause.exceptions.any? { _1.is_a?(Prism::SplatNode) || %w[NoMethodError NameError StandardError Exception].include?(_1.slice.delete_prefix("::")) }

      following = clause.subsequent
      !following.nil? && takes_name_error?(following)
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
