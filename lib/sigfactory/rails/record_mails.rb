# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # The call by which a record of Devise sends one of its own mails, as
  # Devise's README writes it: `devise_mailer.send(notification, self, *args)`.
  # The name is computed, so the call may run any method of the mailer's
  # class. But the first value it hands over is the record. Each method of
  # Ruby's own that defines a method, runs code, or loads a file takes a name,
  # a text, a path, or a module there, and raises for an object that is none
  # of them. So the call runs no such method, and what a macro of Rails makes
  # with the record it makes on the mailer's class.
  #
  # It is pure: the texts in, those calls and what may change their receiver
  # out. The caller knows from the booted app which class `devise_mailer`
  # gives and that no record stands for a text. It knows Prism and nothing of
  # files, Devise's code, or Steep.
  module RecordMails
    # Devise's method that gives the mailer's class, as the shipped contract
    # on it names it, and the values the booted app gives beside it.
    RECEIVER = "Devise::Models::Authenticatable#devise_mailer" #: String
    EXPANSION = "devise_mailers" #: String

    # The macro that names a method of the views, as the contract on it does.
    HELPER = "AbstractController::Helpers::ClassMethods#helper_method" #: String

    # The methods by which Ruby takes an object for a text, a name, or a path.
    STANDS_FOR_TEXT = %w[to_str to_sym to_path].freeze #: Array[String]

    # What the rule takes from the record, and what it takes from Devise.
    OF_THE_RECORD = ["devise_mailer", "method_missing", "attribute_missing", *STANDS_FOR_TEXT].freeze #: Array[String]
    # What gives the record another text than Ruby does, or takes it apart.
    OF_ITS_TEXT = %w[to_s to_ary].freeze #: Array[String]
    OF_DEVISE = %w[mailer mailer= ref].freeze #: Array[String]

    SENDS = %i[send __send__ public_send].freeze #: Array[Symbol]

    # The spellings that may put another method or class behind the receiver.
    # A `devise_mailer` that a text defines, hands on, or stubs is one.
    SPELLED = %w[devise_mailer mailer= mailer_ref @@mailer_ref].to_set.freeze #: Set[String]
    HINT = /mailer|\bDevise\b|\bto_(?:str|sym|path)\b|\b[aA][sS]\s+\W?to_|\\|["']\s*["']/ #: Regexp

    # A query that gives a column such a name gives it to its records.
    SELECTED = /\bas\s+\W?to_(?:str|sym|path|s|ary)\b/i #: Regexp

    # One such call: the class or module whose method holds it, by its full
    # name as written, and the offset of the call.
    Sent = Data.define(
      :owner, #: String
      :offset #: Integer
    )

    # The calls of a text. The call stands in a method of a class or a module
    # itself, and in no block but that of I18n.with_locale, since another
    # method may run its block on another object.
    #: (String) -> Array[Sent]
    def self.sends(text)
      return [] unless text.include?("devise_mailer")

      found = [] #: Array[Sent]
      visit(Trees.of(text).value, [], nil, found)
      found
    end

    # nesting is nil below what opens a class the text does not name, and
    # owner is the class whose object self is.
    #: (Prism::Node, Array[String]?, String?, Array[Sent]) -> void
    def self.visit(node, nesting, owner, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = Outline.written(node.constant_path)
        inner = nesting && name && !owner ? (name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]) : nil
        return node.body&.then { visit(_1, inner, nil, found) }
      when Prism::SingletonClassNode then return node.body&.then { visit(_1, nil, nil, found) }
      when Prism::DefNode
        inside = nesting.join("::") if nesting && !nesting.empty? && !owner && node.receiver.nil?
        return node.body&.then { visit(_1, nil, inside, found) }
      when Prism::LambdaNode then return node.body&.then { visit(_1, nil, nil, found) }
      when Prism::CallNode
        found << Sent.new(owner: owner, offset: node.location.start_offset) if owner && sent?(node)
        block = node.block
        if block.is_a?(Prism::BlockNode)
          (node.compact_child_nodes - [block]).each { visit(_1, nesting, owner, found) }
          same = node.name == :with_locale && node.receiver&.slice&.delete_prefix("::") == "I18n"
          return block.body&.then { visit(_1, nil, same ? owner : nil, found) }
        end
      end
      node.compact_child_nodes.each { visit(_1, nesting, owner, found) }
    end
    private_class_method :visit

    # Whether the call is the line: the class by its method and by no local,
    # any name, and the record right behind it.
    #: (Prism::CallNode) -> bool
    def self.sent?(node)
      receiver = node.receiver
      return false unless SENDS.include?(node.name) && node.block.nil? && receiver.is_a?(Prism::CallNode)
      return false unless receiver.name == :devise_mailer && receiver.arguments.nil? && receiver.block.nil? && (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode))

      name, record = node.arguments&.arguments
      !name.is_a?(Prism::SplatNode) && !name.is_a?(Prism::ForwardingArgumentsNode) && record.is_a?(Prism::SelfNode)
    end
    private_class_method :sent?

    # The first place of the texts that may put another class or method behind
    # `devise_mailer`, nil where there is none. A setting counts unless it is
    # the name of the mailer that the booted app holds, written out where the
    # file always runs it: one under a condition, or one that asks the
    # environment, gives another class elsewhere.
    # @rbs texts: Hash[String, String]
    # @rbs mailer: String
    #: (Hash[String, String], String) -> String?
    def self.place(texts, mailer)
      texts.sort.each do |path, text|
        next unless text.match?(HINT)

        tree = Trees.of(text).value
        sure = settings(tree)
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          return "#{path}:#{node.location.start_line}" if replaces?(node, mailer, sure)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    # The settings that run whenever the file does, on Devise itself: a
    # statement `Devise.mailer = "OrderMailer"` of the file, or one on the
    # parameter of the block of `Devise.setup`, with nothing in front that may
    # leave the file or the block.
    #: (Prism::Node) -> Set[Prism::Node]
    def self.settings(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      return found unless tree.is_a?(Prism::ProgramNode)

      reached(tree.statements).each do |node|
        next unless node.is_a?(Prism::CallNode) && node.receiver&.slice&.delete_prefix("::") == "Devise"
        next found << node if node.name == :mailer=

        block = node.block
        next unless node.name == :setup && block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)

        given = block.parameters.is_a?(Prism::BlockParametersNode) ? block.parameters.parameters&.requireds&.first : nil
        next unless given.is_a?(Prism::RequiredParameterNode)

        reached(body).each do |each|
          on = each.receiver if each.is_a?(Prism::CallNode) && each.name == :mailer=
          found << each if on.is_a?(Prism::LocalVariableReadNode) && on.name == given.name
        end
      end
      found
    end
    private_class_method :settings

    # The statements up to the first that may leave them.
    #: (Prism::StatementsNode) -> Array[Prism::Node]
    def self.reached(statements)
      statements.body.take_while do |node|
        Trees.nodes(node).none? { |each| [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].any? { each.is_a?(_1) } }
      end
    end
    private_class_method :reached

    #: (Prism::Node, String, Set[Prism::Node]) -> bool
    def self.replaces?(node, mailer, sure)
      case node
      when Prism::SymbolNode then SPELLED.include?(node.unescaped)
      when Prism::StringNode then SPELLED.include?(node.unescaped) || node.unescaped.match?(SELECTED)
      # Ruby joins literals that stand side by side.
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        SPELLED.include?(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : "\0" }.join)
      when Prism::DefNode then node.name == :devise_mailer
      when Prism::CallNode
        return true if computed?(node)
        return false unless node.name == :mailer=

        given = node.arguments&.arguments || []
        !(sure.include?(node) && given.one? && (value = given.first).is_a?(Prism::StringNode) && value.unescaped == mailer)
      when Prism::CallTargetNode then node.name == :mailer=
      when Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::CallOperatorWriteNode then node.write_name == :mailer=
      when Prism::ClassVariableWriteNode, Prism::ClassVariableTargetNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::ClassVariableOperatorWriteNode
        node.name == :@@mailer_ref
      else false
      end
    end
    private_class_method :replaces?

    # Whether the call may run a setting of Devise by a name it computes: a
    # send on Devise, or one in the block of `Devise.setup`.
    #: (Prism::CallNode) -> bool
    def self.computed?(node)
      return false unless node.receiver&.slice&.delete_prefix("::") == "Devise"

      sends = node.name == :setup ? Trees.nodes(node) : [node]
      sends.any? { |each| each.is_a?(Prism::CallNode) && SENDS.include?(each.name) && ![Prism::SymbolNode, Prism::StringNode].include?(each.arguments&.arguments&.first.class) }
    end
    private_class_method :computed?

    # The classes on which such a call may define a method: the mailer's, and
    # the module where Rails puts what `helper_method` makes for it. That one
    # writes the name into a def, `def #<Order:0x01>`, which Ruby refuses, so
    # it makes none where the record has Ruby's own to_s (plain).
    # @rbs mailer: String
    # @rbs plain: bool
    #: (String, plain: bool) -> Array[String]
    def self.owners(mailer, plain:) = plain ? [mailer] : [mailer, "#{mailer}::HelperMethods"]

    # What gives a local another value, or its name to another one.
    SETS = [Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
            Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockLocalVariableNode].freeze #: Array[singleton(Prism::Node)]

    # The text with nothing in place of what it hands to RSpec's settings, as
    # `RSpec.configure { |config| config.include Warden::Test::Helpers }` does:
    # that goes into groups of examples, and into no record.
    #: (String) -> String
    def self.unconfigured(text)
      return text unless text.include?("RSpec")

      kept = text.b
      Trees.nodes(Trees.of(text).value).each do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :configure && node.receiver&.slice&.delete_prefix("::") == "RSpec"

        block = node.block
        given = block.parameters.parameters&.requireds&.first if block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode)
        next unless given.is_a?(Prism::RequiredParameterNode) && block.is_a?(Prism::BlockNode) && (body = block.body)

        inside = Trees.nodes(body)
        next if inside.any? { |each| SETS.any? { each.is_a?(_1) } && each.location.slice.match?(/\b#{given.name}\b/) }

        inside.each do |each|
          next unless each.is_a?(Prism::CallNode) && %i[include extend prepend].include?(each.name) && each.block.nil?
          next unless (on = each.receiver).is_a?(Prism::LocalVariableReadNode) && on.name == given.name

          from = each.location.start_offset
          till = each.location.end_offset
          kept[from...till] = kept.byteslice(from...till).to_s.gsub(/[^\n]/n, " ").sub(/\A {3}/, "nil")
        end
      end
      kept.force_encoding(text.encoding)
    end

    # Whether each `Concern` of the text is Active Support's, which modules are
    # extended with: it gives an object that it is mixed into nothing.
    #: (String) -> bool
    def self.plain_concern?(text)
      return true unless text.include?("Concern")

      Trees.nodes(Trees.of(text).value).none? do |node|
        node.is_a?(Prism::ConstantReadNode) && node.name == :Concern ||
          node.is_a?(Prism::ConstantPathNode) && node.name == :Concern && node.slice.delete_prefix("::") != "ActiveSupport::Concern"
      end
    end

    # Whether the Ruby of a page may mix a module into something, or name a
    # call that does. A key of a hash is an option, as `prepend: "$"` is.
    #: (String) -> bool
    def self.mixes?(text)
      text.match?(/extend|include|prepend|const_set|send|method/) && Trees.nodes(Trees.of(text).value).then { |nodes| nodes - nodes.filter_map { |node| node.key if node.is_a?(Prism::AssocNode) } }.any? do |node|
        case node
        when Prism::CallNode
          given = node.arguments&.arguments || []
          MIXES.include?(node.name) || (ClosedWorld::SENDS.include?(node.name) && !given.first.is_a?(Prism::SymbolNode) && !given.first.is_a?(Prism::StringNode) && (given.size > 1 || given.first.is_a?(Prism::SplatNode)))
        when Prism::SymbolNode, Prism::StringNode then MIXES.include?(node.unescaped.to_sym)
        else false
        end
      end
    end

    MIXES = %i[extend include prepend const_set append_features extend_object prepend_features].to_set.freeze #: Set[Symbol]

    # The modules that code may mix into a record after the boot, by their last
    # names, from what mixes in where (ClosedWorld.mixins_later): what goes into
    # a class or module above the records, into what no text names, and into one
    # of these modules itself.
    # @rbs mixed: Array[[String?, String]]
    # @rbs above: Set[String]
    #: (Array[[String?, String]], Set[String]) -> Set[String]
    def self.joining(mixed, above)
      found = Set.new #: Set[String]
      loop do
        more = mixed.filter_map { |host, name| name if host.nil? || above.include?(host) || found.include?(host) }.to_set - found
        return found if more.empty?

        found.merge(more)
      end
    end

    # classes it may define a method on, as the caller found them (known).
    #: (Hash[String, [String, Hash[Integer, Array[String]]]], String, String, Prism::Node) -> Hash[Prism::Node, Array[String]]
    def self.calls(known, path, text, tree)
      kept, owners = known[path]
      return {} unless owners && kept == text

      Trees.nodes(tree).select { |node| node.is_a?(Prism::CallNode) && SENDS.include?(node.name) && owners.key?(node.location.start_offset) }
           .to_h { |node| [node, owners.fetch(node.location.start_offset)] }
    end

    # The checker's calls, in which each such call has the class of its
    # receiver, which no signature says, so that it may run a method of the
    # mailer's class and of no other. A line with another send on it keeps the
    # checker's word, since a call names its line alone. beside are the modules
    # that this class, or an object of it, has (Parameters::Call).
    # @rbs known: Hash[String, [String, Hash[Integer, Array[String]]]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs beside: Array[String]?
    #: (Hash[String, [String, Hash[Integer, Array[String]]]], Array[Parameters::Call], ?Array[String]?) -> Array[Parameters::Call]
    def self.received(known, calls, beside = nil)
      return calls if known.empty?

      lines = known.flat_map do |path, (text, owners)|
        sent = Trees.nodes(Trees.of(text).value).filter_map { |node| [node.message_loc&.start_line, node.location.start_offset] if node.is_a?(Prism::CallNode) && SENDS.include?(node.name) }
        sent.group_by(&:first).filter_map do |line, there|
          held = there.map { owners[_1.last] }
          [[path, line], held.fetch(0)] if held.all?
        end
      end.to_h
      calls.map do |call|
        next call unless SENDS.include?(call.name.to_sym) && (classes = lines[[call.path, call.line]])

        types = classes.reject { _1.end_with?("::HelperMethods") }.map { "singleton(::#{_1})" }
        call.with(kind: "typed", receiver_type: types.one? ? types.first : "(#{types.join(" | ")})", reached: ["::Object##{call.name}"], beside:)
      end
    end
  end
end
