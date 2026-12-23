# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "prism"
require_relative "tree_digest"

module Sigfactory
  # Says what a call by a common name gives whoever answers it, as
  # `x.present?` gives true or false with nothing known of x. A name has a
  # type here where each body that may answer it gives that type whenever it
  # returns. Pure: a text in, the definitions of such names that do not show
  # the type out. It knows Prism and nothing of gems, files, or a checker.
  #
  # The proof is by induction on the calls that returned. A body shows the
  # type where each of its ends is a literal of it, a `super`, which another
  # body of the name answers, a raise, or a call by a name of the same list:
  # that call returned first. So a new name joins the list only with every
  # body of it read, and a form of an end that is not listed shows nothing.
  module UntypedAnswers
    BOOL = "bool" #: String
    STRING = "String" #: String
    INTEGER = "Integer" #: String

    # The names that every object answers, unless its class starts from
    # nothing or takes them away.
    OBJECT = %w[! != == equal? eql? nil? is_a? kind_of? instance_of? respond_to? frozen? present? blank? in?].freeze #: Array[String]
    # What a call by each name gives.
    GIVES = [*OBJECT, *%w[
      any? all? none? one? empty? include? exclude? start_with? end_with? match? key? zero? positive? negative? > >= < <=
    ]].to_h { [_1, BOOL] }.merge("to_s" => STRING, "to_i" => INTEGER).freeze #: Hash[String, String]

    # A definition of a name, or a place that may make one: gives is what an
    # end of it gives beside the type, `nil`, or why it shows no type.
    Definition = Data.define(
      :name,  #: String
      :owner, #: String
      :line,  #: Integer
      :gives, #: String?
      :nodes  #: Array[Prism::Node]
    )

    # What a library or Ruby itself may give a call by a name beside its
    # type. tops are the names at the top of the classes whose objects run
    # the body, and bare the names of OBJECT that a method_missing answers on
    # some object that has no method of the name. place is for a reader.
    Row = Data.define(
      :name,  #: String
      :owner, #: String
      :gives, #: String
      :place, #: String
      :tops,  #: Array[String]
      :bare   #: Array[String]
    )
    NIL = "nil" #: String
    # A body that gives something else and that was read: no value that an app
    # asks the name is of its class (verification/untyped_answers/review.rb).
    APART = "apart" #: String
    OTHER = "other" #: String

    MISSING = "method_missing" #: String
    # A class whose objects have few methods, or fewer than others.
    BARE = /\b(?:BasicObject|ProxyObject|BlankSlate|undef|undef_method|Delegator|DelegateClass)\b/ #: Regexp
    # What was read, in Ruby and in the bodies that a text does not settle.
    # verification/untyped_answers writes it.
    READ_FILE = File.expand_path("untyped_answers.json", File.dirname(__FILE__)) #: String
    # The names at the top whose objects any app meets with no word of them
    # in its own text: Ruby's core and Rails.
    ALWAYS = (%w[
      ActionCable ActionController ActionDispatch ActionMailbox ActionMailer ActionText ActionView AbstractController ActiveJob ActiveModel ActiveRecord ActiveStorage ActiveSupport Arel Mime Rails
      MountedHelpers DummyConfig
      ARGF Array BasicObject BigDecimal Class Comparable Complex Data Date DateTime Delegator Dir Encoding Enumerable Enumerator Exception FalseClass Fiber File FileTest Float Hash IO Integer Kernel MatchData Method
      Module NameError NilClass Numeric Object ObjectSpace Proc Process Ractor Random Range Rational Regexp Set SimpleDelegator String Struct Symbol Thread Time TrueClass UnboundMethod UncaughtThrowError
    ] + [""]).to_set.freeze #: Set[String]
    LITERALS = {
      BOOL => [Prism::TrueNode, Prism::FalseNode, Prism::MatchPredicateNode],
      STRING => [Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::SourceFileNode],
      INTEGER => [Prism::IntegerNode, Prism::SourceLineNode]
    }.freeze #: Hash[String, Array[untyped]]
    READERS = %w[attr attr_reader attr_accessor attr_internal attr_internal_reader attr_internal_accessor mattr_reader mattr_accessor cattr_reader cattr_accessor class_attribute thread_mattr_accessor thread_cattr_accessor config_accessor].freeze #: Array[String]
    DELEGATES = %w[delegate def_delegators def_instance_delegators instance_delegate].freeze #: Array[String]
    RENAMES = %w[def_delegator def_instance_delegator].freeze #: Array[String]
    DEFINERS = %w[define_method define_singleton_method redefine_method silence_redefinition_of_method].freeze #: Array[String]
    EVALS = %w[class_eval module_eval instance_eval eval class_exec module_exec].freeze #: Array[String]

    WORDS = /(?:def|alias|undef)\b|#{Regexp.union(*READERS, *DELEGATES, *RENAMES, *DEFINERS, *EVALS, "alias_method", "BasicObject")}/ #: Regexp

    OPERATORS = GIVES.keys.grep(/\A\W+\z/).freeze #: Array[String]
    # What a text holds that defines one of the names under the name itself,
    # and what it holds that names one where a call may make a method of it.
    # Most texts hold neither, and are not parsed.
    DEFINED = /\bdef\s+(?:[\w:]+\.)?(?:#{Regexp.union(MISSING, *GIVES.keys)})(?![\w?!=~<>])/ #: Regexp
    HANDED = /(?::|["']|%[wWiI]\S[^\])}]*?|\balias\s+(?:\S+\s+)?)#{Regexp.union(OPERATORS)}(?![=~<>])|(?<![.\w])#{Regexp.union(GIVES.keys - OPERATORS)}(?![\w?!=])/ #: Regexp

    #: (String) -> bool
    def self.opens?(text) = text.match?(DEFINED) || (text.match?(WORDS) && text.match?(HANDED))

    # Each definition in a text of a listed name that does not show the type,
    # with nil among what it gives, and every method_missing that does more
    # than call super or hand its own name on.
    #: (String) -> Array[Definition]
    def self.open(text)
      return [] unless opens?(text)

      found = [] #: Array[Definition]
      walk(Prism.parse(text).value, [], text, found)
      found.uniq { [_1.name, _1.owner, _1.gives, _1.nodes.map(&:node_id)] }
    end

    # The name at the top of an owner, as `Vips` of `Vips::Image`.
    #: (String) -> String
    def self.top(owner) = owner.delete_prefix("::")[/\A[A-Z]\w*/].to_s

    #: (String) -> bool
    def self.always?(owner) = ALWAYS.include?(top(owner))

    # @rbs self.@read: Hash[String, Hash[String, untyped]]?

    # What was read: `native`, by name and owner, and `bodies`.
    #: () -> Hash[String, Hash[String, untyped]]
    def self.read = @read ||= JSON.parse(File.read(READ_FILE, encoding: "UTF-8"))

    # What a definition of a library gives beside the type: nil where the
    # body was read and gives the type alone.
    #: (Definition, String) -> String?
    def self.verdict(found, text)
      body = read.fetch("bodies")["#{found.name} #{found.owner}"]
      return found.gives == NIL && found.name != MISSING ? NIL : OTHER unless body && body.fetch("digests").include?(digest(found, text))

      body.fetch("gives") == "type" ? nil : body.fetch("gives")
    end

    # What a method of a name that is not written in Ruby gives beside the
    # type, by its owner: nil where it was called and gave the type alone.
    # The answer holds for the method that was called, by the name it had
    # first (`said`), as `inspect` for the to_s of an Array.
    #: (String, String, String) -> String?
    def self.native(name, owner, said)
      gives, *firsts = read.fetch("native")[name]&.fetch(owner, nil).to_s.split(" ")
      return OTHER if gives.nil? || !(said == name || firsts.include?(said))

      gives == "type" ? nil : gives
    end

    # The digest of the bodies of a definition, by which a review of them
    # stands, or nil for syntax that the digest does not know.
    #: (Definition, String) -> String?
    def self.digest(found, text)
      Digest::SHA256.hexdigest(found.nodes.map { TreeDigest.of(_1, text.encoding) }.join)
    rescue TreeDigest::Unknown
      nil
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs text: String
    # @rbs found: Array[Definition]
    #: (Prism::Node, Array[String], String, Array[Definition]) -> void
    def self.walk(node, nesting, text, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        nesting += [node.constant_path.slice]
      when Prism::DefNode
        name = node.name.to_s
        if name == MISSING || GIVES.key?(name)
          note(found, name, nesting, [node], exits(node, GIVES.fetch(name, ""), text))
        end
      when Prism::AliasMethodNode
        renamed(found, spelled(node.new_name), spelled(node.old_name), nesting, node)
      when Prism::CallNode
        called(found, node, nesting, text)
        opened = node.name == :refine ? node.arguments&.arguments&.first : node.receiver
        nesting = [opened.slice] if %i[class_eval class_exec module_eval module_exec refine].include?(node.name) && (opened.is_a?(Prism::ConstantReadNode) || opened.is_a?(Prism::ConstantPathNode))
      end
      node.compact_child_nodes.each { walk(_1, nesting, text, found) }
    end
    private_class_method :walk

    #: (Array[Definition], String, Array[String], Array[Prism::Node], String?) -> void
    def self.note(found, name, nesting, nodes, gives)
      found << Definition.new(name:, owner: nesting.join("::").sub(/\A.*::::/, "").delete_prefix("::"), line: nodes.fetch(0).location.start_line, gives:, nodes:) if gives
    end
    private_class_method :note

    #: (Array[Definition], String?, String?, Array[String], Prism::Node) -> void
    def self.renamed(found, made, old, nesting, node)
      return unless made && GIVES.key?(made) && (old.nil? || GIVES[old] != GIVES.fetch(made))

      note(found, made, nesting, [node], "another name for #{old || "a computed one"}")
    end
    private_class_method :renamed

    # @rbs found: Array[Definition]
    # @rbs node: Prism::CallNode
    # @rbs nesting: Array[String]
    # @rbs text: String
    #: (Array[Definition], Prism::CallNode, Array[String], String) -> void
    def self.called(found, node, nesting, text)
      name = node.name.to_s
      given = node.arguments&.arguments || []
      names = given.map { spelled(_1) }
      if name == "alias_method" then renamed(found, names[0], names[1], nesting, node) if names[0]
      elsif RENAMES.include?(name) then renamed(found, names[2] || names[1], names[1], nesting, node)
      elsif DELEGATES.include?(name)
        names.compact.each { note(found, _1, nesting, [node], "nil") if GIVES.key?(_1) && node.slice.include?("allow_nil") }
      elsif READERS.include?(name) || (DEFINERS.include?(name) && names[0])
        (DEFINERS.include?(name) ? names.first(1) : names).compact.each { note(found, _1, nesting, [node], made(node, _1, text)) if GIVES.key?(_1) }
      end
      code = EVALS.include?(name) && given.first ? given.first : nil #: Prism::Node?
      if code
        said = spelled(code)
        if said then found.concat(open(said.scrub).map { _1.with(owner: nesting.join("::"), line: node.location.start_line) })
        elsif code.is_a?(Prism::InterpolatedStringNode) && code.slice.match?(/\b(?:def|alias)\s+(?:self\.)?\S*\#\{|\bdef_method/) then computed = true
        end
      end
      computed ||= [*DEFINERS, "alias_method"].include?(name) && given.first && names[0].nil?
      return unless computed

      candidates(text).each { |word, list| note(found, word, nesting, [node, list].compact, code ? "may be made by #{name}" : made(node, word, text)&.then { "may be made by #{name}: #{_1}" }) }
    end
    private_class_method :called

    # What a call that makes a method with a block gives by the name: nil
    # where each end of the block shows the type.
    #: (Prism::CallNode, String, String) -> String?
    def self.made(node, name, text)
      block = node.block
      return "made by #{node.name}" unless block.is_a?(Prism::BlockNode) && DEFINERS.include?(node.name.to_s)

      type = GIVES.fetch(name)
      given = [*ends(block.body), *returned(block.body), *nexts(block.body)].map { shown(_1, type, text) }.uniq
      given.find { !_1.nil? && _1 != "nil" } || (given.include?("nil") ? "nil" : nil)
    end

    # The listed names that a text writes as a symbol, or as a string in a
    # list, with the list: a call that makes a method under a name it
    # computes may take one of them.
    #: (String) -> Array[[String, Prism::Node?]]
    def self.candidates(text)
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      found = [] #: Array[[String, Prism::Node?]]
      nodes.each do |node|
        # `&:any?` calls the method and hands no name on.
        nodes.concat(node.compact_child_nodes) unless node.is_a?(Prism::BlockArgumentNode)
        if node.is_a?(Prism::ArrayNode) then node.elements.each { |element| (said = spelled(element)) && GIVES.key?(said) && found << [said, node] }
        elsif node.is_a?(Prism::SymbolNode) && GIVES.key?(node.unescaped) then found << [node.unescaped, nil]
        end
      end
      found.sort_by { |_, list| list ? 0 : 1 }.uniq(&:first)
    end
    private_class_method :candidates

    #: (Prism::Node?) -> String?
    def self.spelled(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end
    private_class_method :spelled

    # What a def gives beside the type: nil where it gives nothing else, "nil",
    # or the text of an end that shows no type.
    #: (Prism::DefNode, String, String) -> String?
    def self.exits(node, type, text)
      given = [*ends(node.body), *returned(node.body)].map { node.name.to_s == MISSING && handed?(_1, node) ? nil : shown(_1, type, text) }.uniq
      given.find { !_1.nil? && _1 != "nil" } || (given.include?("nil") ? "nil" : nil)
    end

    # Whether an end of method_missing calls the method that was asked for on
    # another object, which gives what that body gives.
    #: (Prism::Node?, Prism::DefNode) -> bool
    def self.handed?(node, missing)
      return false unless node.is_a?(Prism::CallNode) && %i[send __send__ public_send].include?(node.name) && !node.safe_navigation?

      first = node.arguments&.arguments&.first
      asked = missing.parameters&.requireds&.first
      return asked.nil? if first.is_a?(Prism::ForwardingArgumentsNode)

      first.is_a?(Prism::LocalVariableReadNode) && asked.is_a?(Prism::RequiredParameterNode) && first.name == asked.name && !(node.block.is_a?(Prism::BlockNode) && breaks?(node.block)) &&
        !written?(missing.body, asked.name)
    end
    private_class_method :handed?

    #: (Prism::Node?, Symbol) -> bool
    def self.written?(node, name)
      return false if node.nil?

      (node.class.name.to_s.match?(/LocalVariable\w*(?:Write|Target)Node\z/) && (_ = node).name == name) || node.compact_child_nodes.any? { written?(_1, name) }
    end
    private_class_method :written?

    #: (Prism::Node?, String, String) -> String?
    def self.shown(node, type, text)
      return "nil" if node.nil? || node.is_a?(Prism::NilNode)
      return nil if (LITERALS[type] || []).include?(node.class)

      case node
      when Prism::WhileNode, Prism::UntilNode then return breaks?(node) ? node.slice : "nil"
      when Prism::SuperNode, Prism::ForwardingSuperNode then return breaks?(node) ? node.slice : nil
      when Prism::CallNode
        name = node.name.to_s
        return nil if node.receiver.nil? && %w[raise fail].include?(name) && !text.match?(/def (?:self\.)?(?:raise|fail)\b/)
        return node.safe_navigation? ? "nil" : nil if GIVES[name] == type && !(node.block.is_a?(Prism::BlockNode) && breaks?(node.block))
        return nil if type == STRING && string?(node, text)
      end
      node.slice
    end
    private_class_method :shown

    # The methods of String that give a String, or raise, with any arguments.
    STRINGS = %w[+ * % << concat strip lstrip rstrip chomp chop upcase downcase capitalize swapcase tr tr_s delete squeeze delete_prefix delete_suffix center ljust rjust encode force_encoding scrub b dup clone freeze itself reverse +@ -@ to_str inspect dump prepend insert replace].freeze #: Array[String]

    # Whether an expression gives a String whenever it gives something: a
    # literal, a call by `to_s`, a list written here that is joined, or a
    # method of String on one of these.
    #: (Prism::Node?, String) -> bool
    def self.string?(node, text)
      return true if LITERALS.fetch(STRING).include?(node.class)
      return node.body.is_a?(Prism::StatementsNode) && node.body.body.one? && string?(node.body.body.fetch(0), text) if node.is_a?(Prism::ParenthesesNode)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && !(node.block.is_a?(Prism::BlockNode) && breaks?(node.block))

      name = node.name.to_s
      return %w[format sprintf].include?(name) && !text.match?(/def (?:self\.)?#{name}\b|[:"']#{name}\b/) if node.receiver.nil?
      return true if name == "to_s"
      return true if name == "join" && node.receiver.is_a?(Prism::ArrayNode)
      # With no block and one argument, these give an Enumerator.
      return string?(node.receiver, text) && (!node.block.nil? || node.arguments&.arguments&.size == 2) if %w[sub gsub].include?(name)

      STRINGS.include?(name) && string?(node.receiver, text)
    end
    private_class_method :string?

    #: (Prism::Node) -> bool
    def self.breaks?(node) = node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { breaks?(_1) }
    private_class_method :breaks?

    # The expressions that a body may end with, nil for one that gives nil by
    # having none.
    #: (Prism::Node?) -> Array[Prism::Node?]
    def self.ends(node)
      case node
      when nil then [nil]
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ElseNode, Prism::WhenNode, Prism::InNode then ends(node.statements)
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      when Prism::CaseNode then node.conditions.flat_map { ends(_1) } + ends(node.else_clause)
      when Prism::CaseMatchNode then node.conditions.flat_map { ends(_1) } + (node.else_clause ? ends(node.else_clause) : [])
      when Prism::BeginNode
        ends(node.else_clause || node.statements) + (node.rescue_clause ? ends(node.rescue_clause) : [])
      when Prism::RescueNode then ends(node.statements) + (node.subsequent ? ends(node.subsequent) : [])
      when Prism::RescueModifierNode then ends(node.expression) + ends(node.rescue_expression)
      when Prism::OrNode then ends(node.left) + ends(node.right)
      # The left side is the value only where it is false or nil.
      when Prism::AndNode then ends(node.left).map { literal?(_1) ? _1 : nil } + ends(node.right)
      when Prism::ReturnNode, Prism::NextNode, Prism::RetryNode, Prism::RedoNode then []
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ClassVariableWriteNode, Prism::GlobalVariableWriteNode, Prism::ConstantWriteNode then ends(node.value)
      else [node]
      end
    end
    private_class_method :ends

    # Whether an end on the left of `&&` is never nil.
    #: (Prism::Node?) -> bool
    def self.literal?(node)
      LITERALS.fetch(BOOL).include?(node.class) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) || (node.is_a?(Prism::CallNode) && !node.safe_navigation? && GIVES[node.name.to_s] == BOOL && !(node.block && breaks?(node.block)))
    end
    private_class_method :literal?

    # What each `next` of a block itself gives.
    #: (Prism::Node?) -> Array[Prism::Node?]
    def self.nexts(node)
      return [] if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::BlockNode)

      own = [] #: Array[Prism::Node?]
      if node.is_a?(Prism::NextNode)
        given = node.arguments&.arguments || []
        own = given.size > 1 ? [node.arguments] : ends(given.first)
      end
      own + node.compact_child_nodes.flat_map { nexts(_1) }
    end
    private_class_method :nexts

    # What each `return` of the def itself gives.
    #: (Prism::Node?) -> Array[Prism::Node?]
    def self.returned(node)
      return [] if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)

      own = [] #: Array[Prism::Node?]
      if node.is_a?(Prism::ReturnNode)
        given = node.arguments&.arguments || []
        own = given.size > 1 ? [node.arguments] : ends(given.first)
      end
      own + node.compact_child_nodes.flat_map { returned(_1) }
    end
    private_class_method :returned
  end
end
