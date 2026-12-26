# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: a text of the app in, the renders out that something other than
  # self runs and that may be a controller's: `HeldController.render(:show)`,
  # `HeldController.renderer.new.then { |one| one.render(:show) }`, a send of
  # the name, a delegate of it. Such a render runs a page with no callback
  # and no action before it, so what they write is nil there. ViewVariables
  # counts each beside the renders on self.
  #
  # `render` is also what a Markdown renderer or a component is asked, and
  # those run no page of the app. So a receiver counts where its own words,
  # or those around a local of its def, name a controller, a mailer, or
  # Action View, and every other receiver counts too as soon as a text hands
  # a controller's class, renderer, or object on as a value (hands_on?). A
  # class that a text looks up by a name it computes, and keeps where no word
  # says controller, is the way this does not see
  # (docs/open-questions/controllers-looked-up-by-a-name.md).
  #
  # It knows Prism and nothing of the facts, the checker, or files.
  module OutsideRenders
    RENDERS = %i[render render_to_string render_to_body].freeze #: Array[Symbol]
    # The calls that run a method by the name they are given.
    SENDS = %i[send public_send __send__ try try! method public_method].freeze #: Array[Symbol]
    # The macros that give a method of that name to another object.
    HANDS = %i[delegate alias_method def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate].freeze #: Array[Symbol]
    # A receiver whose words say that it may render a page.
    NAMING = /controller|mailer\b|Mailer|ActionView|\bview_context\b|\bhelpers\b|\bself\.class\b|constantize|const_get/i #: Regexp
    # A constant that names such a class, or one that they all come from.
    CLASS = /(?:Controller|Mailer)\z|\A(?:::)?Action(?:Controller|View|Mailer)::(?:Base|API|Metal|Renderer)\z/ #: Regexp
    # The calls on the class that give the class, an object of it, or its
    # renderer.
    GIVES = %i[new renderer allocate then tap itself yield_self dup clone with_defaults send public_send __send__ method].freeze #: Array[Symbol]
    # The calls that only ask about the class they are given.
    ASKS = %i[is_a? kind_of? instance_of? describe context feature tests controller == != === < <= assert_equal assert_kind_of assert_instance_of
              allow expect have_enqueued_mail assert_enqueued_email_with].freeze #: Array[Symbol]
    # The names that change the folders in which a controller finds a page, or
    # what a render is given once it is called.
    FOLDERS = /\b(?:_prefixes|local_prefixes|lookup_context\.prefixes|_parent_prefixes|_normalize_(?:args|options|render|text)|_process_(?:options|variant|render_template_options)|_render_template)\b|\bprefixes:/ #: Regexp

    # A render, with what it stands on.
    Found = Data.define(
      :call, #: Prism::CallNode
      :sent, #: bool -- whether the call runs the render by its name, so its arguments are not the render's
      :named #: bool -- whether the words around the receiver say controller
    )

    # @rbs text: String
    # @rbs inherited: Hash[Symbol, Set[Symbol]]
    #: (String, ?Hash[Symbol, Set[Symbol]]) -> Array[Found]
    def self.scan(text, inherited = {})
      return [] unless text.include?("render")

      walk(Trees.parse(text).value, text, inherited)
    end

    # Whether the text hands a controller's class, or what that class gives,
    # to anything but a call on it.
    # @rbs text: String
    #: (String) -> bool
    def self.hands_on?(text)
      return false unless text.match?(/Controller|Mailer|Action(?:View|Mailer)/)

      pending = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
      while (pair = pending.pop)
        node, asked = pair
        if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
          return true if !asked && node.slice.match?(CLASS)

          next
        end
        children(node).each { pending << _1 }
      end
      false
    end

    # Whether the text names what changes the folders of a page.
    # @rbs text: String
    #: (String) -> bool
    def self.moves_pages?(text) = text.scrub.match?(FOLDERS)

    # The nodes below one, each with whether a class of a controller there
    # goes nowhere from it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[Prism::Node, bool]]
    def self.children(node)
      still = still(node)
      found = [] #: Array[[Prism::Node, bool]]
      node.compact_child_nodes.each do |each|
        if each.is_a?(Prism::ArgumentsNode) && node.is_a?(Prism::CallNode)
          each.compact_child_nodes.each { |one| found << [one, ASKS.include?(node.name)] }
        elsif each.is_a?(Prism::ArrayNode) && still.include?(each)
          each.elements.each { |one| found << [one, true] }
        else
          found << [each, still.any? { _1.equal?(each) }]
        end
      end
      found
    end

    # The nodes right below one whose value goes nowhere from it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node?]
    def self.still(node)
      case node
      when Prism::ClassNode then [node.constant_path, node.superclass]
      when Prism::ModuleNode then [node.constant_path]
      when Prism::RescueNode then node.exceptions
      # The value of a statement that another follows goes nowhere.
      when Prism::StatementsNode then node.body[0...-1] || []
      when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then [node.receiver]
      when Prism::CallNode
        return [] if GIVES.include?(node.name)
        return [node.receiver] unless node.receiver.is_a?(Prism::ArrayNode)

        node.name == :each && asked_in_turn?(node.block) ? [node.receiver] : []
      else []
      end
    end

    # Whether a block only calls methods on its one parameter, none of which
    # gives the class on.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.asked_in_turn?(block)
      return false unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode)

      name = block.parameters.slice[/\A\|\s*(\w+)\s*\|\z/, 1] or return false
      reads = 0
      asked = 0
      pending = [block.body].compact #: Array[Prism::Node]
      while (node = pending.pop)
        reads += 1 if node.is_a?(Prism::LocalVariableReadNode) && node.name.to_s == name
        asked += 1 if node.is_a?(Prism::CallNode) && !GIVES.include?(node.name) && !RENDERS.include?(node.name) && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.slice == name
        pending.concat(node.compact_child_nodes)
      end
      reads == asked
    end

    # A class can inherit its initializer from another file. Reopenings
    # and qualified names share the last component of the class name.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Hash[Symbol, Set[Symbol]]
    def self.stored_in(texts)
      stored = {} #: Hash[Symbol, Set[Symbol]]
      children = {} #: Hash[Symbol, Set[Symbol]]
      texts.each do |text|
        next unless text.include?("initialize") || text.include?("<")

        Trees.nodes(Trees.of(text).value).each do |node|
          next unless node.is_a?(Prism::ClassNode)

          own = kept(node)
          (stored[node.name] ||= Set.new).merge(own) unless own.empty?
          parent = node.superclass
          next unless parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode)

          name = parent.name or next
          (children[name] ||= Set.new) << node.name
        end
      end
      pending = stored.keys
      pending.each do |name|
        children[name]&.each do |child|
          slots = stored[child] ||= Set.new
          before = slots.size
          slots.merge(stored.fetch(name))
          pending << child if slots.size > before
        end
      end
      stored
    end

    # A caller can hand a service ApplicationController.renderer without
    # the controller's name appearing anywhere in the service's file.
    # @rbs scope: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def self.kept(scope)
      found = Set.new #: Set[Symbol]
      nodes = scope.compact_child_nodes
      nodes.each do |node|
        next if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        unless node.is_a?(Prism::DefNode)
          nodes.concat(node.compact_child_nodes)
          next
        end
        next unless node.name == :initialize && node.receiver.nil? && node.parameters

        # An argument may pass through a local, a branch or a wrapper
        # before it reaches the variable. A local in the value could
        # hold any parameter, including one captured by a splat.
        Trees.nodes(node).each do |write|
          case write
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            if Trees.nodes(write.value).any? { _1.is_a?(Prism::LocalVariableReadNode) || _1.is_a?(Prism::InstanceVariableReadNode) }
              found << write.name
            end
          when Prism::InstanceVariableTargetNode
            found << write.name
          end
        end
      end
      found
    end

    # @rbs node: Prism::Node
    # @rbs around: String -- the def that holds the node, or the whole text
    # @rbs stored: Set[Symbol]
    # @rbs inherited: Hash[Symbol, Set[Symbol]]
    #: (Prism::Node, String, Hash[Symbol, Set[Symbol]], ?Set[Symbol]) -> Array[Found]
    def self.walk(node, around, inherited, stored = Set.new)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        stored = inherited[node.name] || kept(node)
      end
      around = node.slice if node.is_a?(Prism::DefNode)
      found = node.compact_child_nodes.flat_map { walk(_1, around, inherited, stored) }
      case node
      when Prism::AliasMethodNode
        # No call stands there, and the new name runs on self alone.
        found
      when Prism::CallNode
        one = render(node, around)
        receiver = node.receiver
        if one && receiver && !stored.empty?
          uses = Trees.nodes(receiver).any? do |part|
            case part
            when Prism::InstanceVariableReadNode then stored.include?(part.name)
            # A local or a reader with another name can return the
            # supplied renderer, including through another helper.
            when Prism::LocalVariableReadNode then true
            when Prism::CallNode then part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode)
            else false
            end
          end
          one = one.with(named: true) if uses
        end
        one ? [one, *found] : found
      else found
      end
    end

    # Whether the words around the receiver of a call say that it may render
    # a page of the app, and nil for a call on self.
    # @rbs call: Prism::CallNode
    # @rbs around: String
    #: (Prism::CallNode, String) -> bool?
    def self.on_page?(call, around)
      receiver = call.receiver
      named?(receiver, around) unless receiver.nil? || receiver.is_a?(Prism::SelfNode)
    end

    # The render that a call runs on something other than self, if any.
    # @rbs call: Prism::CallNode
    # @rbs around: String
    #: (Prism::CallNode, String) -> Found?
    def self.render(call, around)
      receiver = call.receiver
      given = call.arguments&.arguments || []
      return Found.new(call:, sent: true, named: true) if HANDS.include?(call.name) && given.any? { render_name?(_1) }

      block = call.block
      passed = block.is_a?(Prism::BlockArgumentNode) && block.expression && render_name?(block.expression)
      sent = passed || (SENDS.include?(call.name) && !given.empty? && render_name?(given.fetch(0)))
      return nil unless sent || RENDERS.include?(call.name)
      return (Found.new(call:, sent: true, named: true) if sent) if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      Found.new(call:, sent: sent ? true : false, named: named?(receiver, around))
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.render_name?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && RENDERS.include?(node.unescaped.scrub.to_sym)

    # A local, or a parameter of a block, holds what its def gave it.
    # @rbs receiver: Prism::Node
    # @rbs around: String
    #: (Prism::Node, String) -> bool
    def self.named?(receiver, around)
      return true if receiver.slice.match?(NAMING)

      pending = [receiver] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode then return around.match?(NAMING)
        end
        pending.concat(node.compact_child_nodes)
      end
      false
    end

    private_class_method :kept, :children, :still, :asked_in_turn?, :walk, :render, :render_name?, :named?
  end
end
