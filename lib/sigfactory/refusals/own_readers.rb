# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require_relative "../assigned"
require_relative "../filtered_lists"
require_relative "../ends/memo_ends"

module Sigfactory
  # The calls of a reader that a class writes for its own variable:
  #
  #     before_action :require_customer
  #
  #     def show = render(json: current_customer.orders)
  #
  #     private
  #
  #     def current_customer = @current_customer ||= Customer.find_by(id: session[:customer_id])
  #     def require_customer
  #       redirect_to login_path unless current_customer
  #     end
  #
  # Guarded shows where every read of a variable comes behind a test, and it
  # knows the variable alone: a call may give another value each time. This
  # one gives what the variable holds, and once that is no nil, it writes
  # nothing. So `edits` writes `@current_customer` in place of each call on
  # self in the class and the ones below it. Guarded then reads the test and
  # the action as one, and the checker says what is left of its refusals.
  #
  # A question that a class writes about such a value alone, as
  # `def signed_in? = current_customer.present?`, is written out where it is
  # called, so `redirect_to login_path unless signed_in?` is that test too.
  #
  # `attr_reader :current_customer` is such a reader too. The name has to be
  # that one's: no other def, `attr_reader`, `delegate`, association, or alias
  # may answer it. One straight in the body of a class that is neither above
  # nor below, as `belongs_to :repo` of another model, answers for other
  # objects and does not count. One in a module, a block, or a file that the
  # check leaves out does, since the text does not say who gets it.
  #
  # It is pure: the app's texts and its classes in, the places of each text
  # and what to write there out. It knows Prism and nothing of Steep or files.
  module OwnReaders
    # What gives a class a method by the name in its arguments.
    DEFINERS = /\A(?:attr|attr_reader|attr_accessor|attr_writer|alias_method|define_method|delegate|delegate_missing_to|def_delegators?|mattr_\w+|cattr_\w+|class_attribute|thread_\w+|attribute|belongs_to|has_one|has_many|has_and_belongs_to_many)\z/ #: Regexp

    # A place that gives a method: the names its class may have, none where
    # the text does not say whose it is, and whether it is an `attr_reader`.
    Given = Data.define(
      :classes, #: Array[String]
      :attribute #: bool
    )

    # The questions that say only whether a value is there.
    ASKS = %i[nil? present? blank?].freeze #: Array[Symbol]

    # Each file's places, as FilteredLists gives them. variables are the
    # owner and the name of each one that may hold nil, and others the texts
    # that the check leaves out.
    # @rbs files: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs variables: Array[[String, String]]
    # @rbs conditional: bool -- whether a memo that a condition may pass by counts, which gives nil then: for a count alone, and never to leave a refusal out
    #: (Hash[String, String], Hash[String, String], Array[[String, String]], ?conditional: bool) -> Hash[String, Array[FilteredLists::place]]
    def self.edits(files, others, variables, conditional: false)
      code = Assigned::Code.new(files)
      found = {} #: Hash[String, Array[FilteredLists::place]]
      return found if variables.empty?

      given = {} #: Hash[String, Array[Given]]
      files.each_value { gather(_1, given) }
      outside = {} #: Hash[String, Array[Given]]
      others.each_value { gather(_1, outside) }
      variables.each do |owner, variable|
        written = (code.classes[owner]&.defs || {}).select { |_, own| reads?(own.node, variable) || (conditional && passed?(own.node, variable)) }.keys
        plain = variable.delete_prefix("@")
        written << plain.to_sym if given.fetch(plain, []).any? { _1.attribute && _1.classes.include?(owner) } && !code.classes[owner]&.defs&.key?(plain.to_sym)
        known = written.select { |name| !outside.key?(name.to_s) && alone?(given.fetch(name.to_s, []), code, owner) }
        known.each { over(code, owner, _1, variable, found) }
        code.family(owner).each do |below|
          code.classes.fetch(below).defs.each do |name, own|
            asked = question(own.node, known, variable) or next
            over(code, below, name, asked, found) if !outside.key?(name.to_s) && alone?(given.fetch(name.to_s, []), code, below)
          end
        end
      end
      found
    end

    # Writes the text over each call of the name on an object of the class.
    # @rbs code: Assigned::Code
    # @rbs owner: String
    # @rbs name: Symbol
    # @rbs text: String
    # @rbs found: Hash[String, Array[FilteredLists::place]]
    #: (Assigned::Code, String, Symbol, String, Hash[String, Array[FilteredLists::place]]) -> void
    def self.over(code, owner, name, text, found)
      code.family(owner).each do |below|
        code.classes.fetch(below).defs.each_value do |one|
          calls(one.node, name).each { |place| (found[one.path] ||= []) << FilteredLists.over(place, text) }
        end
      end
    end
    private_class_method :over

    # What the def asks of the variable, where that is all it does, or nil.
    # @rbs node: Prism::DefNode
    # @rbs readers: Array[Symbol]
    # @rbs variable: String
    #: (Prism::DefNode, Array[Symbol], String) -> String?
    def self.question(node, readers, variable)
      body = node.body
      return unless node.parameters.nil? && node.receiver.nil? && body.is_a?(Prism::StatementsNode) && body.body.one?

      nots, asked = negated(body.body.first)
      ask = ""
      if asked.is_a?(Prism::CallNode) && ASKS.include?(asked.name) && !asked.safe_navigation? && asked.arguments.nil? && asked.block.nil?
        ask = ".#{asked.name}"
        asked = asked.receiver
      end
      return if ask.empty? && nots.empty?

      own = asked.is_a?(Prism::InstanceVariableReadNode) && asked.name.to_s == variable
      own ||= asked.is_a?(Prism::CallNode) && readers.include?(asked.name) && asked.receiver.nil? && asked.arguments.nil? && asked.block.nil?
      "(#{nots}#{variable}#{ask})" if own
    end
    private_class_method :question

    # The `!`s in front of a node, and what stands behind them.
    # @rbs node: Prism::node?
    #: (Prism::node?) -> [String, Prism::node?]
    def self.negated(node)
      return ["", node] unless node.is_a?(Prism::CallNode) && node.name == :!

      nots, inner = negated(node.receiver)
      ["!#{nots}", inner]
    end
    private_class_method :negated

    # Whether the def gives the variable, and writes it only while it is nil.
    # @rbs node: Prism::DefNode
    # @rbs variable: String
    #: (Prism::DefNode, String) -> bool
    def self.reads?(node, variable)
      body = node.body
      return false unless node.parameters.nil? && node.receiver.nil? && body.is_a?(Prism::StatementsNode) && body.body.one?

      only = body.body.first
      (only.is_a?(Prism::InstanceVariableReadNode) || only.is_a?(Prism::InstanceVariableOrWriteNode)) && only.name.to_s == variable
    end
    private_class_method :reads?

    # Whether each way through the def ends with a memo of the variable, or
    # with nil.
    # @rbs node: Prism::DefNode
    # @rbs variable: String
    #: (Prism::DefNode, String) -> bool
    def self.passed?(node, variable)
      return false unless node.parameters.nil? && node.receiver.nil?

      (MemoEnds.ends_of(node.body) || []).compact.any? && MemoEnds.memos(node.body).all? { _1.name.to_s == variable }
    end
    private_class_method :passed?

    # Whether one of the places alone gives the method to an object of the
    # class.
    # @rbs places: Array[Given]
    # @rbs code: Assigned::Code
    # @rbs owner: String
    #: (Array[Given], Assigned::Code, String) -> bool
    def self.alone?(places, code, owner)
      related = code.chain(owner) | code.family(owner)
      places.one? { _1.classes.empty? || _1.classes.intersect?(related) }
    end
    private_class_method :alone?

    # Puts each place of a text that gives a method under the method's name.
    # @rbs text: String
    # @rbs found: Hash[String, Array[Given]]
    #: (String, Hash[String, Array[Given]]) -> void
    def self.gather(text, found)
      nothing = [] #: Array[String]
      waiting = [[Trees.of(text).value, nothing, nothing]] #: Array[[Prism::Node, Array[String], Array[String]]]
      while (node, around, classes = waiting.pop)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          around += [node.constant_path.slice.delete_prefix("::")]
          # `class Item` in `module Shop` may name ::Item::Part by `Item::Part`.
          classes = node.is_a?(Prism::ClassNode) ? around.each_index.map { "::#{[*around.first(_1), around.last].join("::")}" } : nothing
        when Prism::DefNode
          (found[node.name.to_s] ||= []) << Given.new(classes: node.receiver ? nothing : classes, attribute: false)
          classes = nothing
        when Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode then classes = nothing
        when Prism::AliasMethodNode then (found[node.new_name.slice.delete_prefix(":")] ||= []) << Given.new(classes:, attribute: false)
        when Prism::CallNode
          given = DEFINERS.match?(node.name.to_s) ? node.arguments&.arguments : nil
          given&.each do |one|
            next unless one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode)

            (found[one.unescaped] ||= []) << Given.new(classes: node.receiver ? nothing : classes, attribute: node.name == :attr_reader && node.receiver.nil?)
          end
        end
        node.compact_child_nodes.each { waiting << [_1, around, classes] }
      end
    end
    private_class_method :gather

    # The calls of the name on self in a def.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Location]
    def self.calls(node, name)
      found = [] #: Array[Prism::Location]
      waiting = [node] #: Array[Prism::Node]
      while (one = waiting.shift)
        # `{ current_customer: }` has no place for another name.
        next if one.is_a?(Prism::ImplicitNode)

        found << one.location if one.is_a?(Prism::CallNode) && one.name == name && one.receiver.nil? && one.arguments.nil? && one.block.nil?
        waiting.concat(one.compact_child_nodes)
      end
      found
    end
    private_class_method :calls
  end
end
