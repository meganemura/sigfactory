# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../assigned"
require_relative "../filtered_lists"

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
  # The name has to be that one def's: no other def, `attr_reader`,
  # `delegate`, or alias of the app may answer it.
  #
  # It is pure: the app's texts and its classes in, the places of each text
  # and what to write there out. It knows Prism and nothing of Steep or files.
  module OwnReaders
    # What gives a class a method by the name in its arguments.
    DEFINERS = /\A(?:attr|attr_reader|attr_accessor|attr_writer|alias_method|define_method|delegate|delegate_missing_to|def_delegators?|mattr_\w+|cattr_\w+|class_attribute|thread_\w+|attribute)\z/ #: Regexp

    # Each file's places, as FilteredLists gives them. variables are the
    # owner and the name of each one that may hold nil, and others the texts
    # that the check leaves out.
    # @rbs files: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs variables: Array[[String, String]]
    #: (Hash[String, String], Hash[String, String], Array[[String, String]]) -> Hash[String, Array[FilteredLists::place]]
    def self.edits(files, others, variables)
      code = Assigned::Code.new(files)
      found = {} #: Hash[String, Array[FilteredLists::place]]
      variables.each do |owner, variable|
        (code.classes[owner]&.defs || {}).each do |name, own|
          next unless reads?(own.node, variable) && alone?(name, [*files.values, *others.values])

          code.family(owner).each do |below|
            code.classes.fetch(below).defs.each_value do |one|
              calls(one.node, name).each { |place| (found[one.path] ||= []) << FilteredLists.over(place, variable) }
            end
          end
        end
      end
      found
    end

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

    # Whether one def of the texts alone answers the name.
    # @rbs name: Symbol
    # @rbs texts: Array[String]
    #: (Symbol, Array[String]) -> bool
    def self.alone?(name, texts)
      word = /(?<![\w@])#{Regexp.escape(name.to_s)}(?![\w?!=])/
      defs = 0
      texts.each do |text|
        next unless word.match?(text)

        waiting = [Prism.parse(text).value] #: Array[Prism::Node]
        while (node = waiting.shift)
          case node
          when Prism::DefNode then defs += 1 if node.name == name
          when Prism::AliasMethodNode then return false if node.new_name.slice.delete_prefix(":") == name.to_s
          when Prism::CallNode
            given = node.arguments&.arguments || [] #: Array[Prism::Node]
            return false if DEFINERS.match?(node.name.to_s) && given.any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == name.to_s }
          end
          waiting.concat(node.compact_child_nodes)
        end
      end
      defs == 1
    end
    private_class_method :alone?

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
